#!/usr/bin/env python3
"""Fit the real LLAPI bridge and run its unchanged physical gate in Quartus 20.1.

No Jaguar logic, substitute CDC model, assembler, RBF, or publication is used.
The generated project and fitted database are retained for fast STA diagnosis.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
REVISION = "cdc_smoke"
DEVICE = "5CSEBA6U23I7"
COMMON_FILES = (
    "LICENSE",
    "llapi/llapi.qip",
    "llapi/constraints.sdc",
    "llapi/cdc_assignments.qsf",
    "llapi/report_cdc.tcl",
    "llapi/tests/cdc_smoke.sv",
    "llapi/tests/run_cdc_smoke.py",
)

QSF = '''# Generated fixture; no full Jaguar or board pinout is used.
set_global_assignment -name FAMILY "Cyclone V"
set_global_assignment -name DEVICE 5CSEBA6U23I7
set_global_assignment -name TOP_LEVEL_ENTITY cdc_smoke
set_global_assignment -name PROJECT_OUTPUT_DIRECTORY output_files
set_global_assignment -name NUM_PARALLEL_PROCESSORS 2
set_global_assignment -name SEED 1
set_global_assignment -name FITTER_EFFORT "STANDARD FIT"
set_global_assignment -name MIN_CORE_JUNCTION_TEMP -40
set_global_assignment -name MAX_CORE_JUNCTION_TEMP 100
set_global_assignment -name TIMEQUEST_MULTICORNER_ANALYSIS OFF
set_global_assignment -name TIMEQUEST_DO_REPORT_TIMING ON
set_global_assignment -name GENERATE_RBF_FILE OFF
set_global_assignment -name ROUTER_REGISTER_DUPLICATION OFF
set_global_assignment -name SYSTEMVERILOG_FILE llapi/tests/cdc_smoke.sv
# Establish clocks before the QIP loads the unmodified mailbox constraints.
set_global_assignment -name SDC_FILE cdc_smoke.sdc
source llapi/cdc_assignments.qsf
set_global_assignment -name QIP_FILE llapi/llapi.qip
# Clock inputs remain real fitter pins; all data/control I/O is virtual.
# QSF accepts setting statements, not an inline Tcl foreach block.
# Bus selectors are bare QSF names, as in sys/sys.tcl; braces are literal here.
set_instance_assignment -name VIRTUAL_PIN ON -to reset_async
set_instance_assignment -name VIRTUAL_PIN ON -to osd_active
set_instance_assignment -name VIRTUAL_PIN ON -to vblank
set_instance_assignment -name VIRTUAL_PIN ON -to user_in[*]
set_instance_assignment -name VIRTUAL_PIN ON -to user_out[*]
set_instance_assignment -name VIRTUAL_PIN ON -to usb_joy0[*]
set_instance_assignment -name VIRTUAL_PIN ON -to usb_joy1[*]
set_instance_assignment -name VIRTUAL_PIN ON -to joy0[*]
set_instance_assignment -name VIRTUAL_PIN ON -to joy1[*]
set_instance_assignment -name VIRTUAL_PIN ON -to external_valid[*]
set_instance_assignment -name VIRTUAL_PIN ON -to external_keypad_valid[*]
'''

SDC = '''# External clocks avoid importing the complete Jaguar PLL/platform.
create_clock -name FPGA_CLK2_50 -period 20.000 [get_ports FPGA_CLK2_50]
create_clock -name clk_sys -period 9.401 [get_ports clk_sys]
# Exercise the same cut-path API used by Jaguar's asynchronous clock groups.
set_clock_groups -asynchronous -group [get_clocks FPGA_CLK2_50] -group [get_clocks clk_sys]
# Explicit nonzero uncertainty makes its path-point coverage deterministic in
# this synthetic clock environment. The full Jaguar uses its own original SDC.
set_clock_uncertainty -from [get_clocks *] -to [get_clocks *] -setup 0.050
set_clock_uncertainty -from [get_clocks *] -to [get_clocks *] -hold 0.050
'''


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def receipt_gate(path: Path, source_hashes: dict[str, str]) -> dict:
    """Require the real report's full coverage, not just its successful exit."""
    result = json.loads(path.read_text())
    if result.get("schema_version") != 1 or result.get("accepted") is not True:
        raise RuntimeError("The real Quartus CDC report was not accepted")
    corners = result.get("operating_conditions", [])
    if not isinstance(corners, list) or not corners:
        raise RuntimeError("No fitted operating-condition coverage")
    if result.get("total_data_paths") != 50:
        raise RuntimeError("The fixture did not retain all 50 production data paths")
    if len(result.get("data_path_measurements", [])) != 50 * len(corners):
        raise RuntimeError("Incomplete data-path measurements across corners")
    if len(result.get("token_path_measurements", [])) != 4 * len(corners):
        raise RuntimeError("Incomplete token-path measurements across corners")
    if result.get("synchronizer_coverage", {}).get("checked_setup_hold_paths") != 116 * len(corners):
        raise RuntimeError("Incomplete same-domain control-path measurements")
    if result.get("net_delay_coverage", {}).get("verified_report_endpoint_pairs") != 54 * len(corners):
        raise RuntimeError("Incomplete net-delay endpoint coverage")
    bound, delay = result.get("bound_ns"), result.get("max_data_path_delay_ns")
    if (isinstance(bound, bool) or isinstance(delay, bool)
            or not isinstance(bound, (int, float)) or not isinstance(delay, (int, float))
            or not math.isfinite(bound) or not math.isfinite(delay)
            or bound != 8.0 or not 0 <= delay <= bound):
        raise RuntimeError("The production 8 ns routed-path bound was not met")
    contract = result.get("source_contract_sha256", {})
    if not contract:
        raise RuntimeError("The fitted report has no source contract")
    for name, value in contract.items():
        if source_hashes.get("llapi/rtl/" + name) != value:
            raise RuntimeError("The fitted report does not match copied RTL: " + name)
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True,
                        help="Fresh output directory; project/database/logs are retained")
    parser.add_argument("--timeout-seconds", type=int, default=600,
                        help="Wall-clock budget for all Quartus commands (default: 600)")
    parser.add_argument("--prepare-only", action="store_true",
                        help="Generate/inspect project inputs only; never records a Quartus PASS")
    args = parser.parse_args()
    if args.timeout_seconds <= 0:
        parser.error("--timeout-seconds must be positive")
    output = args.output.resolve()
    if output.exists():
        parser.error("Use a fresh output directory: " + str(output))
    output.mkdir(parents=True)
    project = output / "project"
    project.mkdir()
    info = {
        "schema_version": 1,
        "status": "NOT_COMPLETED",
        "started_at": utc_now(),
        "purpose": "Real fitted Quartus API, hierarchy and CDC-gate smoke test",
        "device": DEVICE,
        "revision": REVISION,
        "source_commit": None,
        "run_id": os.environ.get("GITHUB_RUN_ID"),
        "run_attempt": os.environ.get("GITHUB_RUN_ATTEMPT"),
        "build_image": os.environ.get("BUILD_IMAGE"),
        "prepare_only": args.prepare_only,
        "map_passed": False,
        "fit_passed": False,
        "cdc_passed": False,
        "full_jaguar_compiled": False,
        "hardware_validation": "not_performed",
        "rbf_generated": False,
        "source_files_sha256": {},
        "steps": [],
        "limits": [
            "Small real fitted bridge; does not establish full Jaguar fitting/timing",
            "External synthetic destination clock and virtual data I/O; no board pinout",
            "No physical controller, external electrical or firmware validation",
            "Only the production report can accept the unchanged 8 ns CDC bound",
        ],
    }
    deadline = time.monotonic() + args.timeout_seconds

    def run(command: list[str], log_name: str) -> None:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise RuntimeError("Quartus smoke wall-clock budget exhausted")
        entry = {"command": command, "log": log_name, "started_at": utc_now()}
        info["steps"].append(entry)
        try:
            with (output / log_name).open("wb") as stream:
                result = subprocess.run(command, cwd=project, stdout=stream,
                                        stderr=subprocess.STDOUT, timeout=remaining)
            entry["returncode"] = result.returncode
        except subprocess.TimeoutExpired:
            entry["timed_out"] = True
            raise RuntimeError("Quartus smoke timed out: " + command[0]) from None
        finally:
            entry["finished_at"] = utc_now()
        if result.returncode:
            raise RuntimeError(f"{command[0]} failed ({result.returncode}); see {log_name}")

    try:
        info["source_commit"] = subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
        expected = os.environ.get("GITHUB_SHA")
        if expected and expected != info["source_commit"]:
            raise RuntimeError("GITHUB_SHA does not match the source checkout")
        dirty = subprocess.check_output(
            ["git", "status", "--porcelain", "--untracked-files=no"], cwd=ROOT, text=True)
        info["tracked_source_dirty"] = bool(dirty)
        if dirty and not args.prepare_only:
            raise RuntimeError("Commit the tracked source changes before the fitted smoke test")
        sources = list(COMMON_FILES) + sorted(
            str(p.relative_to(ROOT)) for p in (ROOT / "llapi/rtl").glob("*.sv"))
        for relative in sources:
            data = (ROOT / relative).read_bytes()
            target = project / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            info["source_files_sha256"][relative] = sha256(data)
        generated = {
            REVISION + ".qpf": 'QUARTUS_VERSION = "20.1.1"\nPROJECT_REVISION = "cdc_smoke"\n',
            REVISION + ".qsf": QSF,
            REVISION + ".sdc": SDC,
        }
        info["generated_project_sha256"] = {}
        for relative, content in generated.items():
            data = content.encode("utf-8")
            (project / relative).write_bytes(data)
            info["generated_project_sha256"][relative] = sha256(data)
        if args.prepare_only:
            info["status"] = "PREPARED_ONLY_NOT_FITTED"
        else:
            for name in ("quartus_sh", "quartus_map", "quartus_fit", "quartus_sta"):
                if shutil.which(name) is None:
                    raise RuntimeError(name + " is unavailable; use the pinned Quartus 20.1.1 Build 720 image")
            run(["quartus_sh", "--version"], "quartus-version.original.log")
            version = (output / "quartus-version.original.log").read_text(errors="replace")
            if not re.search(r"20\.1\.1.*Build 720.*Lite Edition", version):
                raise RuntimeError("Unexpected Quartus version; do not substitute a different build")
            run(["quartus_map", "--read_settings_files=on", "--write_settings_files=off",
                 REVISION, "-c", REVISION], "map.original.log")
            info["map_passed"] = True
            run(["quartus_fit", "--read_settings_files=on", "--write_settings_files=off",
                 REVISION, "-c", REVISION], "fit.original.log")
            info["fit_passed"] = True
            run(["quartus_sta", "-t", "llapi/report_cdc.tcl", REVISION,
                 str(output / "cdc")], "cdc.original.log")
            info["cdc_receipt"] = receipt_gate(output / "cdc/CDC.json", info["source_files_sha256"])
            info["cdc_passed"] = True
            info["status"] = "PASS_REAL_QUARTUS_CDC_SMOKE"
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as exc:
        info["status"] = "FAIL_REAL_QUARTUS_CDC_SMOKE"
        info["error"] = str(exc)
    finally:
        info["finished_at"] = utc_now()
        (output / "SMOKE.json").write_text(json.dumps(info, indent=2, allow_nan=False) + "\n")
    print(json.dumps({key: value for key, value in info.items()
                      if key not in {"source_files_sha256", "cdc_receipt"}}, indent=2))
    return 0 if info["status"] in {"PASS_REAL_QUARTUS_CDC_SMOKE", "PREPARED_ONLY_NOT_FITTED"} else 1


if __name__ == "__main__":
    sys.exit(main())

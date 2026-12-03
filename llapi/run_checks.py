#!/usr/bin/env python3
"""Reproduce focused Jaguar LLAPI simulations, without ROMs or FPGA claims."""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
DRIVER_SHA256 = "e25b23648bab350b452ddf95bc0c02bc0d53407a7751d3ca95de125f6c5de88a"


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def tool_path(value: str) -> str:
    located = shutil.which(value)
    if located:
        return str(Path(located).resolve())
    candidate = Path(value).expanduser().resolve()
    if candidate.is_file():
        return str(candidate)
    raise ValueError(f"Tool not found: {value}; specify its path explicitly")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--iverilog", default="iverilog")
    parser.add_argument("--vvp", default="vvp")
    parser.add_argument("--jobs", type=int, default=3)
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be positive")
    try:
        iverilog, vvp = tool_path(args.iverilog), tool_path(args.vvp)
    except ValueError as exc:
        parser.error(str(exc))
    output = args.output.expanduser().resolve()
    output.mkdir(parents=True, exist_ok=True)
    driver = HERE / "rtl" / "llapi_protocol.sv"
    if sha256(driver) != DRIVER_SHA256:
        raise RuntimeError("Accepted LLAPI 1.2 driver bytes changed")

    sources = sorted((HERE / "rtl").glob("*.sv"))
    test_cases = [
        ("decode", "tb_decode", {}),
        ("controller_profiles", "tb_controller_profiles", {}),
        ("controller_matrix", "tb_controller_matrix", {}),
        ("analog_profiles", "tb_analog_profiles", {}),
        ("input_composition", "tb_input_composition", {}),
        ("profile3_snapshot_106mhz", "tb_profile3_snapshot", {"DST_HALF_PS": 4701}),
        ("profile3_snapshot_53mhz", "tb_profile3_snapshot", {"DST_HALF_PS": 9402}),
        ("port_snapshot", "tb_port_snapshot", {}),
        # Original pll_0002.v: 106.363636/53.181818 MHz; half-periods
        # rounded to the testbenches' 1 ps resolution, not exact 106/53 MHz.
        ("cdc_106mhz", "tb_snapshot_cdc", {"DST_HALF_PS": 4701}),
        ("cdc_53mhz", "tb_snapshot_cdc", {"DST_HALF_PS": 9402}),
        ("serial_106mhz", "tb_serial_bridge", {"PROFILE": 1, "DST_HALF_PS": 4701}),
        ("serial_53mhz", "tb_serial_bridge", {"PROFILE": 1, "DST_HALF_PS": 9402}),
        ("serial_profile_disabled", "tb_serial_bridge", {"PROFILE": 0, "DST_HALF_PS": 4701}),
        ("serial_profiles_106mhz", "tb_serial_profiles", {"DST_HALF_PS": 4701}),
        ("serial_profiles_53mhz", "tb_serial_profiles", {"DST_HALF_PS": 9402}),
    ]

    def run_case(case: tuple[str, str, dict[str, int]]) -> dict:
        name, top, parameters = case
        folder = output / name
        folder.mkdir(exist_ok=True)
        binary = folder / "simulation.vvp"
        command = [iverilog, "-g2012", "-s", top, "-o", str(binary)]
        command += [f"-P{top}.{key}={value}" for key, value in parameters.items()]
        command += [str(p) for p in sources]
        if top == "tb_controller_matrix":
            command.append(str(HERE.parent / "rtl" / "jag_controller_mux.v"))
        command.append(str(HERE / "tests" / f"{top}.sv"))
        result = {"name": name, "top": top, "parameters": parameters,
                  "status": "FAIL", "compile_command": command}
        try:
            compiled = subprocess.run(command, capture_output=True, text=True, timeout=60)
            (folder / "compile.stdout.log").write_text(compiled.stdout)
            (folder / "compile.stderr.log").write_text(compiled.stderr)
            result["compile_returncode"] = compiled.returncode
            if compiled.returncode:
                return result
            run_command = [vvp, str(binary)]
            result["run_command"] = run_command
            executed = subprocess.run(run_command, capture_output=True, text=True, timeout=240)
            (folder / "run.stdout.log").write_text(executed.stdout)
            (folder / "run.stderr.log").write_text(executed.stderr)
            result["run_returncode"] = executed.returncode
            records = [json.loads(line[7:]) for line in executed.stdout.splitlines()
                       if line.startswith("RESULT ")]
            result["result_records"] = records
            if executed.returncode == 0 and len(records) == 1 and records[0].get("status") == "PASS":
                result["status"] = "PASS"
        except (subprocess.TimeoutExpired, OSError, json.JSONDecodeError) as exc:
            result["error"] = str(exc)
        finally:
            result["logs"] = {str(p.relative_to(output)): sha256(p)
                              for p in sorted(folder.glob("*.log"))}
        return result

    results = {}
    with ThreadPoolExecutor(max_workers=min(args.jobs, len(test_cases))) as executor:
        pending = {executor.submit(run_case, case): case[0] for case in test_cases}
        for future in as_completed(pending):
            result = future.result()
            results[result["name"]] = result
            print(f"{result['name']}: {result['status']}", flush=True)
    ordered_results = [results[case[0]] for case in test_cases]
    version = subprocess.run([iverilog, "-V"], capture_output=True, text=True, timeout=10)
    version_text = version.stdout + version.stderr
    (output / "iverilog-version.original.log").write_text(version_text)
    inputs = sources + sorted((HERE / "tests").glob("*.sv")) + [Path(__file__).resolve()]
    manifest = {
        "status": "PASS_DIGITAL_SIMULATIONS_ONLY" if all(r["status"] == "PASS" for r in ordered_results) else "FAIL",
        "checked_at": datetime.now(timezone.utc).isoformat(),
        "source_root": str(HERE),
        "output_root": str(output),
        "simulator": version_text.splitlines()[0] if version_text else "unknown",
        "accepted_driver_sha256": DRIVER_SHA256,
        "clock_contract": {
            "source_frequency_mhz": 50.0,
            "pll_destination_frequencies_mhz": [106.363636, 53.181818],
            "simulation_destination_half_periods_ps": [4701, 9402],
            "simulation_resolution_ps": 1,
        },
        "source_files": {str(p.relative_to(HERE)): sha256(p) for p in inputs},
        "external_source_files": {
            "rtl/jag_controller_mux.v": sha256(HERE.parent / "rtl" / "jag_controller_mux.v"),
            "Jaguar.sv": sha256(HERE.parent / "Jaguar.sv"),
        },
        "tests": ordered_results,
        "limits": [
            "Synthetic protocol reports, not physical BlissSTer controller captures",
            "Profile 1 is an explicit documentary HID/payload contract, not installed firmware identification",
            "Profile 2 is a historical Star-HID3 table hypothesis, not an automatic alias",
            "Profile 3 fixtures use published default layouts and proposed action mappings, not physical captures",
            "Analogue coordinates and boundaries are synthetic; no physical 5200 or Intellivision calibration is claimed",
            "Atari 5200 uses the chosen sheet/Coleco axis and Start/Pause contract despite conflicting vendor layouts; physical confirmation is pending",
            "Intellivision disc XY calibration and the actual firmware's 16-position reports remain unverified",
            "Atari7800 ID4 uses only two buttons/HAT and preserves USB/Numstick keypad ownership; actual firmware reports remain unverified",
            "Reserved composition kinds 6-7 must be rejected; this is a simulated validity policy, not hardware acceptance",
            "Jaguar.sv is source-hashed; these controller tests do not elaborate the complete Jaguar FPGA design",
            "No Quartus compilation, RBF, FPGA timing acceptance or physical validation",
            "Bundled-data CDC still needs physical implementation/constraint review",
            "Top-level and Single/Dual project validation are separate checks",
        ],
    }
    target = output / "VALIDATION.json"
    target.write_text(json.dumps(manifest, indent=2) + "\n")
    print(f"{manifest['status']}: {target}", flush=True)
    return 0 if manifest["status"] == "PASS_DIGITAL_SIMULATIONS_ONLY" else 1


if __name__ == "__main__":
    sys.exit(main())

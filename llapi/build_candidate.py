#!/usr/bin/env python3
"""Compile one pinned-profile Jaguar candidate and retain every acceptance gate."""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import re
import resource
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
REVISIONS = {"single": "Jaguar_LLAPI_Single", "dual": "Jaguar_LLAPI"}
REQUIRED_TIMING = {"setup", "hold", "recovery", "removal", "minimum pulse width"}


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def snapshot_settings(destination: Path) -> dict:
    names = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).split(b"\0")
    paths = [ROOT / os.fsdecode(name) for name in names if name
             and Path(os.fsdecode(name)).suffix in {".qsf", ".qpf", ".qip", ".sdc", ".tcl"}]
    generated_id = ROOT / "build_id.v"
    if generated_id.is_file():
        paths.append(generated_id)
    # Quartus writes these to retain defaults from the original project version.
    # They are generated settings, so they do not appear in git ls-files.
    paths.extend(ROOT.glob("*_assignment_defaults.qdf"))
    hashes = {}
    for source in paths:
        relative = source.relative_to(ROOT)
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)
        hashes[str(relative)] = sha256(target)
    return hashes


def logged(command: list[str], destination: Path, timeout: int | None = None) -> int:
    with destination.open("w") as stream:
        result = subprocess.run(command, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT, timeout=timeout)
    return result.returncode


def runtime_snapshot(destination: Path) -> None:
    disk = shutil.disk_usage(ROOT)
    result = {"system": platform.system(), "machine": platform.machine(),
              "kernel": platform.release(), "cpu_count": os.cpu_count(),
              "disk_total_bytes": disk.total, "disk_free_bytes": disk.free,
              "limits": {name: resource.getrlimit(getattr(resource, name))
                         for name in ("RLIMIT_AS", "RLIMIT_DATA", "RLIMIT_STACK", "RLIMIT_CORE")},
              "linux_files": {}, "network_interfaces": []}
    for name in ("/proc/meminfo", "/proc/self/limits", "/sys/fs/cgroup/memory.max",
                 "/sys/fs/cgroup/memory.current", "/sys/fs/cgroup/memory.events"):
        path = Path(name)
        if path.is_file():
            result["linux_files"][name] = path.read_text(errors="replace")
    for interface in sorted(Path("/sys/class/net").glob("*")):
        address = interface / "address"
        if address.is_file():
            value = address.read_text().strip()
            result["network_interfaces"].append({"name": interface.name,
                                                  "has_nonzero_mac": value != "00:00:00:00:00:00"})
    destination.write_text(json.dumps(result, indent=2) + "\n")


def timing_gate(report: Path, output: Path) -> bool:
    result = {"accepted": False, "report": str(report), "required_categories": sorted(REQUIRED_TIMING)}
    try:
        raw = report.read_text(errors="replace")
        rows = [(kind.strip(), float(number)) for kind, number in re.findall(
            r"Worst-case ([A-Za-z ]+?) slack is\s+(\S+)", raw)]
        if not rows or any(not math.isfinite(value) for _, value in rows):
            raise ValueError("Missing or non-finite timing values")
        missing = REQUIRED_TIMING - {kind for kind, _ in rows}
        if missing:
            raise ValueError(f"Missing timing categories: {sorted(missing)}")
        result.update({"report_sha256": sha256(report), "all_reported_rows": rows,
                       "worst_slack_ns": {kind: min(v for k, v in rows if k == kind)
                                          for kind in sorted(REQUIRED_TIMING)},
                       "accepted": all(value >= 0 for _, value in rows)})
    except (OSError, ValueError) as exc:
        result["error"] = str(exc)
    output.write_text(json.dumps(result, indent=2, allow_nan=False) + "\n")
    print(json.dumps(result, allow_nan=False), flush=True)
    return result["accepted"]


def cdc_gate(receipt: Path) -> dict:
    result = json.loads(receipt.read_text())
    if result.get("schema_version") != 1 or result.get("accepted") is not True:
        raise RuntimeError("Missing or rejected structured physical CDC receipt")
    if result.get("total_data_paths") != 50:
        raise RuntimeError("CDC receipt does not cover all 50 dynamic registered data paths")
    bound, delay = result.get("bound_ns"), result.get("max_data_path_delay_ns")
    if (isinstance(bound, bool) or isinstance(delay, bool)
            or not isinstance(bound, (int, float)) or not isinstance(delay, (int, float))
            or not math.isfinite(bound) or not math.isfinite(delay)
            or bound != 8.0 or not 0 <= delay <= bound):
        raise RuntimeError("CDC routed delay does not meet the reviewed 8 ns bound")
    return result


def retain_experimental_rbf(report_dir: Path, rbf: Path, info: dict) -> Path | None:
    """Retain a compiled, rejected binary for explicit experimental review only."""
    if not info["compile_success"] or info["candidate_accepted"]:
        return None
    if not rbf.is_file() or rbf.stat().st_size == 0:
        return None
    binary = {"name": rbf.name, "bytes": rbf.stat().st_size, "sha256": sha256(rbf)}
    if "compiled_rbf" in info and info["compiled_rbf"] != binary:
        raise RuntimeError("Compiled RBF changed before experimental retention")
    info["compiled_rbf"] = binary
    experimental = report_dir / "experimental"
    experimental.mkdir()
    evidence = {}
    for label, relative in (("timing", "TIMING.json"), ("physical_cdc", "cdc/CDC.json")):
        receipt = report_dir / relative
        try:
            evidence[label] = json.loads(receipt.read_text())
        except (OSError, ValueError) as exc:
            evidence[label] = {"status": "evidence unavailable", "error": str(exc)}
    summary = {key: info.get(key) for key in (
        "source_commit", "run_id", "run_attempt", "variant", "revision",
        "driver_version", "controller_profile", "compile_success",
        "five_category_timing_passed", "physical_cdc_passed", "cdc_returncode",
        "candidate_accepted", "hardware_validation", "publication", "error")}
    summary["compiled_rbf"] = binary
    (experimental / "README.md").write_text(
        "# EXPERIMENTAL Jaguar LLAPI — rejected candidate\n\n"
        "This binary compiled successfully, but it did not pass all candidate acceptance checks. "
        "It is retained for explicit experimental review and hardware testing only. "
        "It is not a timing-approved or stable release.\n\n"
        "A false gate result means acceptance was not established; the original receipts below "
        "distinguish measured timing violations from incomplete validation or tool errors. "
        "Physical controller validation remains pending. This retention step does not publish "
        "to Update All or automatically approve any distribution. The workflow retains its "
        "failed status and all stable acceptance gates remain unchanged.\n\n"
        "The dedicated LLAPI build owns USER_IO, so JagLink is unavailable. "
        "It adds two digital LLAPI ports using driver 1.2 and the selected controller profile; "
        "the original menu and autofire behaviour are retained.\n\n"
        "## Build identity and acceptance state\n\n```json\n"
        + json.dumps(summary, indent=2, allow_nan=False)
        + "\n```\n\n## Original timing and CDC receipts\n\n```json\n"
        + json.dumps(evidence, indent=2, allow_nan=False)
        + "\n```\n\nThe accompanying BUILD.json contains the finalized source and report hashes. "
        "Original reports are retained alongside this experimental directory.\n")
    shutil.copyfile(ROOT / "LICENSE", experimental / "JAGUAR-LICENSE.txt")
    target = experimental / rbf.name
    partial = target.with_suffix(".rbf.partial")
    try:
        shutil.copyfile(rbf, partial)
        if partial.stat().st_size != binary["bytes"] or sha256(partial) != binary["sha256"]:
            raise RuntimeError("Experimental RBF copy does not match the compiled binary")
        partial.replace(target)
    finally:
        partial.unlink(missing_ok=True)
    info["experimental_artifact"] = {"path": str(target.relative_to(report_dir)),
                                     "bytes": binary["bytes"], "sha256": binary["sha256"],
                                     "status": "experimental-not-accepted"}
    return experimental


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--variant", required=True, choices=REVISIONS)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    revision = REVISIONS[args.variant]
    report_dir = args.output.resolve() / args.variant
    # A retry must not reuse a previous report, RBF or acceptance receipt.
    if report_dir.exists():
        raise RuntimeError(f"Use a fresh report directory: {report_dir}")
    report_dir.mkdir(parents=True)
    output_dir = ROOT / "output_files_llapi"
    existing = list(output_dir.glob(revision + ".*")) if output_dir.exists() else []
    if existing:
        raise RuntimeError(f"Stale project outputs exist: {[p.name for p in existing]}")

    info = {"schema_version": 1, "variant": args.variant, "revision": revision,
            "started_at": datetime.now(timezone.utc).isoformat(), "seed": 1,
            "controller_profile": 3, "driver_version": "1.2",
            "scope": "LLAPI controller profiles plus equivalent Butch command decode; menu, autofire and clocks unchanged",
            "hardware_validation": "pending", "publication": "not_performed",
            "compile_success": False, "five_category_timing_passed": False,
            "physical_cdc_passed": False, "candidate_accepted": False,
            "source_commit": os.environ.get("GITHUB_SHA"),
            "run_id": os.environ.get("GITHUB_RUN_ID"),
            "run_attempt": os.environ.get("GITHUB_RUN_ATTEMPT"),
            "build_image": os.environ.get("BUILD_IMAGE")}
    try:
        source_head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
        if info["source_commit"] != source_head:
            raise RuntimeError("Actions source SHA does not match the checked-out commit")
        if subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=no"], cwd=ROOT).strip():
            raise RuntimeError("Tracked source was modified before the build")
        tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).split(b"\0")
        info["source_files_sha256"] = {os.fsdecode(name): sha256(ROOT / os.fsdecode(name))
                                        for name in tracked if name and (ROOT / os.fsdecode(name)).is_file()}
        info["precompile_settings_sha256"] = snapshot_settings(report_dir / "original-settings")
        base_qsf = (ROOT / ("Jaguar_Single.qsf" if args.variant == "single" else "Jaguar.qsf")).read_text()
        seeds = re.findall(r"(?im)^\s*set_global_assignment\s+-name\s+seed\s+(\d+)\s*$", base_qsf)
        if seeds != ["1"]:
            raise RuntimeError(f"Unexpected original project seed: {seeds}")
        version = subprocess.run(["quartus_sh", "--version"], cwd=ROOT, capture_output=True, text=True)
        version_text = version.stdout + version.stderr
        (report_dir / "quartus-version.original.log").write_text(version_text)
        if version.returncode or not re.search(r"20\.1\.1.*Build 720.*Lite Edition", version_text):
            raise RuntimeError("Unexpected Quartus version; do not substitute a different build")
        runtime_snapshot(report_dir / "runtime-before.json")
        info["compile_returncode"] = logged(["quartus_sh", "--flow", "compile", revision],
                                            report_dir / "compile.original.log")
        info["compile_success"] = info["compile_returncode"] == 0
        runtime_snapshot(report_dir / "runtime-after.json")
        info["postcompile_settings_sha256"] = snapshot_settings(report_dir / "compiled-settings")
        # Keep raw reports even when compilation or a later gate fails.
        for source in sorted(output_dir.glob(revision + ".*")):
            if source.is_file() and source.suffix in {".rpt", ".summary", ".smsg", ".done", ".pin"}:
                shutil.copyfile(source, report_dir / source.name)
        sta = report_dir / (revision + ".sta.rpt")
        info["five_category_timing_passed"] = timing_gate(sta, report_dir / "TIMING.json")
        if not info["compile_success"] and "Error (293007)" in (report_dir / "compile.original.log").read_text(errors="replace"):
            # Expose the child process's own exit code/output after an early
            # runtime crash. This diagnostic never upgrades a failed compile.
            try:
                info["diagnostic_map_returncode"] = logged(
                    ["quartus_map", "--read_settings_files=on", "--write_settings_files=off", revision, "-c", revision],
                    report_dir / "diagnostic-map.original.log", timeout=60)
            except subprocess.TimeoutExpired:
                info["diagnostic_map_timeout_seconds"] = 60
            runtime_snapshot(report_dir / "runtime-after-diagnostic.json")
        if info["compile_success"]:
            info["cdc_returncode"] = logged(
                ["quartus_sta", "-t", "llapi/report_cdc.tcl", revision, str(report_dir / "cdc")],
                report_dir / "cdc.original.log")
            # The Tcl gate exits nonzero for unsupported commands, missing
            # registers/paths, incomplete coverage or an exceeded delay bound.
            if info["cdc_returncode"] == 0:
                info["cdc_receipt"] = cdc_gate(report_dir / "cdc/CDC.json")
                info["physical_cdc_passed"] = True
        rbf = output_dir / (revision + ".rbf")
        if rbf.is_file():
            info["compiled_rbf"] = {"name": rbf.name, "bytes": rbf.stat().st_size, "sha256": sha256(rbf)}
        info["candidate_accepted"] = bool(info["compile_success"]
                                           and info["five_category_timing_passed"]
                                           and info["physical_cdc_passed"]
                                           and rbf.is_file() and rbf.stat().st_size > 0)
        if info["candidate_accepted"]:
            candidate = report_dir / "candidate"
            candidate.mkdir()
            shutil.copyfile(rbf, candidate / rbf.name)
            shutil.copyfile(ROOT / "llapi/README.md", candidate / "README.md")
            shutil.copyfile(ROOT / "LICENSE", candidate / "JAGUAR-LICENSE.txt")
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as exc:
        info["error"] = str(exc)
        info["candidate_accepted"] = False
    finally:
        experimental = None
        try:
            experimental = retain_experimental_rbf(report_dir, output_dir / (revision + ".rbf"), info)
        except (OSError, RuntimeError, ValueError) as exc:
            info["experimental_retention_error"] = str(exc)
        info["finished_at"] = datetime.now(timezone.utc).isoformat()
        info["report_files_sha256"] = {str(p.relative_to(report_dir)): sha256(p)
                                        for p in sorted(report_dir.rglob("*")) if p.is_file()}
        (report_dir / "BUILD.json").write_text(json.dumps(info, indent=2, allow_nan=False) + "\n")
        if info["candidate_accepted"]:
            shutil.copyfile(report_dir / "BUILD.json", report_dir / "candidate/BUILD.json")
        if experimental is not None:
            shutil.copyfile(report_dir / "BUILD.json", experimental / "BUILD.json")
    print(json.dumps({key: value for key, value in info.items()
                      if key not in {"source_files_sha256", "report_files_sha256"}}, indent=2), flush=True)
    return 0 if info["candidate_accepted"] else 1


if __name__ == "__main__":
    sys.exit(main())

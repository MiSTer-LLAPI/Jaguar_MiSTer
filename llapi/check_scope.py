#!/usr/bin/env python3
"""Check LLAPI boundaries and the exact equivalent Butch command transformation."""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BASE = "d1b6a9d80e576edac57e9b5fc60eb8fe16f0bd38"
DRIVER_SHA256 = "e25b23648bab350b452ddf95bc0c02bc0d53407a7751d3ca95de125f6c5de88a"
MODIFIED_BASE_FILES = {"Jaguar.sv", "sys/sys_top.v"}
STRUCTURAL_BASE_FILES = {"rtl/Butch/butch.v"}
NEW_ROOT_FILES = {"Jaguar_LLAPI.qpf", "Jaguar_LLAPI.qsf",
                  "Jaguar_LLAPI_Single.qpf", "Jaguar_LLAPI_Single.qsf", "sys/pll_q20.qip"}


def git(*args: str) -> bytes:
    return subprocess.check_output(["git", *args], cwd=ROOT)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def normalized_preprocess(data: bytes) -> bytes:
    # The real Verilog preprocessor leaves blank lines for excluded directives.
    # Preserve every other byte, including string contents and identifiers.
    return b"\n".join(line.rstrip() for line in data.splitlines() if line.strip())


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--iverilog", default="iverilog")
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    simulator = shutil.which(args.iverilog)
    if not simulator:
        parser.error("Icarus Verilog is required for the macro-off comparisons")
    args.output.mkdir(parents=True, exist_ok=True)
    base_names = git("ls-tree", "-r", "--name-only", BASE).decode().splitlines()
    changed_names = git("diff", "--name-only", BASE, "--").decode().splitlines()
    changed = sorted(set(changed_names).intersection(base_names))
    if set(changed) != MODIFIED_BASE_FILES | STRUCTURAL_BASE_FILES:
        raise RuntimeError(f"Unexpected changes to pinned base: {changed}")
    # This is not a blanket exception for Butch changes. Reconstruct the one
    # reviewed if-to-case rewrite from the pinned, hash-checked original and
    # compare the entire candidate file byte for byte. The workflow additionally
    # runs exhaustive four-state opcode selection and full-module differential
    # simulation. No other core RTL, state, latency or constraint change is allowed.
    spec = importlib.util.spec_from_file_location(
        "butch_equivalence", ROOT / "llapi/tests/run_butch_equivalence.py")
    butch_check = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(butch_check)
    butch_proof = butch_check.verify_butch_transform(ROOT, BASE)
    actual_names = git("ls-files", "--cached", "--others", "--exclude-standard").decode().splitlines()
    new_names = sorted(set(actual_names) - set(base_names))
    invalid_new = [n for n in new_names if n not in NEW_ROOT_FILES
                   and not n.startswith("llapi/")
                   and n != ".github/workflows/jaguar-llapi.yml"]
    if invalid_new:
        raise RuntimeError(f"Unexpected files outside LLAPI scope: {invalid_new}")
    source = (ROOT / "Jaguar.sv").read_bytes()
    original = git("show", f"{BASE}:Jaguar.sv")
    menu_pattern = rb"localparam CONF_STR = \{.*?\r?\n\};"
    menu = re.findall(menu_pattern, source, flags=re.S)
    base_menu = re.findall(menu_pattern, original, flags=re.S)
    if len(menu) != 1 or menu != base_menu:
        raise RuntimeError("Jaguar menu/status definition changed")
    driver = (ROOT / "llapi/rtl/llapi_protocol.sv").read_bytes()
    if digest(driver) != DRIVER_SHA256:
        raise RuntimeError("Accepted driver bytes changed")

    comparisons = []
    with tempfile.TemporaryDirectory(prefix="jaguar-llapi-scope-") as work:
        temporary = Path(work)
        # Build date is deliberately constant for both inputs in this comparison.
        (temporary / "build_id.v").write_text('`define BUILD_DATE "000000"\n')
        for name in sorted(MODIFIED_BASE_FILES):
            base_file = temporary / (name.replace("/", "_") + ".base.v")
            base_file.write_bytes(git("show", f"{BASE}:{name}"))
            for hardware in ("single", "dual"):
                outputs = []
                for label, input_file in (("base", base_file), ("current", ROOT / name)):
                    output_file = temporary / f"{base_file.stem}.{hardware}.{label}.pp"
                    command = [simulator, "-g2012", "-E", "-I", str(temporary), "-I", str(ROOT)]
                    if hardware == "dual":
                        command += ["-DMISTER_DUAL_SDRAM=1"]
                    command += ["-o", str(output_file), str(input_file)]
                    subprocess.run(command, cwd=ROOT, check=True, capture_output=True)
                    outputs.append(normalized_preprocess(output_file.read_bytes()))
                if outputs[0] != outputs[1]:
                    raise RuntimeError(f"LLAPI-disabled source changed: {name} / {hardware}")
                comparisons.append({"source": name, "hardware": hardware,
                                    "normalized_preprocessed_sha256": digest(outputs[0]),
                                    "identical": True})

    for project, base in (("Jaguar_LLAPI", "Jaguar"), ("Jaguar_LLAPI_Single", "Jaguar_Single")):
        qsf = (ROOT / (project + ".qsf")).read_text()
        if f"source {base}.qsf" not in qsf or '"JAGUAR_LLAPI_PROFILE=3"' not in qsf:
            raise RuntimeError(f"Unexpected LLAPI project/profile: {project}")
    result = {"status": "PASS_LLAPI_AND_EQUIVALENT_BUTCH_SCOPE", "base_commit": BASE,
              "modified_base_files": changed, "new_files": new_names,
              "menu_sha256": digest(menu[0]), "accepted_driver_sha256": digest(driver),
              "macro_off_comparisons": comparisons,
              "structural_core_transformations": [butch_proof],
              "unchanged_base_file_count": len(base_names) - len(changed),
              "limits": ["Source preservation check, not FPGA compilation or a physical controller test"]}
    (args.output / "SCOPE.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({"status": result["status"], "macro_off_comparisons": len(comparisons),
                      "unchanged_base_files": result["unchanged_base_file_count"]}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
"""Check preparatory Jaguar adapters against the pinned, unmodified upstream.

This is digital simulation, not a Quartus build, STA report or hardware test.
"""
import argparse
import hashlib
import json
import pathlib
import re
import shutil
import subprocess
from datetime import datetime, timezone

BASE = "43a761d77751bd1f84ca5e13d67c47838877539b"
HERE = pathlib.Path(__file__).resolve().parent


def sha(data):
    return hashlib.sha256(data).hexdigest()


def command(args, **kwargs):
    result = subprocess.run([str(x) for x in args], text=True, capture_output=True, **kwargs)
    if result.returncode:
        raise RuntimeError(f"Command failed ({result.returncode}): {args}\n{result.stdout}{result.stderr}")
    return result.stdout, result.stderr


def input_name(path, source, output):
    """Keep evidence labels stable across separate source/output checkouts."""
    for label, root in (("generated", output), ("source", source), ("prep", HERE)):
        try:
            relative = path.resolve().relative_to(root.resolve())
        except ValueError:
            continue
        return label + "/" + relative.as_posix()
    raise RuntimeError("Input outside the known evidence roots: " + path.name)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", type=pathlib.Path, required=True,
                    help="Clean upstream checkout at the pinned commit")
    ap.add_argument("--output", type=pathlib.Path, default=HERE / "checks")
    ap.add_argument("--iverilog", default=shutil.which("iverilog") or "iverilog")
    ap.add_argument("--vvp", default=shutil.which("vvp") or "vvp")
    args = ap.parse_args()
    source = args.source.resolve()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    head, _ = command(["git", "-C", source, "rev-parse", "HEAD"])
    if head.strip() != BASE:
        raise RuntimeError("Upstream HEAD differs from the reviewed base")
    diff, _ = command(["git", "-C", source, "status", "--porcelain", "--untracked-files=no"])
    if diff.strip():
        raise RuntimeError("Upstream tracked files must remain unchanged")

    top = (source / "Jaguar.sv").read_text()
    begin = top.index("wire [31:0] joystick_p1 =")
    end = top.index("always @(posedge clk_sys) begin", begin)
    # These statements are copied verbatim from the immutable core, not rewritten.
    original = top[begin:end]
    p2 = re.search(r"\.joystick_1\(\s*(\{joystick_p2\[31:9\].*?\})\s*\)", top)
    if not p2:
        raise RuntimeError("Original P2 pause expression not found")
    reference = top[:top.index("module emu")] + """module jaguar_upstream_reference (
input wire [31:0] joystick_0,joystick_1,
input wire [15:0] analog_0_l,analog_0_r,analog_1_l,analog_1_r,
input wire [8:0] spinner_0,spinner_1,
input wire swap_p1p2,keyboard_joystick_en,numstick_en,p1p2pause_active,
input wire [20:0] keyboard_joystick,
input wire [11:0] numstick_keypad,
output wire [31:0] joy0,joy1,
output wire [15:0] a0l,a0r,a1l,
output wire [8:0] s0,s1
);
""" + original + "\nassign joy0=joystick_0_mux;\nassign joy1=" + p2.group(1) + ";\n" + """
assign a0l=analog_p1_l; assign a0r=analog_p1_r; assign a1l=analog_p2_l;
assign s0=spinner_p1; assign s1=spinner_p2;
endmodule
"""
    reference_path = output / "upstream_reference.sv"
    reference_path.write_text(reference)
    names = ["right", "left", "down", "up", "a", "b", "c", "option", "pause",
             "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "star", "hash"]
    ports = [".col_n(col_n)", ".row_n(row_n)"]
    ports += [f".but_{name}(joy[{bit}])" for bit, name in enumerate(names)]
    probe = "module jaguar_matrix_probe(input wire [31:0] joy,input wire [3:0] col_n,output wire [5:0] row_n);\n"
    probe += "jag_controller_mux original_matrix(" + ",".join(ports) + ");\nendmodule\n"
    probe_path = output / "matrix_probe.sv"
    probe_path.write_text(probe)
    results = {}
    cases = [
        ("input_frontend", [HERE / "rtl/jaguar_input_frontend.sv", reference_path, probe_path,
                            source / "rtl/jag_controller_mux.v", HERE / "tests/tb_input_frontend.sv"]),
        ("user_port_owner", [HERE / "rtl/jaguar_user_port_owner.sv", HERE / "tests/tb_user_port_owner.sv"]),
    ]
    for name, files in cases:
        binary = output / (name + ".vvp")
        cout, cerr = command([args.iverilog, "-g2012", "-Wall", "-s", "tb_" + name, "-o", binary, *files])
        log, err = command([args.vvp, binary])
        if "PASS " + name not in log:
            raise RuntimeError(f"Missing PASS marker for {name}")
        (output / (name + ".log")).write_text(cout + cerr + log + err)
        results[name] = {"status": "PASS", "output": log.strip(), "warnings": cerr.strip(),
                         "inputs": {input_name(p, source, output): sha(p.read_bytes()) for p in files}}
        print(log.strip())
    version_out, version_err = command([args.iverilog, "-V"])
    (output / "iverilog-version.txt").write_text(version_out + version_err)
    report = {
        "checked_at": datetime.now(timezone.utc).isoformat(),
        "status": "PASS_PREPARATORY_DIGITAL_SIMULATIONS_ONLY",
        "upstream_repository": "https://github.com/MiSTer-devel/Jaguar_MiSTer",
        "upstream_commit": BASE,
        "upstream_tree": command(["git", "-C", source, "rev-parse", "HEAD^{tree}"])[0].strip(),
        "upstream_tracked_files_unchanged": True,
        "original_files": {p: sha((source / p).read_bytes()) for p in [
            "Jaguar.sv", "rtl/jaguar.v", "rtl/jag_controller_mux.v", "sys/sys_top.v",
            "Jaguar.qsf", "Jaguar_Single.qsf", "Jaguar.sdc", "Jaguar_Single.sdc",
            "files.qip", "files_Single.qip"]},
        "cases": results,
        "limits": ["No raw LLAPI Jaguar button decoder or CDC integrated",
                   "No native Jaguar SNAC reader or adapter pinout implemented",
                   "No upstream source/QIP/menu modification",
                   "No Quartus build, RBF, STA, timing acceptance, publication or hardware validation",
                   "sys_top SW[1] can override USER_IO 2/4/5 with HDMI audio independently of this adapter"],
    }
    (output / "CHECKS.json").write_text(json.dumps(report, indent=2) + "\n")


if __name__ == "__main__":
    main()

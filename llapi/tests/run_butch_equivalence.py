#!/usr/bin/env python3
"""Verify the narrowly defined Butch DSA if-to-case transformation and simulate it.

This is a functional-equivalence gate, not evidence of improved routed timing.
Only the 33 disjoint opcode guards may change. The original branch bodies and
the entire file before/after the decoder must be byte-identical to the pinned
comparison base. No registers, cycles, clocks, enables or lookup tables change.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
BASE = "d1b6a9d80e576edac57e9b5fc60eb8fe16f0bd38"
TARGET = "rtl/Butch/butch.v"
SOURCE_SHA256 = "6e7641a4a6c4cb737b7cb9d0d105f36a5af3e6b392c1b4d11b4f7b6f347684fe"


def sha256(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def require(condition: bool, message: str) -> None:
    if not condition:
        raise RuntimeError(message)


def reference_source(root: Path, baseline: str = BASE) -> str:
    raw = subprocess.check_output(["git", "show", f"{baseline}:{TARGET}"], cwd=root)
    require(sha256(raw) == SOURCE_SHA256, "Unreviewed baseline Butch source hash")
    require(b"\r" not in raw, "Unexpected baseline line endings")
    return raw.decode("utf-8")


def expected_transform(source: str) -> tuple[str, dict]:
    """Return the one allowed transformed source, with independently checkable guards."""
    def blank(match: re.Match) -> str:
        return "".join("\n" if char == "\n" else " " for char in match.group())

    # Preserve offsets while hiding comments/strings from begin/end matching.
    clean = re.sub(r'/\*.*?\*/|//[^\n]*|"(?:\\.|[^"\\])*"', blank, source, flags=re.S)
    outer = source.index("\t\tif (ds_a) begin\n", source.index("if (wet && ain"))
    outer_begin = clean.index("begin", outer)
    stack, blocks = [], []
    current = None
    for match in re.finditer(r"\b(begin|end)\b", clean[outer_begin:]):
        pos = outer_begin + match.start()
        if match.group() == "begin":
            if len(stack) == 1:
                start = source.rfind("\n", 0, pos) + 1
                header = re.fullmatch(r"\t{3}if \((.*)\) ", source[start:pos])
                require(header is not None, "Unexpected statement in DSA decoder")
                current = {"start": start, "begin": pos, "condition": header.group(1)}
            stack.append(pos)
        else:
            require(bool(stack), "Unbalanced baseline decoder")
            stack.pop()
            if len(stack) == 1:
                require(current is not None, "Missing decoder block")
                current.update(end=pos, stop=pos+3)
                blocks.append(current)
                current = None
            if not stack:
                break
    require(len(blocks) == 33, "Expected exactly 33 original opcode guards")
    for block in blocks:
        condition = block["condition"]
        exact = re.fullmatch(r"din\[15:8\]==8'h([0-9A-Fa-f]+)", condition)
        if exact:
            codes = [int(exact.group(1), 16)]
        else:
            bounded = re.fullmatch(
                r"\(din\[15:8\] >= 8'h([0-9A-Fa-f]+)\) && \(din\[15:8\] <= 8'h([0-9A-Fa-f]+)\)",
                condition)
            require(bounded is not None, "Unreviewed opcode expression")
            codes = list(range(int(bounded.group(1),16), int(bounded.group(2),16)+1))
        block["codes"] = codes
    all_codes = [code for block in blocks for code in block["codes"]]
    require(len(all_codes) == len(set(all_codes)) == 41, "Opcode guards overlap or changed")
    binary_selection = []
    for opcode in range(256):
        matches = [i for i, block in enumerate(blocks) if opcode in block["codes"]]
        require(len(matches) <= 1, f"Overlapping original guards for {opcode}")
        binary_selection.append(matches[0]+1 if matches else 0)

    prefix, suffix = source[:blocks[0]["start"]], source[blocks[-1]["stop"]:]
    replacement = ("\t\t\t// Disjoint opcodes: keep the original bodies and update priority,\n"
                   "\t\t\t// while expressing the command selection as a parallel case.\n"
                   "\t\t\tcase (din[15:8])\n")
    branches = []
    for i, block in enumerate(blocks):
        if i:
            gap_start, gap_end = blocks[i-1]["stop"], block["start"]
            require(not clean[gap_start:gap_end].strip(), "Executable statement between opcode guards")
            replacement += source[gap_start:gap_end]
        label = ", ".join(f"8'h{code:02X}" for code in block["codes"])
        body = source[block["begin"]+5:block["end"]]
        replacement += f"\t\t\t{label}: begin" + body + "end"
        branches.append({"original_condition": block["condition"], "case_codes": block["codes"],
                         "body_sha256": sha256(body.encode())})
    replacement += "\n\t\t\tdefault: begin end\n\t\t\tendcase"
    expected = prefix + replacement + suffix
    proof = {"source_file": TARGET, "source_sha256": sha256(source.encode()),
             "candidate_sha256": sha256(expected.encode()),
             "unchanged_prefix_sha256": sha256(prefix.encode()),
             "unchanged_suffix_sha256": sha256(suffix.encode()),
             "guards": 33, "explicit_opcodes": 41, "binary_opcode_space_checked": 256,
             "binary_selection_sha256": sha256(bytes(binary_selection)),
             "pairwise_disjoint": True, "bodies_byte_identical": True,
             "no_changed_state_clock_enable_or_latency": True, "branches": branches}
    return expected, proof


def verify_butch_transform(root: Path, baseline: str = BASE) -> dict:
    """Public entry point for check_scope; rejects every other Butch alteration."""
    expected, proof = expected_transform(reference_source(root, baseline))
    actual = (root / TARGET).read_bytes()
    require(actual == expected.encode("utf-8"),
            "Butch change is not the exact reviewed, body-preserving DSA case transformation")
    proof["baseline_commit"] = baseline
    return proof


def selector_bench(proof: dict) -> str:
    old = "\n".join(f"      if ({b['original_condition'].replace('din[15:8]', 'opcode')}) original_selector = {i+1};"
                    for i,b in enumerate(proof["branches"]))
    new = "\n".join("        " + ", ".join(f"8'h{c:02X}" for c in b["case_codes"])
                    + f": case_selector = {i+1};" for i,b in enumerate(proof["branches"]))
    return """`timescale 1ns/1ps
module tb_opcode_selection;
  function automatic integer original_selector(input logic [7:0] opcode);
    begin
      original_selector=0;
OLD
    end
  endfunction
  function automatic integer case_selector(input logic [7:0] opcode);
    begin
      case(opcode)
NEW
        default: case_selector=0;
      endcase
    end
  endfunction
  integer pattern, bitno, symbols;
  logic [7:0] opcode;
  initial begin
    for(pattern=0;pattern<65536;pattern=pattern+1) begin
      symbols=pattern;
      for(bitno=0;bitno<8;bitno=bitno+1) begin
        case(symbols&3)
          0: opcode[bitno]=1'b0;
          1: opcode[bitno]=1'b1;
          2: opcode[bitno]=1'bx;
          3: opcode[bitno]=1'bz;
        endcase
        symbols=symbols>>2;
      end
      if(original_selector(opcode) !== case_selector(opcode))
        $fatal(1,"opcode selector mismatch: %b",opcode);
    end
    $display("PASS opcode selection: all 65536 four-state opcodes (including all 256 binary opcodes)");
    $finish;
  end
endmodule
""".replace("OLD",old).replace("NEW",new)


def logged(command: list[str], output: Path, timeout: int = 300) -> str:
    with output.open("w") as stream:
        completed = subprocess.run(command, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT,
                                   timeout=timeout)
    text = output.read_text(errors="replace")
    require(completed.returncode == 0, f"Command failed ({completed.returncode}); see {output}\n{text[-2000:]}")
    return text


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--iverilog", default="iverilog")
    parser.add_argument("--vvp", default="vvp")
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    receipt = {"accepted": False, "baseline_commit": BASE,
               "limitation": "Functional equivalence only; routed timing and hardware validation remain required."}
    try:
        proof = verify_butch_transform(ROOT)
        (out/"STRUCTURAL.json").write_text(json.dumps(proof,indent=2)+"\n")
        reference = reference_source(ROOT).replace("module _butch\n","module _butch_reference\n",1)
        (out/"butch_reference.v").write_text(reference)
        (out/"tb_opcode_selection.sv").write_text(selector_bench(proof))
        logged([args.iverilog,"-V"],out/"iverilog-version.log",30)
        logged([args.iverilog,"-g2012","-s","tb_opcode_selection","-o",str(out/"opcodes.vvp"),
                str(out/"tb_opcode_selection.sv")],out/"opcodes-compile.log")
        opcodes = logged([args.vvp,str(out/"opcodes.vvp")],out/"opcodes-run.log")
        require("PASS opcode selection: all 65536 four-state opcodes" in opcodes,
                "Missing exhaustive selector completion")
        print(opcodes.strip(),flush=True)
        bench = ROOT/"llapi/tests/tb_butch_differential.sv"
        logged([args.iverilog,"-g2012","-s","tb_butch_differential","-o",str(out/"differential.vvp"),
                str(bench),str(out/"butch_reference.v"),str(ROOT/TARGET),
                str(ROOT/"rtl/Butch/butch_i2s.v")],out/"differential-compile.log")
        print("Running whole-Butch differential comparison...",flush=True)
        differential = logged([args.vvp,str(out/"differential.vvp")],out/"differential-run.log")
        counts = re.search(r"PASS whole-Butch differential: (\d+) commands, (\d+) clocks",differential)
        require(counts is not None, "Missing differential simulation completion")
        require(tuple(map(int,counts.groups())) == (8711,111303), "Incomplete differential stimulus coverage")
        print(differential.strip(),flush=True)
        receipt.update(accepted=True, four_state_opcodes=65536, binary_opcodes=256,
                       differential_commands=8711, differential_clocks=111303,
                       media_toc_contexts=3, compared_outputs=21, compared_registers=162,
                       compared_array_elements=612, candidate_sha256=proof["candidate_sha256"],
                       testbench_sha256=sha256(bench.read_bytes()),
                       ram_model="Shared behavioral synchronous-address/new-data/zero-init spram; not vendor timing simulation")
    except (OSError,ValueError,RuntimeError,subprocess.SubprocessError) as exc:
        receipt["error"] = str(exc)
        print(str(exc),file=sys.stderr)
    finally:
        receipt["evidence_sha256"] = {p.name:sha256(p.read_bytes()) for p in sorted(out.iterdir())
                                      if p.is_file() and p.suffix in {".json",".log",".sv",".v"}}
        (out/"RESULT.json").write_text(json.dumps(receipt,indent=2)+"\n")
    return 0 if receipt["accepted"] else 1


if __name__ == "__main__":
    sys.exit(main())

"""Failure cases that must never produce an accepted Jaguar candidate."""
from contextlib import redirect_stdout
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location("build_candidate", Path(__file__).parents[1] / "build_candidate.py")
BUILD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(BUILD)


class AcceptanceGates(unittest.TestCase):
    def test_five_timing_categories_and_every_reported_value(self):
        categories = ("setup", "hold", "recovery", "removal", "minimum pulse width")
        base = [f"Worst-case {kind} slack is 0.001\n" for kind in categories]
        cases = {
            "all_positive": ("".join(base), True),
            "exact_zero": ("".join(base).replace("0.001", "0.000"), True),
            "later_negative_corner": ("".join(base) + "Worst-case setup slack is -0.001\n", False),
            "missing_pulse_width": ("".join(base[:-1]), False),
            "not_a_number": ("".join(base).replace("0.001", "nan", 1), False),
            "infinite_slack": ("".join(base).replace("0.001", "inf", 1), False),
            "invalid_number": ("".join(base).replace("0.001", "N/A", 1), False),
            "empty_report": ("", False),
            "missing_report": (None, False),
        }
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for name, (raw, accepted) in cases.items():
                with self.subTest(name=name):
                    report, output = root / (name + ".sta.rpt"), root / (name + ".json")
                    if raw is not None:
                        report.write_text(raw)
                    with redirect_stdout(io.StringIO()):
                        actual = BUILD.timing_gate(report, output)
                    self.assertEqual(actual, accepted)
                    self.assertIs(json.loads(output.read_text())["accepted"], accepted)

    def test_cdc_requires_complete_finite_routed_proof(self):
        base = {"schema_version": 1, "accepted": True, "total_data_paths": 50,
                "bound_ns": 8.0, "max_data_path_delay_ns": 2.5}
        cases = [({}, True), ({"total_data_paths": 44}, False),
                 ({"total_data_paths": 49}, False), ({"total_data_paths": 51}, False),
                 ({"accepted": "true"}, False), ({"accepted": False}, False),
                 ({"bound_ns": 16.0}, False), ({"max_data_path_delay_ns": 8.001}, False),
                 ({"max_data_path_delay_ns": float("nan")}, False),
                 ({"max_data_path_delay_ns": True}, False),
                 ({"max_data_path_delay_ns": None}, False)]
        with tempfile.TemporaryDirectory() as directory:
            receipt = Path(directory) / "CDC.json"
            for update, accepted in cases:
                with self.subTest(update=update):
                    receipt.write_text(json.dumps({**base, **update}))
                    if accepted:
                        self.assertTrue(BUILD.cdc_gate(receipt)["accepted"])
                    else:
                        with self.assertRaises(RuntimeError):
                            BUILD.cdc_gate(receipt)


if __name__ == "__main__":
    unittest.main()

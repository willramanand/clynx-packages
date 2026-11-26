#!/usr/bin/env python3
"""End-to-end validation of P4.3 workbench, Lumen shell, Ember & Ash proof screens + baselines."""

from __future__ import annotations

import json
import pathlib
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from test_bindgen import CRUXC, REPO_ROOT


SCREENS = [
    ("workbench.uix", "ptah.Workbench", "Workbench"),
    ("lumen_shell.uix", "veryaos.LumenShell", "VeryaOS Lumen"),
    ("ember_ash_hud.uix", "vortex.EmberAshHud", "Ember"),
]


class WorkbenchParityTest(unittest.TestCase):
    _tmp_dir_obj: tempfile.TemporaryDirectory[str]
    ptah_exe: pathlib.Path

    @classmethod
    def setUpClass(cls) -> None:
        cls._tmp_dir_obj = tempfile.TemporaryDirectory()
        cls.ptah_exe = pathlib.Path(cls._tmp_dir_obj.name) / "ptah.exe"
        build = subprocess.run(
            [
                CRUXC,
                "build",
                str(REPO_ROOT / "tools" / "ptah-cli" / "main.cx"),
                "--module-root",
                str(REPO_ROOT / "src"),
                "--cache-root",
                str(pathlib.Path(cls._tmp_dir_obj.name) / ".cache"),
                "-o",
                str(cls.ptah_exe),
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if build.returncode != 0:
            raise AssertionError(f"cruxc build ptah.exe failed:\n{build.stdout}\n{build.stderr}")

    @classmethod
    def tearDownClass(cls) -> None:
        cls._tmp_dir_obj.cleanup()

    def test_proof_screens_compile_inspect_and_generate_veneers(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            out_dir = pathlib.Path(td)
            for fname, comp_name, a11y_marker in SCREENS:
                uix_path = REPO_ROOT / "examples" / "workbench" / fname
                self.assertTrue(uix_path.exists(), f"missing {uix_path}")

                chk = subprocess.run(
                    [str(self.ptah_exe), "check", str(uix_path), "--json"],
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(chk.returncode, 0, f"ptah check failed for {fname}:\n{chk.stdout}\n{chk.stderr}")

                uib_path = out_dir / (fname + ".uib")
                meta_path = out_dir / (fname + ".meta.json")
                bld = subprocess.run(
                    [str(self.ptah_exe), "build", str(uix_path), "-o", str(uib_path), "--meta", str(meta_path)],
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(bld.returncode, 0, f"ptah build failed for {fname}:\n{bld.stdout}\n{bld.stderr}")

                insp = subprocess.run(
                    [str(self.ptah_exe), "inspect", str(uib_path), "--a11y", "--json"],
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(insp.returncode, 0, f"ptah inspect failed for {fname}:\n{insp.stdout}\n{insp.stderr}")
                idata = json.loads(insp.stdout)
                self.assertEqual(idata["components"][0]["name"], comp_name)
                self.assertIn(a11y_marker, idata["a11y_dump"])

                if fname == "workbench.uix":
                    cpp_out = out_dir / "workbench_veneer.hpp"
                    cx_out = out_dir / "workbench_veneer.cx"
                    for lang, dst in [("cpp", cpp_out), ("crux", cx_out)]:
                        bg = subprocess.run(
                            [str(self.ptah_exe), "bindgen", "--meta", str(meta_path), "--lang", lang, "--out", str(dst)],
                            capture_output=True,
                            text=True,
                            check=False,
                        )
                        self.assertEqual(bg.returncode, 0, f"bindgen {lang} failed:\n{bg.stderr}")
                        self.assertTrue(dst.exists() and dst.stat().st_size > 200)

    def test_perf_baselines_file_valid(self) -> None:
        base_path = REPO_ROOT / "docs" / "perf-baselines-p4.json"
        self.assertTrue(base_path.exists(), "docs/perf-baselines-p4.json must exist")
        data = json.loads(base_path.read_text(encoding="utf-8"))
        self.assertEqual(data["milestone"], "P4.3")
        self.assertIn("Rhift G2", data["gpu_status"])
        m = data["ptah_crux_measured"]
        self.assertGreater(m["startup_compile_mount_frame_us"], 0)
        self.assertGreater(m["layout_10k_full_us"], m["layout_10k_incremental_us"])
        self.assertEqual(m["idle_events"], 0)
        self.assertGreater(data["comparison"]["working_set_reduction_ratio"], 1.0)

    def test_perf_gate_evaluator_detects_regressions(self) -> None:
        sys.path.insert(0, str(REPO_ROOT / "tools"))
        import check_perf_gate

        baseline = json.loads((REPO_ROOT / "docs" / "perf-baselines-p4.json").read_text(encoding="utf-8"))
        ok_failures = check_perf_gate.evaluate_perf_gate(
            baseline["ptah_crux_measured"],
            baseline["binaries_release_bytes"],
            baseline,
        )
        self.assertEqual(ok_failures, [])

        bad_measured = dict(baseline["ptah_crux_measured"])
        bad_measured["peak_working_set_bytes"] = baseline["ptah_crux_measured"]["peak_working_set_bytes"] * 3
        bad_sizes = dict(baseline["binaries_release_bytes"])
        bad_sizes["ptah_cli_exe"] = baseline["binaries_release_bytes"]["ptah_cli_exe"] * 2
        bad_failures = check_perf_gate.evaluate_perf_gate(bad_measured, bad_sizes, baseline)
        self.assertTrue(any("peak_working_set_bytes" in f for f in bad_failures))
        self.assertTrue(any("ptah_cli_exe" in f for f in bad_failures))


if __name__ == "__main__":
    unittest.main()

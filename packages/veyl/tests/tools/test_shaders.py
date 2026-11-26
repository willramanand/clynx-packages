#!/usr/bin/env python3
"""Verify offline Slang shader compilation (DXIL sm_6_6 + SPIR-V 1.5) and GPU struct parity."""

from __future__ import annotations

import json
import pathlib
import subprocess
import sys
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
COMPILE_SCRIPT = REPO_ROOT / "tools" / "compile_shaders.py"


class ShaderBuildTest(unittest.TestCase):
    def test_compile_all_shaders_dxil_spirv_and_layout_parity(self) -> None:
        res = subprocess.run(
            [sys.executable, str(COMPILE_SCRIPT), "--check"],
            cwd=REPO_ROOT,
            capture_output=True,
            text=True,
            timeout=120,
            check=False,
        )
        self.assertEqual(res.returncode, 0, msg=f"stderr:\n{res.stderr}\nstdout:\n{res.stdout}")
        summary = json.loads(res.stdout)
        self.assertEqual(summary["count"], 9)
        by_entry = {e["entry"]: e for e in summary["entrypoints"]}
        self.assertIn("vs_quad", by_entry)
        self.assertIn("fs_path", by_entry)
        self.assertEqual(by_entry["vs_quad"]["strides"].get("g_quads"), 64)
        self.assertEqual(by_entry["fs_quad"]["strides"].get("g_paint_words"), 16)
        self.assertEqual(by_entry["fs_path"]["strides"].get("g_quads"), 64)


if __name__ == "__main__":
    unittest.main()

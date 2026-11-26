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
        self.assertEqual(summary["count"], 10)
        by_name = {e["name"]: e for e in summary["entrypoints"]}
        self.assertIn("quad_vs", by_name)
        self.assertIn("quad_ps", by_name)
        self.assertIn("path_slug_ps", by_name)
        self.assertIn("composite_ps", by_name)
        self.assertIn("backdrop_blur_down_ps", by_name)
        self.assertIn("backdrop_blur_up_ps", by_name)
        self.assertEqual(by_name["quad_vs"]["sizes"].get("g_quads"), 65536)
        self.assertEqual(by_name["quad_ps"]["sizes"].get("g_paint_words"), 65536)
        self.assertEqual(by_name["quad_vs"]["sizes"].get("g_frame"), 32)
        self.assertEqual(by_name["path_slug_ps"]["sizes"].get("g_quads"), 65536)


if __name__ == "__main__":
    unittest.main()

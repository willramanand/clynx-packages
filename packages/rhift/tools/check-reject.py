#!/usr/bin/env python3
"""Automated compile-fail rejection test runner for `tests/reject/*.cx`.

Verifies that every safety invariant enforced by Crux's type/linearity/borrow checker
(E0208 unconsumed linear resources/command lists/frame images, E0202 aliased `&mut`
borrows for nested render passes and resize-during-acquire) fails compilation with
the exact expected diagnostic code.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

EXPECT_RE = re.compile(r"^//\s*expect-error:\s*(E\d{4})\s*$")
DIAG_ERR_RE = re.compile(r":\s*error(?:\s+|\[)(E\d{4})(?:\]|:)")


def toml_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"')


def build_plan(repo_root: Path, fixture_dir: Path, entry_rel: str) -> str:
    rhift_root = repo_root.resolve()
    vk_root = (repo_root / "bindings" / "vulkan").resolve()
    d3d_root = (repo_root / "bindings" / "d3d12").resolve()
    return "\n".join([
        "schema_version = 2",
        'entry_package = "reject_fixture"',
        'profiles = ["dev"]',
        "",
        "[[packages]]",
        'id = "reject_fixture"',
        'name = "reject_fixture"',
        'version = "0.1.0"',
        f'root = "{toml_escape(str(fixture_dir.resolve()))}"',
        'source_root = "."',
        f'entry = "{toml_escape(entry_rel)}"',
        'dependencies = { rhift = "rhift" }',
        "",
        "[[packages]]",
        'id = "rhift"',
        'name = "rhift"',
        'version = "0.1.0"',
        f'root = "{toml_escape(str(rhift_root))}"',
        'source_root = "src"',
        'entry = "src/lib.cx"',
        'dependencies = { rhift_d3d12 = "rhift_d3d12", rhift_vulkan = "rhift_vulkan" }',
        "",
        "[[packages]]",
        'id = "rhift_vulkan"',
        'name = "rhift_vulkan"',
        'version = "0.1.0"',
        f'root = "{toml_escape(str(vk_root))}"',
        'source_root = "src"',
        'entry = "src/lib.cx"',
        "",
        "[[packages]]",
        'id = "rhift_d3d12"',
        'name = "rhift_d3d12"',
        'version = "0.1.0"',
        f'root = "{toml_escape(str(d3d_root))}"',
        'source_root = "src"',
        'entry = "src/lib.cx"',
        "",
    ])


def main() -> int:
    ap = argparse.ArgumentParser(description="Run Rhift compile-fail reject tests")
    ap.add_argument("--cruxc", required=True, help="Path to cruxc executable")
    args = ap.parse_args()

    repo_root = Path(__file__).resolve().parent.parent
    reject_dir = repo_root / "tests" / "reject"
    fixtures = sorted(reject_dir.glob("*.cx"))
    if not fixtures:
        print(f"[reject] no fixtures found in {reject_dir}", file=sys.stderr)
        return 2

    passed = 0
    for fx in fixtures:
        lines = fx.read_text(encoding="utf-8").splitlines()
        if not lines:
            print(f"[reject] {fx.name}: empty fixture file", file=sys.stderr)
            return 2
        m = EXPECT_RE.match(lines[0].strip())
        if not m:
            print(f"[reject] {fx.name}: missing '// expect-error: E####' on line 1", file=sys.stderr)
            return 2
        expected = m.group(1)

        with tempfile.TemporaryDirectory(prefix="rhift-reject-") as td:
            td_path = Path(td)
            src_copy = td_path / "main.cx"
            src_copy.write_bytes(fx.read_bytes())
            plan_path = td_path / "source-plan.toml"
            plan_path.write_text(build_plan(repo_root, td_path, "main.cx"), encoding="utf-8")

            proc = subprocess.run(
                [args.cruxc, "check", "--source-plan", str(plan_path), str(src_copy)],
                capture_output=True,
                text=True,
            )
            combined = (proc.stdout or "") + "\n" + (proc.stderr or "")
            if proc.returncode == 0:
                print(f"[reject] FAIL {fx.name}: unexpectedly compiled (expected {expected})", file=sys.stderr)
                return 1
            emitted = set(DIAG_ERR_RE.findall(combined))
            unexpected = emitted - {expected}
            if expected not in emitted or unexpected:
                print(
                    f"[reject] FAIL {fx.name}: expected only {{{expected}}}, got {sorted(emitted)}:\n{combined}",
                    file=sys.stderr,
                )
                return 1
            print(f"[reject] PASS {fx.name} -> {expected}")
            passed += 1

    print(f"[reject] ALL PASS ({passed}/{len(fixtures)} compile-fail fixtures verified)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

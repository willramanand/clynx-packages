#!/usr/bin/env python3
"""Verify Release benchmarks & binary sizes stay within P4.3 baseline budgets."""

from __future__ import annotations

import json
import pathlib
import subprocess
import sys
import tempfile

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
BASELINE_PATH = REPO_ROOT / "docs" / "perf-baselines-p4.json"
CRUXC = "C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/cruxc.exe"


def evaluate_perf_gate(measured: dict, bin_sizes: dict, baseline: dict) -> list[str]:
    """Returns a list of failure reasons; empty means all perf & size gates passed."""
    failures: list[str] = []
    bm = baseline["ptah_crux_measured"]
    bb = baseline["binaries_release_bytes"]

    startup_limit = max(int(bm["startup_compile_mount_frame_us"]) * 4, 3000)
    if measured["startup_compile_mount_frame_us"] > startup_limit:
        failures.append(f"startup_compile_mount_frame_us {measured['startup_compile_mount_frame_us']} > {startup_limit}")

    tick_limit = max(int(bm["frame_cpu_workbench_us"]) * 6, 250)
    if measured["frame_cpu_workbench_us"] > tick_limit:
        failures.append(f"frame_cpu_workbench_us {measured['frame_cpu_workbench_us']} > {tick_limit}")

    full_limit = max(int(bm["layout_10k_full_us"]) * 4, 2500)
    if measured["layout_10k_full_us"] > full_limit:
        failures.append(f"layout_10k_full_us {measured['layout_10k_full_us']} > {full_limit}")

    inc_limit = max(int(bm["layout_10k_incremental_us"]) * 8, 250)
    if measured["layout_10k_incremental_us"] > inc_limit:
        failures.append(f"layout_10k_incremental_us {measured['layout_10k_incremental_us']} > {inc_limit}")

    if measured.get("idle_events", -1) != 0:
        failures.append(f"idle_events {measured.get('idle_events')} != 0")

    ws_limit = int(bm["peak_working_set_bytes"] * 1.5)
    if measured["peak_working_set_bytes"] > ws_limit:
        failures.append(f"peak_working_set_bytes {measured['peak_working_set_bytes']} > {ws_limit}")

    priv_limit = int(bm["private_bytes"] * 1.5)
    if measured["private_bytes"] > priv_limit:
        failures.append(f"private_bytes {measured['private_bytes']} > {priv_limit}")

    for key in ("ptah_bench_exe", "ptah_cli_exe"):
        sz_limit = int(bb[key] * 1.5)
        if bin_sizes[key] > sz_limit:
            failures.append(f"{key} size {bin_sizes[key]} > {sz_limit}")

    return failures


def _build_release(src: pathlib.Path, out_exe: pathlib.Path, cache_dir: pathlib.Path) -> None:
    res = subprocess.run(
        [
            CRUXC,
            "build",
            str(src),
            "--module-root",
            str(REPO_ROOT / "src"),
            "--cache-root",
            str(cache_dir),
            "--release",
            "-o",
            str(out_exe),
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if res.returncode != 0:
        raise RuntimeError(f"cruxc build --release {src} failed:\n{res.stdout}\n{res.stderr}")


def main() -> int:
    baseline = json.loads(BASELINE_PATH.read_text(encoding="utf-8"))
    with tempfile.TemporaryDirectory() as td:
        tmp = pathlib.Path(td)
        cache_dir = tmp / ".cache"
        bench_exe = tmp / "ptah-bench.exe"
        cli_exe = tmp / "ptah-cli.exe"
        _build_release(REPO_ROOT / "tools" / "ptah-bench" / "main.cx", bench_exe, cache_dir)
        _build_release(REPO_ROOT / "tools" / "ptah-cli" / "main.cx", cli_exe, cache_dir)

        run = subprocess.run([str(bench_exe)], capture_output=True, text=True, timeout=30, check=False)
        if run.returncode != 0:
            print(run.stderr, file=sys.stderr)
            return 2
        measured = json.loads(run.stdout.strip().splitlines()[-1])
        bin_sizes = {
            "ptah_bench_exe": bench_exe.stat().st_size,
            "ptah_cli_exe": cli_exe.stat().st_size,
        }

    failures = evaluate_perf_gate(measured, bin_sizes, baseline)
    print(json.dumps({"measured": measured, "binaries": bin_sizes, "failures": failures}, indent=2))
    if failures:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

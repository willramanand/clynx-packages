#!/usr/bin/env python3
"""Runs Crux R6a-5 `--deny-panic-from` reachability verification over ALL `export C`
functions across `rhift_capi`.

TEMP WORKAROUND (F-043): `crux build` / `crux check` native `[lib] deny-panic-from`
currently hits `P0008` in dev builds and `E0005`/unmatched `module::fn` allowlist entries
in multi-CGU `[lib]` builds, so this helper builds a schema-2 `--source-plan` and
invokes `cruxc check --unsafe-checks=off` against the unified `capi/panic-allowlist.txt`.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

EXPORT_RE = re.compile(r"^export\s+C\s+(?:unsafe\s+)?fn\s+([a-zA-Z0-9_]+)\b", re.MULTILINE)


def toml_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"')


def build_source_plan(repo_root: Path) -> str:
    capi_root = (repo_root / "capi").resolve()
    rhift_root = repo_root.resolve()
    vk_root = (repo_root / "bindings" / "vulkan").resolve()
    d3d_root = (repo_root / "bindings" / "d3d12").resolve()

    return "\n".join([
        "schema_version = 2",
        'entry_package = "rhift_capi"',
        'profiles = ["dev"]',
        "",
        "[[packages]]",
        'id = "rhift_capi"',
        'name = "rhift_capi"',
        'version = "0.1.0"',
        f'root = "{toml_escape(str(capi_root))}"',
        'source_root = "src"',
        'entry = "src/lib.cx"',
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


def discover_exports(repo_root: Path) -> list[str]:
    symbols: list[str] = []
    seen: set[str] = set()
    scan_roots = [
        repo_root / "capi" / "src",
        repo_root / "src",
    ]
    for root in scan_roots:
        for path in sorted(root.rglob("*.cx")):
            for sym in EXPORT_RE.findall(path.read_text(encoding="utf-8")):
                if sym not in seen:
                    seen.add(sym)
                    symbols.append(sym)
    return symbols


def main() -> int:
    ap = argparse.ArgumentParser(description="Verify --deny-panic-from on all Rhift C ABI exports")
    ap.add_argument("--cruxc", required=True, help="Path to cruxc executable")
    ap.add_argument("--allowlist", default="", help="Optional explicit path to panic allowlist file")
    ap.add_argument("--unsafe-checks-off", action="store_true", help="Disable debug-only P0008 pointer checks (matches --release)")
    ap.add_argument("--no-allowlist", action="store_true", help="Ignore default capi/panic-allowlist.txt")
    args = ap.parse_args()

    repo_root = Path(__file__).resolve().parent.parent
    capi_lib = repo_root / "capi" / "src" / "lib.cx"
    if not capi_lib.is_file():
        print(f"[panic-gate] missing {capi_lib}", file=sys.stderr)
        return 2

    symbols = discover_exports(repo_root)
    if not symbols:
        print("[panic-gate] no export C fn symbols found", file=sys.stderr)
        return 2

    if args.allowlist:
        allowlist_path = Path(args.allowlist)
        if not allowlist_path.is_file():
            print(f"[panic-gate] explicit allowlist not found: {allowlist_path}", file=sys.stderr)
            return 2
        use_allowlist = not args.no_allowlist
    else:
        allowlist_path = repo_root / "capi" / "panic-allowlist.txt"
        use_allowlist = (not args.no_allowlist) and allowlist_path.is_file()

    # Guard invariant: no `export C fn` symbol (unqualified OR module-qualified) may ever be allowlisted.
    if use_allowlist:
        sym_set = set(symbols)
        for lineno, raw in enumerate(allowlist_path.read_text(encoding="utf-8").splitlines(), 1):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("@"):
                close = line.find(")")
                if close != -1:
                    line = line[close + 1 :].lstrip()
            name = line.split(": ", 1)[0].strip().rstrip("?")
            tail = name.rsplit("::", 1)[-1]
            if name in sym_set or tail in sym_set:
                print(
                    f"[panic-gate] {allowlist_path}:{lineno}: exported C entry '{name}' must never be allowlisted",
                    file=sys.stderr,
                )
                return 2

    cache_root = repo_root / "capi" / ".crux" / "compiler"
    cache_root.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="rhift_panic_gate_") as tmp:
        plan_path = Path(tmp) / "source_plan.toml"
        plan_path.write_text(build_source_plan(repo_root), encoding="utf-8")

        cmd = [
            args.cruxc,
            "check",
            str(capi_lib),
            "--source-plan",
            str(plan_path),
            "--cache-root",
            str(cache_root),
            f"--deny-panic-from={','.join(symbols)}",
        ]
        if args.unsafe_checks_off:
            cmd.append("--unsafe-checks=off")
        if use_allowlist:
            cmd.append(f"--panic-allowlist={allowlist_path}")

        proc = subprocess.run(cmd, capture_output=True, text=True)
        if proc.returncode != 0:
            if proc.stdout:
                sys.stdout.write(proc.stdout)
            if proc.stderr:
                sys.stderr.write(proc.stderr)
            return proc.returncode

    al_note = f" (allowlist: {allowlist_path.name})" if use_allowlist else " (no allowlist)"
    print(f"[panic-gate] PASS: all {len(symbols)} export C fn entries verified panic-free{al_note}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

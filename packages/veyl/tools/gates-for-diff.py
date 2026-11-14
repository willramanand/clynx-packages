#!/usr/bin/env python3
"""Pick the gates a change needs (docs/builder-checklist.md) from the paths it touches, and optionally run them.

    python -I tools/gates-for-diff.py                    # commands for the diff vs master (merge base .. working tree)
    python -I tools/gates-for-diff.py --base origin/x   # other base ref
    python -I tools/gates-for-diff.py --paths a b c     # explicit paths, no git
    python -I tools/gates-for-diff.py --run             # run them: one summary line per gate, failure tail, exit 1 on any red

Default output = the commands, one per line, in run order (cheap first). Heavy gates are printed already wrapped in
tools/with-gate-lock.ps1, as AGENTS.md requires. `--run` sets PTAH_GATE_CHILD=1 so the quiet-by-default check scripts
(tools/lib/quiet-gate.ps1) run raw and this tool prints the single summary line per gate; each gate's full output goes to
build/gate-logs/gfd-<gate>.log. Stdlib only.

Mapping (first match per path; a path may feed several gates; `git diff --check` always):
  framework/**, tests/framework/**           -> check-framework-bundle -Fast, check-framework -Fast, gen-fw-vocab --check, check-layers
  src/**, native/**, other tests/**,
    third_party/**, dependencies.json        -> tools/check.ps1                                   (heavy)
  config/**, tools/**, tests/tools/**        -> python -m unittest discover -s tests/tools (heavy) + check-layers
  *.slang, tests/tools/shaders/**,
    tools/build-shaders.py, fetch-shader-tools.py, check-shaders.ps1 -> tools/check-shaders.ps1  (heavy)
  docs/**, *.md                              -> roadmap-progress --check
"""
from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import time
from dataclasses import dataclass
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
LOCK = 'tools/with-gate-lock.ps1'


@dataclass(frozen=True)
class Gate:
    key: str
    argv: tuple[str, ...]   # argv[0] is 'python' or 'pwsh' or 'git' (resolved at run time)
    heavy: bool = False


# Canonical run order: cheap first, so a cheap red stops the expensive work being waited on.
GATES = {g.key: g for g in (
    Gate('diff-check', ('git', 'diff', '--check')),
    Gate('roadmap-progress', ('python', '-I', 'tools/roadmap-progress.py', '--check')),
    Gate('check-layers', ('python', '-I', 'tools/check-layers.py')),
    Gate('gen-fw-vocab', ('python', '-I', 'tools/gen-fw-vocab.py', '--check')),
    Gate('check-framework-bundle', ('pwsh', '-NoProfile', '-File', 'tools/check-framework-bundle.ps1', '-Fast')),
    Gate('check-framework', ('pwsh', '-NoProfile', '-File', 'tools/check-framework.ps1', '-Fast')),
    Gate('unittest', ('python', '-m', 'unittest', 'discover', '-s', 'tests/tools'), heavy=True),
    Gate('check-shaders', ('pwsh', '-NoProfile', '-File', 'tools/check-shaders.ps1'), heavy=True),
    Gate('check', ('pwsh', '-NoProfile', '-File', 'tools/check.ps1'), heavy=True),
)}
ORDER = list(GATES)

FRAMEWORK = ('check-framework-bundle', 'check-framework', 'gen-fw-vocab', 'check-layers')
SHADER_TOOLS = ('tools/build-shaders.py', 'tools/fetch-shader-tools.py', 'tools/check-shaders.ps1')


def normalize(path: str) -> str:
    path = path.strip().replace('\\', '/')
    while path.startswith('./'):
        path = path[2:]
    return str(PurePosixPath(path))


def gate_keys_for_path(path: str) -> set[str]:
    """Gate keys one changed path needs (empty set = no mapping)."""
    p = normalize(path)
    keys: set[str] = set()
    if p.startswith('framework/') or p.startswith('tests/framework/'):
        keys.update(FRAMEWORK)
    elif p.startswith('tests/tools/'):
        keys.add('unittest')
    elif p.startswith(('src/', 'native/', 'tests/', 'third_party/')) or p == 'dependencies.json':
        keys.add('check')
    if p.startswith(('config/', 'tools/')):
        keys.update(('unittest', 'check-layers'))
    if p.endswith('.slang') or p.startswith('tests/tools/shaders/') or p in SHADER_TOOLS:
        keys.add('check-shaders')
    if p.startswith('docs/') or p.endswith('.md'):
        keys.add('roadmap-progress')
    return keys


def gates_for_paths(paths) -> list[Gate]:
    """Ordered, deduped gate list for the changed paths. `git diff --check` is always first."""
    keys = {'diff-check'}
    for path in paths:
        keys |= gate_keys_for_path(path)
    return [GATES[key] for key in ORDER if key in keys]


def unmapped_paths(paths) -> list[str]:
    return sorted({normalize(p) for p in paths if not gate_keys_for_path(p)})


def quote(argument: str) -> str:
    if argument and all(c.isalnum() or c in '-_./:=\\' for c in argument):
        return argument
    return "'" + argument.replace("'", "''") + "'"


def command_line(gate: Gate, resolved: bool = False) -> str:
    """Printable command; heavy gates wrapped in the heavy-gate lock. resolved=True uses real executable paths."""
    inner = list(gate.argv)
    if resolved:
        inner[0] = resolve_exe(inner[0])
    text = ' '.join(quote(a) for a in inner)
    if not gate.heavy:
        return text
    run = ('& ' if resolved else '') + text
    return f"pwsh -NoProfile -File {LOCK} -Run {quote(run)}"


def resolve_exe(name: str) -> str:
    if name == 'python':
        return sys.executable
    return shutil.which(name) or name


def process_argv(gate: Gate) -> list[str]:
    if not gate.heavy:
        return [resolve_exe(gate.argv[0]), *gate.argv[1:]]
    inner = '& ' + ' '.join(quote(a) for a in [resolve_exe(gate.argv[0]), *gate.argv[1:]])
    return [resolve_exe('pwsh'), '-NoProfile', '-File', LOCK, '-Run', inner]


def git_lines(root: Path, *args: str) -> list[str]:
    result = subprocess.run(['git', *args], cwd=root, capture_output=True, text=True)
    if result.returncode:
        raise SystemExit(f"git {' '.join(args)} failed: {result.stderr.strip()}")
    return [line for line in result.stdout.splitlines() if line.strip()]


def changed_paths(root: Path, base: str) -> list[str]:
    """Paths changed from the merge base with `base` to the working tree, plus untracked files."""
    merge_base = git_lines(root, 'merge-base', base, 'HEAD')[0]
    paths = git_lines(root, '-c', 'core.quotepath=off', 'diff', '--name-only', '--no-renames', merge_base)
    paths += git_lines(root, '-c', 'core.quotepath=off', 'ls-files', '--others', '--exclude-standard')
    return sorted(set(paths))


def ascii_text(text: str) -> str:
    """Summary/tail lines are echoed to whatever console codepage is active; keep them ASCII."""
    return text.encode('ascii', 'replace').decode('ascii')


def run_gates(gates: list[Gate], root: Path) -> int:
    env = dict(os.environ, PTAH_GATE_CHILD='1')
    logs = root / 'build/gate-logs'
    logs.mkdir(parents=True, exist_ok=True)
    failed = 0
    started = time.monotonic()
    for gate in gates:
        began = time.monotonic()
        result = subprocess.run(process_argv(gate), cwd=root, env=env, capture_output=True, text=True,
                                encoding='utf-8', errors='replace')
        seconds = time.monotonic() - began
        output = (result.stdout + result.stderr).splitlines()
        log = logs / f'gfd-{gate.key}.log'
        log.write_text('\n'.join(output) + '\n', encoding='utf-8')
        non_empty = [line for line in output if line.strip()]
        if result.returncode == 0:
            last = ascii_text(non_empty[-1].strip()) if non_empty else ''
            last = last if len(last) <= 100 else last[:97] + '...'
            print(f"PASS {gate.key} ({seconds:.1f} s, {len(output)} output lines; log build/gate-logs/gfd-{gate.key}.log)"
                  + (f": {last}" if last else ''), flush=True)
        else:
            failed += 1
            print(f"FAIL {gate.key} (exit {result.returncode}, {seconds:.1f} s; log build/gate-logs/gfd-{gate.key}.log)", flush=True)
            for line in output[-40:]:
                print(f"  | {ascii_text(line)}")
            print(flush=True)
    verdict = 'FAIL' if failed else 'PASS'
    print(f"{verdict} gates-for-diff: {len(gates) - failed}/{len(gates)} gates green in {time.monotonic() - started:.1f} s")
    return 1 if failed else 0


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--base', default='master', help='base ref for the diff (default master)')
    parser.add_argument('--paths', nargs='+', metavar='PATH', help='changed paths; skips git')
    parser.add_argument('--run', action='store_true', help='run the gates instead of printing them')
    parser.add_argument('--root', type=Path, default=ROOT, help='repo root (default: this checkout)')
    args = parser.parse_args(argv)
    root = args.root.resolve()
    paths = args.paths if args.paths is not None else changed_paths(root, args.base)
    gates = gates_for_paths(paths)
    skipped = unmapped_paths(paths)
    if args.run:
        if skipped:
            print(f"note: no gate maps {len(skipped)} path(s): {', '.join(skipped[:8])}{' ...' if len(skipped) > 8 else ''}")
        return run_gates(gates, root)
    for gate in gates:
        print(command_line(gate))
    if skipped:
        print(f"# no gate maps {len(skipped)} path(s): {', '.join(skipped[:8])}{' ...' if len(skipped) > 8 else ''}", file=sys.stderr)
    return 0


if __name__ == '__main__':
    sys.exit(main())

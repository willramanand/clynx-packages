"""Layout compile against a snapshot of exactly the pinned Vulkan SDK headers (H.3h, OC11).

The layout checks (tests/c/layout_vulkan.c) compile against `<SDK>/Include`. Hashing those headers after the compile
(H.2c include closure) leaves a window: a header swapped in for the compile and back before the hash passes. Here the
compile never sees the SDK dir: every `vulkan_sdk.headers` pin under `Include/` is read once (capped), hashed, compared
with its pin, and those same bytes are written with exclusive create into a fresh private temp dir (privdir.make:
mkdtemp, pinned against rename / replace, owner-only access read back), then re-hashed from the copy. The compiler runs with every
`@SDK@` in its argv replaced by the snapshot root; the include closure (include_closure.py) then runs over the
snapshot, always (Linux too: the distro vulkan.h branch is gone). The snapshot is removed on exit, also on error.

Usage: python -I sdk_snapshot.py --src <SDK root> --format msvc|make [--depfile <file>] -- <compiler argv with @SDK@>
  msvc: the compiler's stdout + stderr are the cl /showIncludes text; make: --depfile names the gcc -MF file.
Exit 0 + "sdk_snapshot: N pinned headers ..." and the include_closure line, or a SystemExit naming the problem.
"""
from __future__ import annotations

import argparse
import hashlib
import os
import re
import subprocess
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import include_closure as ic  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'shaders'))
from rhift_shaders import ToolchainError, privdir  # noqa: E402  (private dir + bounded run, shared with DK1)
from rhift_shaders import toolchain as tc  # noqa: E402  (pinned-path name rules)

TOKEN = '@SDK@'
CORE = 'Include/vulkan/vulkan_core.h'
MAX_HEADERS = 256
MAX_HEADER_BYTES = 16 << 20  # vulkan_core.h ~1.2 MiB
MAX_OUTPUT_BYTES = 16 << 20
COMPILE_TIMEOUT = 150  # under the 180 s gate step: the timeout, not the gate kill, ends a hung compile (cleanup runs)
_HEX64 = re.compile(r'[0-9a-f]{64}')


class SnapshotError(Exception):
    """Red: a header differs from its pin, the compile failed, or the closure found an unpinned / changed header."""


def pinned_headers(deps: dict) -> dict:
    """dependencies.json `vulkan_sdk.headers` entries under Include/ -> {rel posix path: sha256}, names checked."""
    pins = {}
    for rel, digest in deps['vulkan_sdk']['headers'].items():
        if not rel.startswith('Include/'):
            continue
        try:  # the shader tool's archive-entry rules: no .. / empty / ctrl / ':' / device names / trailing . or space
            plain = len(rel) <= 512 and tc.normalize_entry(rel) == rel and not rel.endswith('/')
        except ToolchainError:
            plain = False
        if not plain:
            raise SnapshotError(f'dependencies.json vulkan_sdk header {rel!r}: not a plain relative path')
        if not isinstance(digest, str) or not _HEX64.fullmatch(digest):
            raise SnapshotError(f'dependencies.json vulkan_sdk header {rel}: sha256 malformed')
        pins[rel] = digest
    if not pins or len(pins) > MAX_HEADERS:
        raise SnapshotError(f'dependencies.json: {len(pins)} Include/ header pins (want 1..{MAX_HEADERS})')
    return pins


def snapshot(src: Path, pins: dict, parent: Path | None = None) -> Path:
    """Fresh private dir holding exactly the pinned headers, bytes verified as read and as written. The caller
    removes it (checked_compile does, also on error); on any failure here it is already gone."""
    try:
        snap = privdir.make('rhift-sdk-', parent)  # pinned (no rename / replace) + access read back
    except ToolchainError as error:
        raise SnapshotError(str(error)) from None
    try:
        for rel, digest in sorted(pins.items()):
            try:
                data = _read_capped(Path(src) / rel, MAX_HEADER_BYTES)
            except OSError as error:
                raise SnapshotError(f'{rel}: {error}') from error
            actual = hashlib.sha256(data).hexdigest()
            if actual != digest:
                raise SnapshotError(f'{rel} sha256 {actual} != pinned {digest}')
            target = snap / rel
            target.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, 'O_BINARY', 0) | getattr(os, 'O_NOFOLLOW', 0)
            with os.fdopen(os.open(target, flags, 0o600), 'wb') as handle:
                handle.write(data)
            if hashlib.sha256(_read_capped(target, MAX_HEADER_BYTES)).hexdigest() != digest:
                raise SnapshotError(f'snapshot of {rel}: sha256 != pinned {digest}')
    except BaseException:
        privdir.remove(snap, ignore_errors=True)
        raise
    return snap


def checked_compile(src: Path, pins: dict, compile, fmt: str, parent: Path | None = None) -> tuple[list, list]:
    """Snapshot -> compile(snapshot root) -> closure over the snapshot. `compile` returns the cl /showIncludes text
    (fmt msvc) or the depfile text (fmt make). Returns (pinned rels opened, all parsed include paths)."""
    snap = snapshot(src, pins, parent)
    try:
        text = compile(snap)
        try:
            privdir.verify(snap)  # the closure below reads the dir the compile read (pinned; POSIX: identity)
        except ToolchainError as error:
            raise SnapshotError(str(error)) from None
        paths = ic.parse_msvc(text) if fmt == 'msvc' else ic.parse_make(text)
        opened, problems = ic.closure(paths, snap, pins)
        if problems:
            raise SnapshotError('include_closure: ' + '; '.join(problems))
        if CORE not in opened:  # the compile must have gone through the snapshot at all
            raise SnapshotError(f'include_closure: vulkan_core.h not among {len(paths)} parsed includes '
                                f'(output not understood)')
    except BaseException:
        privdir.remove(snap, ignore_errors=True)
        raise
    try:
        privdir.remove(snap)
    except OSError as error:
        raise SnapshotError(f'snapshot {snap}: cleanup failed: {error}') from error
    return opened, paths


def _read_capped(path: Path, limit: int) -> bytes:
    with path.open('rb') as handle:
        data = handle.read(limit + 1)
    if len(data) > limit:
        raise SnapshotError(f'{path.name}: larger than {limit} bytes')
    return data


def _run_compiler(argv: list, snap: Path, fmt: str, depfile: Path | None) -> str:
    args = [arg.replace(TOKEN, str(snap)) for arg in argv]
    if depfile is not None and os.path.lexists(depfile):
        depfile.unlink()  # a stale depfile must never stand in for this compile's
    try:  # output to a file, not pipes: a grandchild holding stdout cannot hold the timeout open (privdir.run)
        rc, data = privdir.run(args, COMPILE_TIMEOUT, MAX_OUTPUT_BYTES + 1, snap.parent, cwd=os.getcwd())
    except (OSError, subprocess.TimeoutExpired, ToolchainError) as error:
        raise SnapshotError(f'compiler {Path(argv[0]).name}: {error}') from error
    if len(data) > MAX_OUTPUT_BYTES:  # truncated /showIncludes text could hide an include
        raise SnapshotError(f'compiler {Path(argv[0]).name}: output larger than {MAX_OUTPUT_BYTES} bytes')
    output = data.decode('utf-8', 'replace')
    if rc != 0:
        tail = '\n'.join(line for line in output.splitlines() if not ic.MSVC_NOTE.match(line))[-4000:]
        raise SnapshotError(f'compiler {Path(argv[0]).name} exit {rc}:\n{tail}')
    if fmt == 'msvc':
        return output
    try:
        return _read_capped(depfile, MAX_OUTPUT_BYTES).decode('utf-8', 'replace')
    except OSError as error:
        raise SnapshotError(f'depfile {depfile}: {error}') from error


def main(argv=None):
    argv = sys.argv[1:] if argv is None else list(argv)
    if '--' not in argv:
        raise SystemExit('sdk_snapshot: usage: ... -- <compiler argv>')
    split = argv.index('--')
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', required=True, help='SDK root to snapshot (VULKAN_SDK or the pinned root)')
    ap.add_argument('--format', choices=('msvc', 'make'), required=True)
    ap.add_argument('--depfile', help='gcc -MF file (format make)')
    ap.add_argument('--parent', help='temp root for the snapshot dir (default: the system temp dir)')
    args = ap.parse_args(argv[:split])
    compiler = argv[split + 1:]
    if not compiler or not any(TOKEN in arg for arg in compiler):
        raise SystemExit(f'sdk_snapshot: compiler argv must name the snapshot as {TOKEN}')
    if (args.format == 'make') != (args.depfile is not None):
        raise SystemExit('sdk_snapshot: --depfile is required with --format make and only there')
    from gen_common import DEPS
    depfile = Path(args.depfile).resolve() if args.depfile else None
    try:
        pins = pinned_headers(DEPS)
        opened, paths = checked_compile(Path(args.src), pins,
                                        lambda snap: _run_compiler(compiler, snap, args.format, depfile),
                                        args.format, Path(args.parent) if args.parent else None)
    except SnapshotError as error:
        raise SystemExit(f'sdk_snapshot: {error}') from None
    print(f'sdk_snapshot: {len(pins)} pinned headers snapshotted, compile read only the snapshot')
    print(f'include_closure: {len(opened)} SDK headers opened, all pinned ({len(paths)} includes in all)')


if __name__ == '__main__':
    main()

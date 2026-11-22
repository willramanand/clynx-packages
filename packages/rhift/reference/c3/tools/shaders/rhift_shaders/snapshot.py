"""Per-build exec snapshot of the verified shader tools (H.3h, DK1 / OC10).

`toolchain.verify_tools` checks the install dir; executing from that dir afterwards leaves a window in which a
local writer swaps a binary between verify and exec. `tools(chain)` closes it: every pinned binary of every tool
(the stamp's non-notice files, which verify_tool_dir proved equal to the dependencies.json pins) is read once
(capped), hashed, compared with its pin, and those same bytes are written into a fresh private temp dir
(privdir.make: mkdtemp, pinned against rename / replace, owner-only access read back) with exclusive create, then re-hashed from the
copy. Each tool gets its own subdir so its DLLs sit beside its exe (slangc loads its DLLs and dxcompiler.dll from
the dirs it is given). Notices + install stamp stay behind. The dir is removed on exit, also on error.
"""
from __future__ import annotations

import contextlib
import dataclasses
import hashlib
import os
from collections.abc import Iterator
from pathlib import Path

from . import ToolchainError
from . import privdir
from . import toolchain as tc

MAX_TOOL_FILE_BYTES = 256 << 20  # largest pinned binary today: slang-compiler.dll, ~26 MiB
MAX_TOOL_FILES = 64


def _require_flat(name: str, what: str) -> None:
    """One safe path component (no separators, dots, device names, control chars): joins stay inside the snapshot."""
    try:
        safe = tc.normalize_entry(name) == name and '/' not in name
    except ToolchainError:
        safe = False
    if not safe:
        raise ToolchainError(f'{what} {name!r} is not a flat file name')


def _copy_pinned(tool: tc.Tool, dest: Path) -> None:
    names = sorted(rel for rel in tool.files if not rel.startswith(tc.LICENSES + '/'))
    if not names or len(names) > MAX_TOOL_FILES:
        raise ToolchainError(f'{tool.name}: {len(names)} pinned binaries (want 1..{MAX_TOOL_FILES})')
    os.mkdir(dest, 0o700)
    for name in names:
        _require_flat(name, f'{tool.name}: pinned binary')
        digest = tool.files[name]
        data = tc.read_capped(tool.dir / name, MAX_TOOL_FILE_BYTES)
        actual = hashlib.sha256(data).hexdigest()
        if actual != digest:
            raise ToolchainError(f'{tool.name}: {name} sha256 {actual} != pinned {digest} (changed after verify)')
        target = dest / name
        flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, 'O_BINARY', 0) | getattr(os, 'O_NOFOLLOW', 0)
        with os.fdopen(os.open(target, flags, 0o700), 'wb') as handle:
            handle.write(data)
        copied = tc.sha256_file(target)
        if copied != digest:
            raise ToolchainError(f'{tool.name}: snapshot of {name} sha256 {copied} != pinned {digest}')


@contextlib.contextmanager
def tools(chain: tc.Toolchain, parent: Path | None = None) -> Iterator[tc.Toolchain]:
    """Yield a Toolchain whose tool dirs are a fresh private snapshot of `chain`'s verified bytes. `parent` is
    the temp root (tests); default the system temp dir. Removed on exit; a cleanup failure after success is red."""
    snap = privdir.make('rhift-shaders-exec-', parent)  # pinned (no rename / replace) + access read back
    try:
        copied = {}
        for name, tool in sorted(chain.tools.items()):
            _require_flat(name, 'tool name')
            _copy_pinned(tool, snap / name)
            copied[name] = dataclasses.replace(tool, dir=snap / name)
        yield tc.Toolchain(copied)
    except BaseException:
        privdir.remove(snap, ignore_errors=True)
        raise
    try:
        privdir.remove(snap)
    except OSError as error:
        raise ToolchainError(f'tool snapshot {snap}: cleanup failed: {error}') from error

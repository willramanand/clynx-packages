#!/usr/bin/env python3
"""Fetch the pinned shader build tools (slangc + dxcompiler) into .local/toolchain (E-RHI R1.1).

Stdlib only; run as `python -I tools/fetch-shader-tools.py [--archive name=PATH]`.
Build-time tools only: nothing here is shipped. Pins live in dependencies.json (`slang`, `dxc`).

Untrusted-archive rules (docs/architecture/gpu-rhi-r1.1-pins.md, gpu-rhi.md §Security review R1.1):
- download into its own new, empty directory; size checked against the pin while streaming, sha256 before any
  extraction; the archive is only ever read as data, nothing in the download dir is executed;
- every entry name is validated (no absolute/drive/`..`/NUL/symlink entries) even if not extracted;
- allowlist-only extraction: pinned binaries (each re-hashed against its own sha256) + license notices;
  a duplicate allowlisted entry, a missing pinned binary or an oversized entry rejects the whole archive;
- extraction goes to a fresh staging dir, renamed into place only after every check passed.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import stat
import sys
import urllib.request
import zipfile
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NAMES = ('slang', 'dxc')
MAX_ARCHIVE_BYTES = 256 << 20
MAX_ENTRIES = 100_000
MAX_BIN_BYTES = 128 << 20
MAX_NOTICE_BYTES = 4 << 20
MAX_NOTICE_TOTAL = 32 << 20
CHUNK = 1 << 20
_DIGITS = [*'0123456789', '¹', '²', '³']  # Windows also maps COM¹/LPT² etc. to devices
WINDOWS_DEVICES = {'CON', 'PRN', 'AUX', 'NUL', 'CONIN$', 'CONOUT$',
                   *(f'COM{d}' for d in _DIGITS), *(f'LPT{d}' for d in _DIGITS)}


class FetchError(Exception):
    pass


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open('rb') as handle:
        for block in iter(lambda: handle.read(CHUNK), b''):
            digest.update(block)
    return digest.hexdigest()


def load_pins(root: Path) -> dict:
    data = json.loads((root / 'dependencies.json').read_text(encoding='utf-8'))
    pins = {}
    for name in NAMES:
        dep = data.get(name)
        if not isinstance(dep, dict):
            raise FetchError(f'dependencies.json lacks {name}')
        for key in ('version', 'url', 'sha256', 'size', 'files', 'notices'):
            if key not in dep:
                raise FetchError(f'dependencies.json {name} lacks {key}')
        if not (isinstance(dep['size'], int) and 0 < dep['size'] <= MAX_ARCHIVE_BYTES):
            raise FetchError(f'{name} pinned size out of bounds')
        pins[name] = dep
    return pins


def install_dir(root: Path, name: str, dep: dict) -> Path:
    return root / '.local' / 'toolchain' / f'{name}-{dep["version"]}'


def stamp_text(name: str, dep: dict) -> str:
    return f'{name} {dep["version"]} {dep["sha256"]}\n'


def normalize_entry(raw: str) -> str:
    """Validate one archive entry name; return it with forward slashes. Raises on unsafe names."""
    path = raw.replace('\\', '/')
    if not path or '\0' in path or path.startswith('/') or ':' in path:
        raise FetchError(f'unsafe archive entry {raw!r}')
    parts = path.rstrip('/').split('/')
    if any(part in ('', '.', '..') for part in parts):
        raise FetchError(f'unsafe archive entry {raw!r}')
    # Windows strips trailing dots/spaces and maps device names (CON, NUL, COM1...) to devices.
    if any(part[-1] in '. ' or part.split('.')[0].rstrip(' ').upper() in WINDOWS_DEVICES for part in parts):
        raise FetchError(f'unsafe archive entry {raw!r}')
    isreserved = getattr(os.path, 'isreserved', None)  # Python 3.13+ on Windows
    if isreserved is not None and any(isreserved(part) for part in parts):
        raise FetchError(f'unsafe archive entry {raw!r}')
    return path


def is_symlink(info: zipfile.ZipInfo) -> bool:
    return info.create_system == 3 and stat.S_ISLNK(info.external_attr >> 16)


def notice_target(path: str, notices: list[str]) -> bool:
    return any(path == item or (item.endswith('/') and path.startswith(item)) for item in notices)


def copy_bounded(source, target: Path, limit: int) -> str:
    digest = hashlib.sha256()
    written = 0
    with target.open('xb') as out:
        while True:
            block = source.read(CHUNK)
            if not block:
                break
            written += len(block)
            if written > limit:
                raise FetchError(f'{target.name}: entry exceeds {limit} bytes')
            digest.update(block)
            out.write(block)
    return digest.hexdigest()


def extract(name: str, dep: dict, archive: Path, staging: Path) -> None:
    """Allowlist-extract `archive` into empty `staging`: bins flat, notices under licenses/<name>/."""
    bins = {path: sha.lower() for path, sha in dep['files'].items()}
    flat = [Path(p).name.lower() for p in bins]
    if len(set(flat)) != len(flat):
        raise FetchError(f'{name}: pinned binaries collide by file name')
    try:
        _extract(name, dep, archive, staging, bins)
    except (zipfile.BadZipFile, zlib.error, EOFError, NotImplementedError, RuntimeError) as error:
        raise FetchError(f'{name}: corrupt archive: {error}') from error


def _extract(name: str, dep: dict, archive: Path, staging: Path, bins: dict) -> None:
    found: set[str] = set()
    notice_bytes = 0
    with zipfile.ZipFile(archive) as zf:
        infos = zf.infolist()
        if len(infos) > MAX_ENTRIES:
            raise FetchError(f'{name}: archive has {len(infos)} entries (cap {MAX_ENTRIES})')
        seen: set[str] = set()
        for info in infos:
            path = normalize_entry(info.filename)
            if is_symlink(info):
                raise FetchError(f'{name}: symlink entry {path}')
            key = path.lower()
            if key in seen:
                raise FetchError(f'{name}: duplicate entry {path}')
            seen.add(key)
            if path.endswith('/'):
                continue
            if path in bins:
                if info.file_size > MAX_BIN_BYTES:
                    raise FetchError(f'{name}: {path} oversized')
                target = staging / Path(path).name
                with zf.open(info) as source:
                    digest = copy_bounded(source, target, MAX_BIN_BYTES)
                if digest != bins[path]:
                    raise FetchError(f'{name}: {path} sha256 {digest} != pin {bins[path]}')
                found.add(path)
            elif notice_target(path, dep['notices']):
                if info.file_size > MAX_NOTICE_BYTES:
                    raise FetchError(f'{name}: notice {path} oversized')
                notice_bytes += info.file_size
                if notice_bytes > MAX_NOTICE_TOTAL:
                    raise FetchError(f'{name}: notices exceed {MAX_NOTICE_TOTAL} bytes')
                target = staging / 'licenses' / name / path
                target.parent.mkdir(parents=True, exist_ok=True)
                with zf.open(info) as source:
                    copy_bounded(source, target, MAX_NOTICE_BYTES)
    missing = sorted(set(bins) - found)
    if missing:
        raise FetchError(f'{name}: archive lacks pinned binaries {missing}')


def download(url: str, target: Path, size: int) -> None:
    with urllib.request.urlopen(url, timeout=60) as response, target.open('xb') as out:
        written = 0
        while True:
            block = response.read(CHUNK)
            if not block:
                break
            written += len(block)
            if written > size:
                raise FetchError(f'{url}: more than the pinned {size} bytes')
            out.write(block)
    if written != size:
        raise FetchError(f'{url}: {written} bytes, pin says {size}')


def verify_archive(name: str, dep: dict, archive: Path) -> None:
    actual = archive.stat().st_size
    if actual != dep['size']:
        raise FetchError(f'{name}: archive is {actual} bytes, pin says {dep["size"]}')
    digest = sha256_file(archive)
    if digest != dep['sha256'].lower():
        raise FetchError(f'{name}: archive sha256 {digest} does not match dependencies.json')


def installed_ok(name: str, dep: dict, dest: Path) -> bool:
    stamp = dest / 'pins.txt'
    if not stamp.is_file() or stamp.read_text(encoding='utf-8') != stamp_text(name, dep):
        return False
    expected = sorted([Path(p).name for p in dep['files']] + ['licenses', 'pins.txt'])
    if sorted(p.name for p in dest.iterdir()) != expected:
        return False  # planted or missing file -> reinstall from the verified archive
    return all((dest / Path(p).name).is_file() and not (dest / Path(p).name).is_symlink() and
               sha256_file(dest / Path(p).name) == sha.lower() for p, sha in dep['files'].items())


def fetch(root: Path, name: str, dep: dict, archive_override: Path | None) -> Path:
    dest = install_dir(root, name, dep)
    if installed_ok(name, dep, dest):
        print(f'{name} {dep["version"]}: ready at {dest}')
        return dest
    if archive_override is not None:
        archive = archive_override
    else:
        # Own directory per pinned archive; only ever holds this one file.
        download_dir = root / '.local' / 'toolchain' / 'downloads' / f'{name}-{dep["version"]}'
        archive = download_dir / f'{name}.zip'
        reuse = archive.is_file()
        if reuse:
            try:
                verify_archive(name, dep, archive)
            except FetchError:
                reuse = False
        if not reuse:
            if download_dir.exists():
                shutil.rmtree(download_dir)
            download_dir.mkdir(parents=True)
            print(f'Fetching {name} {dep["version"]} (shader build tool, never shipped)')
            part = download_dir / f'{name}.zip.part'
            download(dep['url'], part, dep['size'])
            part.rename(archive)
    verify_archive(name, dep, archive)
    staging = dest.with_name(dest.name + '.new')
    if staging.exists():
        shutil.rmtree(staging)
    staging.mkdir(parents=True)
    try:
        extract(name, dep, archive, staging)
        (staging / 'pins.txt').write_text(stamp_text(name, dep), encoding='utf-8', newline='\n')
    except BaseException:
        shutil.rmtree(staging, ignore_errors=True)
        raise
    if dest.exists():
        shutil.rmtree(dest)  # bootstrap-owned regenerable tool dir only
    staging.rename(dest)
    print(f'{name} {dep["version"]}: installed at {dest}')
    return dest


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--root', type=Path, default=ROOT)
    parser.add_argument('--archive', action='append', default=[], metavar='NAME=PATH',
                        help='use an already downloaded archive (still size + sha256 checked)')
    args = parser.parse_args(argv)
    overrides = {}
    for item in args.archive:
        name, sep, path = item.partition('=')
        if not sep or name not in NAMES:
            parser.error(f'--archive expects one of {NAMES}=PATH')
        overrides[name] = Path(path)
    try:
        pins = load_pins(args.root)
        for name in NAMES:
            fetch(args.root, name, pins[name], overrides.get(name))
    except (FetchError, OSError, zipfile.BadZipFile, zlib.error, EOFError) as error:
        print(f'fetch-shader-tools: {error}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())

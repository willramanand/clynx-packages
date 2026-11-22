"""Fetch the pinned Linux C3 compiler (dependencies.json `c3_linux`) into `.local/c3-linux/` (M0 step 0.2c).

Runs under the Linux Python of the WSL distro (tools/check-linux.sh) or any Python 3.10+; stdlib only, run with -I.
Prints the absolute path of the verified `c3c` on success; nonzero exit + one `fetch-c3-linux: ...` line on failure.

Untrusted-archive rules (same spirit as tools/shaders/rhift_shaders/fetch.py):
- https only (plain-http handler replaced, every redirect hop must be https); streamed size capped at the pin;
  sha256 of the whole archive checked before tarfile ever parses it;
- every member validated before anything is written: only regular files + directories (no symlink / hardlink /
  device / fifo), no absolute / drive / backslash / NUL / `.` / `..` component, no duplicates (exact or
  case-folded), every member under the single `c3/` top dir; entry count + per-file + total size capped;
- extraction streams into a fresh staging dir with exclusive creates; file modes = 0o755 / 0o644 only (no
  setuid / sticky bits); pinned files (`c3/c3c`) re-hashed after extraction; staging renamed into place last
  (old install parked as `.old`, removed only after the swap); no step runs through a symlinked path component;
- an existing install is reused only when its stamp names the pinned archive sha256 and every pinned file hash
  still matches.
"""
from __future__ import annotations

import hashlib
import json
import os
import shutil
import stat
import sys
import tarfile
import urllib.request
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / '.local'
DEST = LOCAL / 'c3-linux'          # .local/c3-linux/{download/, c3/, stamp.json}
MAX_ENTRIES = 5_000
MAX_FILE_BYTES = 256 << 20
MAX_TOTAL_BYTES = 1 << 30
CHUNK = 1 << 20
TIMEOUT_S = 120


class FetchError(Exception):
    pass


class _NoPlainHttp(urllib.request.HTTPHandler):
    def http_open(self, req):
        raise FetchError(f'{req.full_url}: plain http refused')


class _HttpsOnlyRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if not newurl.startswith('https://'):
            raise FetchError(f'{req.full_url}: redirect to non-https {newurl} refused')
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def require_plain(path: Path) -> Path:
    """Every existing component from the repo root down to `path` is a plain dir / file, never a link."""
    rel = path.relative_to(ROOT)
    cur = ROOT
    for part in rel.parts:
        cur = cur / part
        if cur.is_symlink():
            raise FetchError(f'{cur}: symlink in the install path: refused')
        if not cur.exists():
            break
    return path


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open('rb') as f:
        while block := f.read(CHUNK):
            h.update(block)
    return h.hexdigest()


def download(url: str, target: Path, size: int) -> None:
    if not url.startswith('https://'):
        raise FetchError(f'{url}: only https downloads are allowed')
    opener = urllib.request.build_opener(_NoPlainHttp, _HttpsOnlyRedirect)
    with opener.open(url, timeout=TIMEOUT_S) as response, require_plain(target).open('xb') as out:
        final = str(getattr(response, 'url', url) or url)
        if not final.startswith('https://'):
            raise FetchError(f'{url}: redirected to non-https {final}')
        written = 0
        while block := response.read(CHUNK):
            written += len(block)
            if written > size:
                raise FetchError(f'{url}: more than the pinned {size} bytes')
            out.write(block)
    if written != size:
        raise FetchError(f'{url}: {written} bytes, pin says {size}')


def member_path(name: str) -> PurePosixPath:
    """Validated archive member name → relative path under c3/."""
    if not name or '\0' in name or '\\' in name or ':' in name or name.startswith('/'):
        raise FetchError(f'member {name!r}: absolute / drive / backslash / NUL name')
    parts = [p for p in name.split('/') if p != '']
    if not parts or any(p in ('.', '..') for p in parts):
        raise FetchError(f'member {name!r}: empty, `.` or `..` component')
    if parts[0] != 'c3':
        raise FetchError(f'member {name!r}: outside the c3/ top dir')
    return PurePosixPath(*parts)


def scan(tar: tarfile.TarFile) -> list[tuple[PurePosixPath, tarfile.TarInfo]]:
    members = tar.getmembers()
    if len(members) > MAX_ENTRIES:
        raise FetchError(f'{len(members)} members > cap {MAX_ENTRIES}')
    seen: dict[str, str] = {}
    total = 0
    out = []
    for m in members:
        if not (m.isreg() or m.isdir()):
            raise FetchError(f'member {m.name!r}: not a regular file or directory (link / device / fifo)')
        rel = member_path(m.name)
        key = str(rel).casefold()
        kind = 'dir' if m.isdir() else 'file'
        if key in seen and not (kind == 'dir' and seen[key] == 'dir'):
            raise FetchError(f'member {m.name!r}: duplicate (exact or case-folded)')
        seen[key] = kind
        if m.isreg():
            if m.size > MAX_FILE_BYTES:
                raise FetchError(f'member {m.name!r}: {m.size} bytes > cap')
            total += m.size
            if total > MAX_TOTAL_BYTES:
                raise FetchError('archive expands past the total size cap')
        out.append((rel, m))
    # A file may not also be a parent dir of another member.
    files = {k for k, v in seen.items() if v == 'file'}
    for k in seen:
        for parent in PurePosixPath(k).parents:
            if str(parent) in files:
                raise FetchError(f'member {k!r}: parent {parent} is a file')
    return out


def extract(archive: Path, staging: Path) -> None:
    with tarfile.open(archive, 'r:gz') as tar:
        entries = scan(tar)
        for rel, m in entries:
            target = staging.joinpath(*rel.parts)
            if m.isdir():
                target.mkdir(parents=True, exist_ok=True)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            src = tar.extractfile(m)
            if src is None:
                raise FetchError(f'member {m.name!r}: unreadable')
            written = 0
            with src, target.open('xb') as out:
                while block := src.read(CHUNK):
                    written += len(block)
                    if written > m.size:
                        raise FetchError(f'member {m.name!r}: more bytes than its header says')
                    out.write(block)
            os.chmod(target, 0o755 if m.mode & stat.S_IXUSR else 0o644)


def installed_ok(pin: dict) -> bool:
    stamp = DEST / 'stamp.json'
    try:
        if json.loads(stamp.read_text(encoding='utf-8')).get('sha256') != pin['sha256']:
            return False
        return all(sha256_file(DEST.joinpath(*PurePosixPath(rel).parts)) == want for rel, want in pin['files'].items())
    except (OSError, ValueError):
        return False


def verify_files(base: Path, pin: dict) -> None:
    for rel, want in pin['files'].items():
        f = base.joinpath(*PurePosixPath(rel).parts)
        if not f.is_file():
            raise FetchError(f'pinned file {rel} missing from the archive')
        got = sha256_file(f)
        if got != want:
            raise FetchError(f'pinned file {rel} sha256 {got} != pin {want}')


def fetch(pin: dict) -> Path:
    exe = DEST / 'c3' / 'c3c'
    for p in (LOCAL, DEST, DEST / 'c3'):
        require_plain(p)
    if installed_ok(pin):
        return exe
    DEST.mkdir(parents=True, exist_ok=True)
    dl = require_plain(DEST / 'download')
    dl.mkdir(exist_ok=True)
    archive = dl / pin['url'].rsplit('/', 1)[-1]
    if archive.exists() and (archive.stat().st_size != pin['size'] or sha256_file(archive) != pin['sha256']):
        archive.unlink()  # stale / partial / tampered cache: fetch again
    if not archive.exists():
        part = archive.with_name(archive.name + '.part')
        if part.exists():
            part.unlink()
        try:
            download(pin['url'], part, pin['size'])
        except BaseException:
            part.unlink(missing_ok=True)
            raise
        got = sha256_file(part)
        if got != pin['sha256']:
            part.unlink()
            raise FetchError(f'{archive.name}: sha256 {got} != pin {pin["sha256"]}')
        part.rename(archive)
    elif sha256_file(archive) != pin['sha256']:
        raise FetchError(f'{archive.name}: sha256 mismatch')
    staging = require_plain(DEST / 'staging')
    old = require_plain(DEST / 'c3.old')
    for d in (staging, old):
        if d.exists():
            shutil.rmtree(d)
    staging.mkdir()
    try:
        extract(archive, staging)
        verify_files(staging, pin)
    except BaseException:
        shutil.rmtree(staging, ignore_errors=True)
        raise
    current = DEST / 'c3'
    if current.exists():
        current.rename(old)
    (staging / 'c3').rename(current)
    shutil.rmtree(staging, ignore_errors=True)
    shutil.rmtree(old, ignore_errors=True)
    (DEST / 'stamp.json').write_text(json.dumps({'version': pin['version'], 'sha256': pin['sha256']}) + '\n',
                                     encoding='utf-8', newline='\n')
    if not installed_ok(pin):
        raise FetchError('install does not verify after extraction')
    return exe


def main() -> int:
    try:
        pin = json.loads((ROOT / 'dependencies.json').read_text(encoding='utf-8'))['c3_linux']
        for key in ('version', 'url', 'sha256', 'size', 'files'):
            if key not in pin:
                raise FetchError(f'dependencies.json c3_linux lacks {key}')
        if not pin['files'] or any(not rel.startswith('c3/') for rel in pin['files']):
            raise FetchError('dependencies.json c3_linux.files must pin c3/ paths')
        print(fetch(pin))
        return 0
    except (FetchError, OSError, tarfile.TarError, KeyError, ValueError) as e:
        print(f'fetch-c3-linux: {e}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())

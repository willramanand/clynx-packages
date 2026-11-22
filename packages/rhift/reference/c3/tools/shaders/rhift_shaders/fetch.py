"""Fetch the pinned shader tools into `.local/toolchain/` (RQ-13 S1).

Untrusted-archive rules (security review: docs/architecture/rq13-shader-tool.md, Implementation notes S1):
- each tool downloads into its own new, empty dir `.local/toolchain/downloads/<name>-<version>/`; a cached
  archive is reused only if it is the dir's sole entry and passes the checks below;
- https only: plain-http handler refused and every redirect hop refused unless https (before it is followed);
  size checked against the pin while streaming; size + sha256 of the whole archive from the same open handle the
  zip parser then reads (no re-open by path); the archive is only ever read as data, nothing in it runs;
- every entry name is validated (no absolute / drive / `..` / NUL / device / trailing-dot names) even if not
  extracted; symlink entries, duplicates (exact, case-folded, slash-normalized, file-vs-dir) reject the archive;
- allowlist-only extraction: pinned binaries (each re-hashed against its own sha256) + license notices; streamed
  size caps per entry and in total; a missing pinned binary rejects the archive;
- extraction goes to a fresh staging dir, stamped (pins.json), verified like an installed dir, and renamed into
  place last (old dir parked as `.old`, restored if the swap fails); on any failure the staging dir is removed
  and the previous tool dir is left in place; no create / rmtree / rename ever runs through a link / junction:
  every component from the repo root down (`.local`, `.local/toolchain`, `downloads`, `downloads/<tool>`, tool
  dir, `.new`, `.old`, `licenses/`) is checked before each such step (`toolchain.require_plain`).
"""
from __future__ import annotations

import hashlib
import json
import os
import shutil
import stat
import sys
import threading
import time
import urllib.request
import zipfile
import zlib
from pathlib import Path

from . import ToolchainError
from . import toolchain as tc

MAX_ENTRIES = 100_000
MAX_BIN_BYTES = 128 << 20
MAX_NOTICE_BYTES = 4 << 20
MAX_NOTICE_TOTAL = 32 << 20
CHUNK = 1 << 20
TIMEOUT_S = 60            # per socket operation (connect, each recv)
DOWNLOAD_DEADLINE_S = 1800  # whole download, wall clock (H.1 D10): a slow drip within TIMEOUT_S still ends
_clock = time.monotonic


class FetchError(ToolchainError):
    pass


def _log(message: str) -> None:
    print(message, file=sys.stderr)


def is_symlink(info: zipfile.ZipInfo) -> bool:
    mode = info.external_attr >> 16
    return info.create_system == 3 and stat.S_ISLNK(mode)


def notice_target(path: str, notices: list[str]) -> bool:
    return any(path == item or (item.endswith('/') and path.startswith(item)) for item in notices)


def copy_bounded(source, target: Path, limit: int) -> str:
    """Stream source -> new file target (exclusive create); red past `limit` bytes. Returns sha256."""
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


def _inside(staging: Path, target: Path) -> Path:
    resolved = target.resolve()
    if not resolved.is_relative_to(staging.resolve()):
        raise FetchError(f'{target}: escapes the staging dir')
    return target


def scan_entries(name: str, infos: list[zipfile.ZipInfo]) -> list[tuple[str, zipfile.ZipInfo]]:
    """Validate every entry of the archive (extracted or not). Returns (normalized path, info) for files."""
    if len(infos) > MAX_ENTRIES:
        raise FetchError(f'{name}: archive has {len(infos)} entries (cap {MAX_ENTRIES})')
    seen: dict[str, bool] = {}  # case-folded path without trailing slash -> is_dir
    out = []
    for info in infos:
        path = tc.normalize_entry(info.filename)
        if is_symlink(info):
            raise FetchError(f'{name}: symlink entry {path}')
        is_dir = path.endswith('/')
        key = path.rstrip('/').casefold()
        if key in seen:
            raise FetchError(f'{name}: duplicate entry {path}')
        seen[key] = is_dir
        if not is_dir:
            out.append((path, info))
    for path, _ in out:  # a file may not also be the parent of another entry
        parts = path.casefold().split('/')
        for i in range(1, len(parts)):
            if seen.get('/'.join(parts[:i])) is False:
                raise FetchError(f'{name}: duplicate entry {path} (parent is a file)')
    return out


def extract(name: str, dep: dict, archive, staging: Path) -> dict[str, str]:
    """Allowlist-extract `archive` into empty `staging`: bins flat, notices under licenses/<name>/.

    `archive` is a path or an open binary handle (fetch passes the handle it hashed).
    Returns {relative posix path: sha256} for every written file."""
    try:
        return _extract(name, dep, archive, staging)
    except (zipfile.BadZipFile, zipfile.LargeZipFile, zlib.error, EOFError, NotImplementedError,
            RuntimeError, ValueError) as error:
        raise FetchError(f'{name}: corrupt archive: {error}') from error


def _extract(name: str, dep: dict, archive, staging: Path) -> dict[str, str]:
    bins = dict(dep['files'])
    written: dict[str, str] = {}
    notice_bytes = 0
    with zipfile.ZipFile(archive) as zf:
        for path, info in scan_entries(name, zf.infolist()):
            if path in bins:
                if info.file_size > MAX_BIN_BYTES:
                    raise FetchError(f'{name}: {path} oversized')
                rel = tc.flat_name(path)
                with zf.open(info) as source:
                    digest = copy_bounded(source, _inside(staging, staging / rel), MAX_BIN_BYTES)
                if digest != bins[path]:
                    raise FetchError(f'{name}: {path} sha256 {digest} != pin {bins[path]}')
                written[rel] = digest
            elif notice_target(path, dep['notices']):
                if info.file_size > MAX_NOTICE_BYTES:
                    raise FetchError(f'{name}: notice {path} oversized')
                notice_bytes += info.file_size
                if notice_bytes > MAX_NOTICE_TOTAL:
                    raise FetchError(f'{name}: notices exceed {MAX_NOTICE_TOTAL} bytes')
                rel = f'{tc.LICENSES}/{name}/{path}'
                tc.require_plain(staging, (staging / rel).parent, FetchError)  # licenses/<name>/... before mkdir
                target = _inside(staging, staging / rel)
                target.parent.mkdir(parents=True, exist_ok=True)
                with zf.open(info) as source:
                    written[rel] = copy_bounded(source, target, MAX_NOTICE_BYTES)
    missing = sorted(set(tc.flat_name(p) for p in bins) - set(written))
    if missing:
        raise FetchError(f'{name}: archive lacks pinned binaries {missing}')
    if tc.notices_digest(name, written) != dep['notices_sha256']:
        raise FetchError(f'{name}: archive notices differ from the pinned notices_sha256')
    return written


class _NoPlainHttp(urllib.request.HTTPHandler):
    """Replaces urllib's http handler: no plaintext request ever leaves the process."""

    def http_open(self, req):
        raise FetchError(f'{req.full_url}: plain http refused')


class _HttpsOnlyRedirect(urllib.request.HTTPRedirectHandler):
    """Refuse a redirect hop to anything but https before urllib follows it."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if not newurl.startswith('https://'):
            raise FetchError(f'{req.full_url}: redirect to non-https {newurl} refused')
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def build_opener(*extra) -> urllib.request.OpenerDirector:
    return urllib.request.build_opener(_NoPlainHttp, _HttpsOnlyRedirect, *extra)


def _open(url: str):
    return build_opener().open(url, timeout=TIMEOUT_S)


def _open_bounded(url: str, deadline: float):
    """_open(url) bounded by the download deadline (H.2c): connect, TLS and a server dripping its headers all
    happen inside open, before any body read could check the clock. The open runs on a daemon worker; past the
    deadline it is abandoned (FetchError) and a response that arrives late is closed by the worker itself."""
    lock = threading.Lock()
    done = threading.Event()
    box: dict = {}

    def work():
        try:
            response = _open(url)
        except BaseException as error:  # handed to the caller below
            with lock:
                box['error'] = error
            done.set()
            return
        with lock:
            if box.get('abandoned'):
                response.close()
            else:
                box['response'] = response
        done.set()

    threading.Thread(target=work, name='rhift-shaders-open', daemon=True).start()
    done.wait(max(0.0, deadline - _clock()))
    with lock:
        if 'response' in box:
            if _clock() > deadline:
                box['response'].close()
            else:
                return box['response']
        elif 'error' in box:
            raise box['error']
        box['abandoned'] = True
    raise FetchError(f'{url}: download deadline of {DOWNLOAD_DEADLINE_S} s passed while opening '
                     '(connect / TLS / headers)')


def download(url: str, target: Path, size: int) -> None:
    """Stream url -> new file target; red on non-https (any hop), a byte count != pin, or past the wall-clock
    deadline, which starts before the open (connect / TLS / headers count). read1 = at most one socket read per
    block, so the deadline is checked at least every TIMEOUT_S while streaming."""
    if not url.startswith('https://'):
        raise FetchError(f'{url}: only https downloads are allowed')
    deadline = _clock() + DOWNLOAD_DEADLINE_S
    with _open_bounded(url, deadline) as response, target.open('xb') as out:
        final = getattr(response, 'url', url) or url
        if not str(final).startswith('https://'):
            raise FetchError(f'{url}: redirected to non-https {final}')
        read = getattr(response, 'read1', None) or response.read
        written = 0
        while True:
            if _clock() > deadline:
                raise FetchError(f'{url}: download deadline of {DOWNLOAD_DEADLINE_S} s passed after {written} bytes')
            block = read(CHUNK)
            if not block:
                break
            written += len(block)
            if written > size:
                raise FetchError(f'{url}: more than the pinned {size} bytes')
            out.write(block)
    if written != size:
        raise FetchError(f'{url}: {written} bytes, pin says {size}')


def open_archive(name: str, archive: Path):
    """Open the archive once (no link, regular file); the caller verifies + parses this same handle."""
    if tc.is_link(archive) or not archive.is_file():
        raise FetchError(f'{name}: {archive} is not a plain file')
    handle = archive.open('rb')
    if not stat.S_ISREG(os.fstat(handle.fileno()).st_mode):
        handle.close()
        raise FetchError(f'{name}: {archive} is not a plain file')
    return handle


def verify_handle(name: str, dep: dict, handle) -> None:
    """Size + sha256 of an open archive handle against the pin; leaves the handle at offset 0."""
    actual = os.fstat(handle.fileno()).st_size
    if actual != dep['size']:
        raise FetchError(f'{name}: archive is {actual} bytes, pin says {dep["size"]}')
    handle.seek(0)
    digest = hashlib.sha256()
    read = 0
    for block in iter(lambda: handle.read(CHUNK), b''):
        read += len(block)
        digest.update(block)
    if read != dep['size']:
        raise FetchError(f'{name}: archive read {read} bytes, pin says {dep["size"]}')
    if digest.hexdigest() != dep['sha256']:
        raise FetchError(f'{name}: archive sha256 {digest.hexdigest()} does not match dependencies.json')
    handle.seek(0)


def verify_archive(name: str, dep: dict, archive: Path) -> None:
    with open_archive(name, archive) as handle:
        verify_handle(name, dep, handle)


def _plain(root: Path, path: Path) -> Path:
    """Every component from root down to path is a plain dir / file (no link / junction), inside root."""
    return tc.require_plain(root, path, FetchError)


def _remove_tree(root: Path, path: Path) -> None:
    """Remove a bootstrap-owned dir; never follow or delete through a link / junction (leaf or any parent)."""
    _plain(root, path)
    if not os.path.lexists(path):
        return
    shutil.rmtree(path)


def _discard(root: Path, path: Path) -> None:
    """Rollback removal: best effort, never through a link / junction, never masks the original error."""
    try:
        _plain(root, path)
    except ToolchainError:
        return
    shutil.rmtree(path, ignore_errors=True)


def download_dir(root: Path, name: str, dep: dict) -> Path:
    return tc.download_dir(root, name, dep)


def _cached_archive(root: Path, name: str, dep: dict, folder: Path) -> Path:
    """Reuse the cached archive only if it is the dir's sole entry and verifies; else re-download."""
    archive = _plain(root, folder / f'{name}.zip')
    try:
        if folder.is_dir() and [p.name for p in folder.iterdir()] == [archive.name]:
            verify_archive(name, dep, archive)
            return archive
    except (OSError, ToolchainError):
        pass
    _remove_tree(root, folder)
    folder.mkdir(parents=True)
    _plain(root, folder)
    _log(f'Fetching {name} {dep["version"]} (shader build tool, never shipped)')
    part = folder / f'{name}.zip.part'
    download(dep['url'], part, dep['size'])
    _plain(root, part)
    part.rename(_plain(root, archive))
    return archive


def fetch(root: Path, name: str, dep: dict, archive_override: Path | None = None) -> tc.Tool:
    """Install one pinned tool (no-op if the installed dir already verifies). Returns the verified Tool."""
    try:
        tool = tc.verify_tool(root, name, dep)
        _log(f'{name} {dep["version"]}: ready at {tool.dir}')
        return tool
    except ToolchainError:
        pass
    dest = _plain(root, tc.install_dir(root, name, dep))
    staging = dest.with_name(dest.name + '.new')
    old = dest.with_name(dest.name + '.old')
    _remove_tree(root, staging)  # link / junction guard runs before any download or extraction
    _remove_tree(root, old)
    if archive_override is not None:
        archive = archive_override
    else:
        archive = _cached_archive(root, name, dep, download_dir(root, name, dep))
    with open_archive(name, archive) as handle:
        verify_handle(name, dep, handle)
        _plain(root, staging)
        staging.mkdir(parents=True)
        try:
            _plain(root, staging)
            written = extract(name, dep, handle, staging)
            stamp = dict(tc.stamp_identity(name, dep), files=dict(sorted(written.items())))
            _write_stamp(root, staging, stamp)
            tc.verify_tool_dir(name, dep, staging)
        except BaseException:
            _discard(root, staging)
            raise
    _swap_in(root, staging, dest, old)
    tool = tc.verify_tool(root, name, dep)
    _log(f'{name} {dep["version"]}: installed at {dest}')
    return tool


def _write_stamp(root: Path, staging: Path, stamp: dict) -> None:
    """Exclusive create: never overwrite a file planted in staging (or behind a link swapped in mid-extract)."""
    target = _plain(root, staging / tc.STAMP)
    try:
        with target.open('x', encoding='utf-8', newline='\n') as out:
            out.write(json.dumps(stamp, indent=1) + '\n')
    except FileExistsError as error:
        raise FetchError(f'{target}: already exists in fresh staging; refusing to overwrite') from error


def _swap_in(root: Path, staging: Path, dest: Path, old: Path) -> None:
    """dest -> old, staging -> dest; on failure put old back and drop staging. Then remove old (best effort)."""
    for path in (staging, dest, old):
        _plain(root, path)
    parked = False
    try:
        if os.path.lexists(dest):
            dest.rename(old)
            parked = True
        staging.rename(dest)
    except BaseException as error:
        _discard(root, staging)
        if parked and not os.path.lexists(dest):
            try:
                _plain(root, old)
                _plain(root, dest)
            except ToolchainError:
                pass  # a link appeared mid-swap: leave old parked rather than rename through it
            else:
                old.rename(dest)
        if isinstance(error, OSError):
            raise FetchError(f'{dest}: install swap failed, previous dir kept: {error}') from error
        raise
    try:
        _remove_tree(root, old)
    except OSError as error:  # e.g. a file in the old dir still open; next fetch retries the removal
        _log(f'{old}: not removed yet ({error})')


def fetch_all(root: Path, pins: dict[str, dict], overrides: dict[str, Path] | None = None) -> tc.Toolchain:
    overrides = overrides or {}
    return tc.Toolchain({name: fetch(root, name, dep, overrides.get(name)) for name, dep in pins.items()})

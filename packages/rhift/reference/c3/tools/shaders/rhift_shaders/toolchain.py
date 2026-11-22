"""Pinned shader tools: pin loading and the verify-before-every-run check (RQ-13 S1).

Pins live in `dependencies.json` (keys in NAMES). An installed tool dir is
`<root>/.local/toolchain/<name>-<version>/` and holds exactly:
- the pinned binaries, flat (file name of each `files` key), each hashed against dependencies.json;
- `licenses/<name>/...` notice copies from the archive;
- `pins.json`, the install stamp: pin identity + sha256 of every other file in the dir.
The notice set is pinned too (`notices_sha256` = digest over sorted path + sha256), so a stamp edited to cover a
planted file under licenses/ is still red.
Anything else in the tree (planted DLL, symlink, junction, NTFS alternate data stream, missing or changed
file) -> ToolchainError.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import stat
from dataclasses import dataclass
from pathlib import Path

from . import ToolchainError

NAMES = ('slang', 'dxc', 'spirv_tools')
STAMP = 'pins.json'
LICENSES = 'licenses'
STAMP_SCHEMA = 1
MAX_ARCHIVE_BYTES = 256 << 20
MAX_DEPS_BYTES = 64 << 10
MAX_STAMP_BYTES = 256 << 10
MAX_ENTRY_NAME = 1024
CHUNK = 1 << 20
_HEX64 = re.compile(r'[0-9a-f]{64}')
_VERSION = re.compile(r'[A-Za-z0-9][A-Za-z0-9._-]{0,63}')
_DIGITS = [*'0123456789', '¹', '²', '³']  # Windows also maps COM¹ / LPT² to devices
WINDOWS_DEVICES = {'CON', 'PRN', 'AUX', 'NUL', 'CONIN$', 'CONOUT$',
                   *(f'COM{d}' for d in _DIGITS), *(f'LPT{d}' for d in _DIGITS)}


def default_root() -> Path:
    """Rhift repo root (this file is tools/shaders/rhift_shaders/toolchain.py)."""
    return Path(__file__).resolve().parents[3]


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open('rb') as handle:
        for block in iter(lambda: handle.read(CHUNK), b''):
            digest.update(block)
    return digest.hexdigest()


def read_capped(path: Path, limit: int) -> bytes:
    with path.open('rb') as handle:
        data = handle.read(limit + 1)
    if len(data) > limit:
        raise ToolchainError(f'{path}: larger than {limit} bytes')
    return data


def normalize_entry(raw: str) -> str:
    """Validate one archive entry / pinned path; return it with forward slashes. Raises on unsafe names."""
    if not isinstance(raw, str):
        raise ToolchainError(f'unsafe archive entry {raw!r}')
    path = raw.replace('\\', '/')
    if not path or len(path) > MAX_ENTRY_NAME or '\0' in path or path.startswith('/') or ':' in path:
        raise ToolchainError(f'unsafe archive entry {raw!r}')
    if any(ord(ch) < 0x20 for ch in path):
        raise ToolchainError(f'unsafe archive entry {raw!r}')
    parts = path[:-1].split('/') if path.endswith('/') else path.split('/')
    if any(part in ('', '.', '..') for part in parts):
        raise ToolchainError(f'unsafe archive entry {raw!r}')
    # Windows strips trailing dots/spaces and maps device names (CON, NUL, COM1...) to devices.
    if any(part[-1] in '. ' or part.split('.')[0].rstrip(' ').upper() in WINDOWS_DEVICES for part in parts):
        raise ToolchainError(f'unsafe archive entry {raw!r}')
    isreserved = getattr(os.path, 'isreserved', None)  # Python 3.13+ on Windows
    if isreserved is not None and any(isreserved(part) for part in parts):
        raise ToolchainError(f'unsafe archive entry {raw!r}')
    return path


def flat_name(path: str) -> str:
    return path.rsplit('/', 1)[-1]


def _check_pin(name: str, dep) -> dict:
    if not isinstance(dep, dict):
        raise ToolchainError(f'dependencies.json lacks {name}')
    for key in ('version', 'url', 'sha256', 'size', 'files', 'notices', 'notices_sha256'):
        if key not in dep:
            raise ToolchainError(f'dependencies.json {name} lacks {key}')
    if not isinstance(dep['version'], str) or not _VERSION.fullmatch(dep['version']):
        raise ToolchainError(f'{name}: version {dep["version"]!r} is not a plain version string')
    if not isinstance(dep['url'], str) or not dep['url'].startswith('https://'):
        raise ToolchainError(f'{name}: url must be https')
    if not isinstance(dep['sha256'], str) or not _HEX64.fullmatch(dep['sha256']):
        raise ToolchainError(f'{name}: sha256 must be 64 lowercase hex digits')
    if not isinstance(dep['notices_sha256'], str) or not _HEX64.fullmatch(dep['notices_sha256']):
        raise ToolchainError(f'{name}: notices_sha256 must be 64 lowercase hex digits')
    size = dep['size']
    if not (type(size) is int and 0 < size <= MAX_ARCHIVE_BYTES):
        raise ToolchainError(f'{name}: pinned size out of bounds (1..{MAX_ARCHIVE_BYTES})')
    files = dep['files']
    if not isinstance(files, dict) or not files:
        raise ToolchainError(f'{name}: files must be a non-empty object')
    flat: set[str] = set()
    for path, digest in files.items():
        norm = normalize_entry(path)
        if norm != path or path.endswith('/'):
            raise ToolchainError(f'{name}: pinned file {path!r} must be a forward-slash file path')
        if not isinstance(digest, str) or not _HEX64.fullmatch(digest):
            raise ToolchainError(f'{name}: {path} sha256 must be 64 lowercase hex digits')
        key = flat_name(path).casefold()
        if key in flat or key in (STAMP.casefold(), LICENSES.casefold()):
            raise ToolchainError(f'{name}: pinned file name {flat_name(path)!r} collides')
        flat.add(key)
    notices = dep['notices']
    if not isinstance(notices, list) or not all(isinstance(item, str) for item in notices):
        raise ToolchainError(f'{name}: notices must be a list of archive paths')
    for item in notices:
        if normalize_entry(item) != item:
            raise ToolchainError(f'{name}: notice {item!r} must be a forward-slash path')
        if item in files:
            raise ToolchainError(f'{name}: notice {item!r} is also a pinned binary')
    return dep


def load_pins(deps_path: Path, names: tuple[str, ...] = NAMES) -> dict[str, dict]:
    """Read + validate the shader tool pins from dependencies.json (read capped at 64 KiB)."""
    try:
        data = json.loads(read_capped(deps_path, MAX_DEPS_BYTES).decode('utf-8'))
    except (OSError, UnicodeDecodeError, ValueError) as error:
        raise ToolchainError(f'{deps_path}: {error}') from error
    if not isinstance(data, dict):
        raise ToolchainError(f'{deps_path}: top level must be an object')
    return {name: _check_pin(name, data.get(name)) for name in names}


def notices_digest(name: str, files: dict) -> str:
    """Digest of the notice set: sorted `<archive path>\0<sha256>\n` lines of files under licenses/<name>/."""
    prefix = f'{LICENSES}/{name}/'
    lines = sorted(f'{rel[len(prefix):]}\0{digest}\n' for rel, digest in files.items() if rel.startswith(prefix))
    return hashlib.sha256(''.join(lines).encode('utf-8')).hexdigest()


def install_dir(root: Path, name: str, dep: dict) -> Path:
    return root / '.local' / 'toolchain' / f'{name}-{dep["version"]}'


def download_dir(root: Path, name: str, dep: dict) -> Path:
    return root / '.local' / 'toolchain' / 'downloads' / f'{name}-{dep["version"]}'


def stamp_identity(name: str, dep: dict) -> dict:
    return {'schema': STAMP_SCHEMA, 'name': name, 'version': dep['version'], 'archive_sha256': dep['sha256']}


@dataclass(frozen=True)
class Tool:
    """One verified tool dir. `files` maps every file (relative posix path, stamp excluded) to its sha256."""
    name: str
    version: str
    archive_sha256: str
    dir: Path
    files: dict

    def path(self, file_name: str) -> Path:
        if file_name not in self.files:
            raise ToolchainError(f'{self.name}: {file_name} is not a pinned file')
        return self.dir / file_name


@dataclass(frozen=True)
class Toolchain:
    tools: dict

    @property
    def slangc(self) -> Path:
        return self.tools['slang'].path('slangc.exe')

    @property
    def dxc_dir(self) -> Path:
        return self.tools['dxc'].dir

    @property
    def spirv_val(self) -> Path:
        return self.tools['spirv_tools'].path('spirv-val.exe')

    def lock_entry(self) -> dict:
        """Tool identity for a build lock: versions + archive + file sha256, no absolute paths."""
        return {name: {'version': tool.version, 'archive_sha256': tool.archive_sha256,
                       'files': {path: digest for path, digest in sorted(tool.files.items())
                                 if not path.startswith(LICENSES + '/')}}
                for name, tool in sorted(self.tools.items())}


def is_link(path: Path) -> bool:
    try:
        info = os.lstat(path)
    except OSError as error:
        raise ToolchainError(f'{path}: {error}') from error
    if stat.S_ISLNK(info.st_mode):
        return True
    if getattr(info, 'st_reparse_tag', 0):  # junctions + other reparse points (Windows)
        return True
    if bool(getattr(info, 'st_file_attributes', 0) & getattr(stat, 'FILE_ATTRIBUTE_REPARSE_POINT', 0)):
        return True
    isjunction = getattr(os.path, 'isjunction', None)
    return bool(isjunction and isjunction(path))


def require_plain(root: Path, target: Path, error: type[ToolchainError] = ToolchainError) -> Path:
    """Red unless every existing component from root (exclusive) down to target is a plain dir / file.

    Walks each parent (`.local`, `.local/toolchain`, `downloads`, ...), not just the leaf: a link / junction /
    reparse point anywhere below root would redirect creates, renames and rmtrees outside the repo. Also red
    if target is not lexically under root or resolves outside it. Call before every create / rmtree / rename."""
    try:
        parts = target.relative_to(root).parts
    except ValueError:
        raise error(f'{target}: not under {root}') from None
    if any(part in ('', '.', '..') for part in parts):
        raise error(f'{target}: not a plain path under {root}')
    current = root
    for part in parts:
        current = current / part
        if not os.path.lexists(current):
            break  # nothing below a missing component exists yet
        if is_link(current):
            raise error(f'{current} is a link / junction; remove it by hand')
    if not target.resolve().is_relative_to(root.resolve()):
        raise error(f'{target}: resolves outside {root}')
    return target


def alt_streams(path: Path) -> list[str]:
    """Names of NTFS alternate data streams on a file or dir (Windows; [] elsewhere). Unreadable -> error."""
    if os.name != 'nt':
        return []
    import ctypes
    from ctypes import wintypes

    class FindStreamData(ctypes.Structure):
        _fields_ = [('StreamSize', ctypes.c_longlong), ('cStreamName', ctypes.c_wchar * (260 + 36))]

    kernel32 = ctypes.WinDLL('kernel32', use_last_error=True)  # KnownDLL: always from System32
    find_first = kernel32.FindFirstStreamW
    find_first.argtypes = [wintypes.LPCWSTR, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD]
    find_first.restype = wintypes.HANDLE
    find_next = kernel32.FindNextStreamW
    find_next.argtypes = [wintypes.HANDLE, ctypes.c_void_p]
    find_next.restype = wintypes.BOOL
    find_close = kernel32.FindClose
    find_close.argtypes = [wintypes.HANDLE]
    invalid = wintypes.HANDLE(-1).value
    error_handle_eof = 38
    data = FindStreamData()
    handle = find_first(str(path), 0, ctypes.byref(data), 0)
    if handle == invalid:
        error = ctypes.get_last_error()
        if error == error_handle_eof:  # no streams at all (typical for a plain dir)
            return []
        raise ToolchainError(f'{path}: cannot enumerate streams (Windows error {error})')
    names = []
    try:
        while True:
            if data.cStreamName not in ('::$DATA',):
                names.append(data.cStreamName)
            if not find_next(handle, ctypes.byref(data)):
                error = ctypes.get_last_error()
                if error != error_handle_eof:
                    raise ToolchainError(f'{path}: cannot enumerate streams (Windows error {error})')
                return names
    finally:
        find_close(handle)


def _walk(top: Path) -> tuple[set[str], set[str]]:
    """Every file + dir under top as relative posix paths. Links / reparse points / specials -> error."""
    files: set[str] = set()
    dirs: set[str] = set()
    if alt_streams(top):
        raise ToolchainError(f'{top}: carries alternate data streams {alt_streams(top)}')
    pending = [top]
    while pending:
        current = pending.pop()
        with os.scandir(current) as entries:
            for entry in entries:
                path = Path(entry.path)
                rel = path.relative_to(top).as_posix()
                if is_link(path):
                    raise ToolchainError(f'{top}: {rel} is a link / reparse point')
                mode = os.lstat(path).st_mode
                streams = alt_streams(path)
                if streams:
                    raise ToolchainError(f'{top}: {rel} carries alternate data streams {streams}')
                if stat.S_ISDIR(mode):
                    dirs.add(rel)
                    pending.append(path)
                elif stat.S_ISREG(mode):
                    files.add(rel)
                else:
                    raise ToolchainError(f'{top}: {rel} is not a regular file')
    return files, dirs


def _read_stamp(name: str, dep: dict, dest: Path) -> dict:
    try:
        stamp = json.loads(read_capped(dest / STAMP, MAX_STAMP_BYTES).decode('utf-8'))
    except (OSError, UnicodeDecodeError, ValueError) as error:
        raise ToolchainError(f'{name}: install stamp unreadable: {error}') from error
    if not isinstance(stamp, dict) or not isinstance(stamp.get('files'), dict):
        raise ToolchainError(f'{name}: install stamp malformed')
    identity = {key: stamp.get(key) for key in ('schema', 'name', 'version', 'archive_sha256')}
    if identity != stamp_identity(name, dep):
        raise ToolchainError(f'{name}: install stamp {identity} does not match the pin')
    return stamp['files']


def verify_tool(root: Path, name: str, dep: dict) -> Tool:
    """Red unless the installed tool dir holds exactly the pinned + stamped files with matching sha256."""
    dest = install_dir(root, name, dep)
    for path in (dest, dest.with_name(dest.name + '.new'), dest.with_name(dest.name + '.old'),
                 download_dir(root, name, dep)):  # every path fetch writes for this tool
        require_plain(root, path)
    if not os.path.lexists(dest):
        raise ToolchainError(f'{name} {dep["version"]}: not fetched ({dest}); run rhift-shaders fetch')
    return verify_tool_dir(name, dep, dest)


def verify_tool_dir(name: str, dep: dict, dest: Path) -> Tool:
    if is_link(dest) or not dest.is_dir():
        raise ToolchainError(f'{name}: {dest} is not a plain directory')
    stamped = _read_stamp(name, dep, dest)
    bins = {flat_name(path): digest for path, digest in dep['files'].items()}
    for file_name, digest in bins.items():
        if stamped.get(file_name) != digest:
            raise ToolchainError(f'{name}: stamp lacks pinned {file_name} with its dependencies.json sha256')
    for rel, digest in stamped.items():
        if not isinstance(rel, str) or not isinstance(digest, str) or not _HEX64.fullmatch(digest):
            raise ToolchainError(f'{name}: install stamp malformed')
        if rel not in bins and not rel.startswith(f'{LICENSES}/{name}/'):
            raise ToolchainError(f'{name}: install stamp lists unexpected {rel}')
    files, dirs = _walk(dest)
    expected = set(stamped) | {STAMP}
    extra = sorted(files - expected)
    missing = sorted(expected - files)
    if extra or missing:
        raise ToolchainError(f'{name}: tool dir differs from the pin (extra {extra}, missing {missing})')
    parents = {'/'.join(rel.split('/')[:i]) for rel in stamped for i in range(1, rel.count('/') + 1)}
    if dirs - parents:
        raise ToolchainError(f'{name}: tool dir has unexpected dirs {sorted(dirs - parents)}')
    for rel, digest in sorted(stamped.items()):
        actual = sha256_file(dest / rel)
        if actual != digest:
            raise ToolchainError(f'{name}: {rel} sha256 {actual} != pinned {digest}')
    if notices_digest(name, stamped) != dep['notices_sha256']:
        raise ToolchainError(f'{name}: notice files differ from the pinned notices_sha256')
    return Tool(name, dep['version'], dep['sha256'], dest, dict(stamped))


def verify_tools(root: Path | None = None, deps_path: Path | None = None,
                 names: tuple[str, ...] = NAMES) -> Toolchain:
    """Library entry point: call before every compile run. Returns resolved tool paths + hashes."""
    root = default_root() if root is None else root
    pins = load_pins(root / 'dependencies.json' if deps_path is None else deps_path, names)
    return Toolchain({name: verify_tool(root, name, pins[name]) for name in names})

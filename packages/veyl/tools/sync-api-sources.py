"""Provision byte-exact pinned development sources; never execute fetched code.

Default fetches missing cache entries only. --repair explicitly replaces drift;
--check verifies the whole index/cache offline without creating anything.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path, PureWindowsPath
import re
import stat
import sys
import tempfile
from urllib.error import URLError
from urllib.parse import quote, unquote, urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener

ROOT = Path(__file__).resolve().parents[1]
INDEX = 'config/upstream-api-sources.json'
MAX_SOURCE_BYTES = 16 * 1024 * 1024
HEX40 = re.compile(r'[0-9a-f]{40}\Z')
HEX64 = re.compile(r'[0-9a-f]{64}\Z')
REPOSITORY = re.compile(r'[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9_.-]+\Z')
RESERVED = {'CON', 'PRN', 'AUX', 'NUL'} | {f'{prefix}{number}' for prefix in ('COM', 'LPT') for number in range(1, 10)}


class SyncError(ValueError):
    """Invalid manifest, unavailable source, or integrity/publication failure."""


class CacheTooLarge(SyncError):
    """Drift can be repaired without reading an oversized local cache file."""


def git_blob(data):
    header = b'blob ' + str(len(data)).encode('ascii') + b'\0'
    return hashlib.sha1(header + data, usedforsecurity=False).hexdigest()


def relative_path(value, label):
    if not isinstance(value, str) or not value or '\\' in value or PureWindowsPath(value).drive:
        raise SyncError(f'{label} must be a canonical workspace-relative POSIX path')
    if value.startswith('/') or any(ord(char) < 32 or ord(char) == 127 for char in value) or any(char in value for char in ':?#<>"|*'):
        raise SyncError(f'{label} must not contain a drive, URL, query or absolute path')
    parts = value.split('/')
    if any(not part or part in ('.', '..') or part.endswith((' ', '.')) or part.split('.')[0].rstrip(' ').upper() in RESERVED for part in parts):
        raise SyncError(f'{label} has a noncanonical or reserved path component')
    return parts


def contained_path(root, value, label):
    parts = relative_path(value, label)
    candidate = root
    for part in parts:
        candidate = candidate / part
        if candidate.is_symlink() or (hasattr(candidate, 'is_junction') and candidate.is_junction()):
            raise SyncError(f'{label} must not traverse symlinks or junctions: {value}')
        try:
            candidate.resolve().relative_to(root)
        except (ValueError, OSError) as error:
            raise SyncError(f'{label} escapes workspace: {value}') from error
    return candidate


def workspace(root):
    selected = Path(root).resolve(strict=True)
    if not selected.is_dir():
        raise SyncError('Workspace root must be an existing directory')
    return selected


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise SyncError(f'Duplicate JSON identity/metadata key: {key}')
        result[key] = value
    return result


def validate_identity(repository, commit):
    if not isinstance(repository, str) or not REPOSITORY.fullmatch(repository) or repository.split('/')[1] in ('.', '..'):
        raise SyncError('Source index needs a plain GitHub owner/repository identity')
    if not isinstance(commit, str) or not HEX40.fullmatch(commit):
        raise SyncError('Source index needs an exact lowercase 40-hex Git commit')


def load_index(root, index=INDEX):
    index_path = contained_path(root, os.fspath(index), 'Source index path')
    try:
        manifest = json.loads(index_path.read_text(encoding='utf-8'), object_pairs_hook=unique_object)
    except (OSError, UnicodeError, json.JSONDecodeError) as error:
        raise SyncError(f'Cannot read pinned source index: {index}') from error
    if not isinstance(manifest, dict):
        raise SyncError('Pinned source index must be an object')
    schema = manifest.get('schema', manifest.get('schema_version'))
    if type(schema) is not int or schema != 1 or any(type(manifest[key]) is not int or manifest[key] != 1 for key in ('schema', 'schema_version') if key in manifest):
        raise SyncError('Unsupported or inconsistent pinned source-index schema')
    repository, commit = manifest.get('repository'), manifest.get('commit')
    validate_identity(repository, commit)
    if not isinstance(manifest.get('sources'), list) or not manifest['sources']:
        raise SyncError('Source index needs a nonempty sources list')
    entries, seen_paths, seen_caches = [], set(), set()
    for original in manifest['sources']:
        if not isinstance(original, dict):
            raise SyncError('Every pinned source entry must be an object')
        entry = {key: original.get(key) for key in ('path', 'cache_path', 'sha256', 'git_blob')}
        for key, pattern in (('sha256', HEX64), ('git_blob', HEX40)):
            if not isinstance(entry[key], str) or not pattern.fullmatch(entry[key]):
                raise SyncError(f'Invalid pinned {key} identity: {entry["path"]}')
        contained_path(root, entry['path'], 'Upstream source path')
        cache = contained_path(root, entry['cache_path'], 'Pinned cache path')
        if cache == index_path:
            raise SyncError('Pinned cache path must not replace its source index')
        if entry['cache_path'].split('/')[0] != '.local':
            raise SyncError('Pinned source cache must stay under ignored .local/')
        if entry['path'].casefold() in seen_paths or entry['cache_path'].casefold() in seen_caches:
            raise SyncError('Duplicate or case-aliasing source/cache path in index')
        seen_paths.add(entry['path'].casefold())
        seen_caches.add(entry['cache_path'].casefold())
        if 'line_count' in original and (type(original['line_count']) is not int or original['line_count'] < 0):
            raise SyncError('Source line_count must be a nonnegative integer')
        entries.append(entry)
    return repository, commit, sorted(entries, key=lambda entry: entry['path'])


def source_url(repository, commit, path):
    # All three components are validated before construction; there is no URL,
    # branch, redirect, alternate host or protocol override in the manifest.
    validate_identity(repository, commit)
    relative_path(path, 'Upstream source path')
    return f'https://raw.githubusercontent.com/{repository}/{commit}/{quote(path, safe="/")}'


def validate_url(url):
    parsed = urlsplit(url)
    if parsed.scheme != 'https' or parsed.netloc != 'raw.githubusercontent.com' or parsed.query or parsed.fragment:
        raise SyncError('Only exact pinned HTTPS raw.githubusercontent.com source URLs are allowed')
    parts = parsed.path.split('/', 4)
    if len(parts) != 5 or parts[0] or source_url(f'{parts[1]}/{parts[2]}', parts[3], unquote(parts[4])) != url:
        raise SyncError('Source URL must contain canonical repository/40-hex-commit/path components')


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, request, file, code, message, headers, new_url):
        raise SyncError('Pinned source downloads must not redirect')


def fetch_bytes(url):
    validate_url(url)
    request = Request(url, headers={'User-Agent': 'gpui-c3-pinned-api-source-sync/1', 'Accept-Encoding': 'identity'})
    try:
        with build_opener(NoRedirect()).open(request, timeout=30) as response:
            if response.geturl() != url:
                raise SyncError('Pinned source response changed its exact URL')
            data = response.read(MAX_SOURCE_BYTES + 1)
    except (OSError, URLError) as error:
        raise SyncError(f'Cannot download pinned source: {url}: {error}') from error
    if len(data) > MAX_SOURCE_BYTES:
        raise SyncError(f'Pinned source exceeds {MAX_SOURCE_BYTES}-byte limit')
    return data


def verify(data, entry):
    if not isinstance(data, bytes) or len(data) > MAX_SOURCE_BYTES:
        raise SyncError(f'Expected bounded source bytes: {entry["path"]}')
    sha256, blob = hashlib.sha256(data).hexdigest(), git_blob(data)
    wrong = []
    if sha256 != entry['sha256']:
        wrong.append('SHA256')
    if blob != entry['git_blob']:
        wrong.append('Git blob')
    if wrong:
        raise SyncError(f'Pinned source {" and ".join(wrong)} drift: {entry["path"]}')


def cached_bytes(root, entry):
    path = contained_path(root, entry['cache_path'], 'Pinned cache path')
    if not path.exists():
        return None
    if not stat.S_ISREG(path.stat().st_mode):
        raise SyncError(f'Pinned cache entry is not a regular file: {entry["cache_path"]}')
    if path.stat().st_size > MAX_SOURCE_BYTES:
        raise CacheTooLarge(f'Pinned cache exceeds source byte limit: {entry["cache_path"]}')
    return path.read_bytes()


def publish(root, entry, data, repair):
    # Download verification precedes even directory creation. Same-directory
    # replacement publishes one complete file and never truncates an old cache.
    verify(data, entry)
    destination = contained_path(root, entry['cache_path'], 'Pinned cache path')
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination = contained_path(root, entry['cache_path'], 'Pinned cache path')
    temporary, descriptor = None, None
    try:
        descriptor, name = tempfile.mkstemp(prefix=f'.{destination.name}.', suffix='.tmp', dir=destination.parent)
        temporary = Path(name)
        stream = os.fdopen(descriptor, 'wb')
        descriptor = None
        with stream:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        verify(temporary.read_bytes(), entry)
        contained_path(root, entry['cache_path'], 'Pinned cache path')
        try:
            existing = cached_bytes(root, entry)
        except CacheTooLarge as error:
            if not repair:
                raise SyncError(f'{error}; explicit --repair required') from error
            existing = None
        if existing is not None:
            try:
                verify(existing, entry)
                return False
            except SyncError:
                if not repair:
                    raise SyncError(f'Cache changed during fetch; explicit --repair required: {entry["cache_path"]}')
        os.replace(temporary, destination)
        return True
    finally:
        if descriptor is not None:
            os.close(descriptor)
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def sync(root=ROOT, index=INDEX, *, check=False, repair=False, fetch=None):
    if check and repair:
        raise SyncError('--check is offline/read-only and cannot be combined with --repair')
    root = workspace(root)
    repository, commit, entries = load_index(root, index)
    pending, verified = [], 0
    # Preflight every existing entry before any network or writes. A later
    # drifted cache cannot cause an earlier missing entry to be fetched first.
    for entry in entries:
        try:
            data = cached_bytes(root, entry)
        except CacheTooLarge as error:
            if check or not repair:
                raise SyncError(f'{error}; explicit --repair required to replace cache bytes') from error
            pending.append((entry, True))
            continue
        if data is None:
            if check:
                raise SyncError(f'Missing pinned source cache: {entry["cache_path"]}; run sync-api-sources.py first')
            pending.append((entry, False))
            continue
        try:
            verify(data, entry)
            verified += 1
        except SyncError as error:
            if check or not repair:
                raise SyncError(f'{error}; explicit --repair required to replace cache bytes') from error
            pending.append((entry, True))
    fetched, repaired = 0, 0
    for entry, drifted in pending:
        url = source_url(repository, commit, entry['path'])
        try:
            data = (fetch or fetch_bytes)(url)
            if publish(root, entry, data, repair):
                fetched += 1
                repaired += drifted
            else:
                verified += 1
        except OSError as error:
            raise SyncError(f'Cannot publish pinned cache {entry["cache_path"]}: {error}') from error
    return {'sources': len(entries), 'verified': verified, 'fetched': fetched, 'repaired': repaired}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT, help='workspace root (default: repository containing this script)')
    parser.add_argument('--index', default=INDEX, help='workspace-relative pinned source index')
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--check', action='store_true', help='verify all cached bytes offline, with zero writes')
    mode.add_argument('--repair', action='store_true', help='explicitly replace drifted entries after verifying downloads')
    args = parser.parse_args(argv)
    try:
        result = sync(args.root, args.index, check=args.check, repair=args.repair)
    except (SyncError, OSError) as error:
        print(f'Pinned API source sync failed: {error}', file=sys.stderr)
        return 1
    print(f'Pinned API sources: {result["sources"]} entries; {result["verified"]} verified, {result["fetched"]} fetched ({result["repaired"]} repaired)')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())

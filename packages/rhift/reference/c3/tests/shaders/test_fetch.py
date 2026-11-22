"""rhift_shaders fetch + verify-tools: untrusted-archive rules (RQ-13 S1). No network unless opted in.

Run: python -I -m unittest discover -s tests/shaders
Each mitigation in the S1 security review (rq13-shader-tool.md, Implementation notes S1) names its test here.
"""
from __future__ import annotations

import contextlib
import email.message
import hashlib
import io
import json
import os
import shutil
import socket
import stat
import struct
import subprocess
import sys
import tempfile
import threading
import time
import unittest
import unittest.mock
import urllib.request
import urllib.response
import warnings
import zipfile
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'shaders'))

from rhift_shaders import ToolchainError  # noqa: E402
from rhift_shaders import fetch  # noqa: E402
from rhift_shaders import toolchain as tc  # noqa: E402

CLI = ROOT / 'tools' / 'shaders' / 'rhift-shaders.py'
BIN = b'MZ fake pinned binary'
DLL = b'MZ fake pinned dll'
FILES = {'bin/tool.exe': hashlib.sha256(BIN).hexdigest(), 'bin/x64/lib.dll': hashlib.sha256(DLL).hexdigest()}
GOOD = [('bin/tool.exe', BIN), ('bin\\x64\\lib.dll', DLL), ('LICENSE', b'license'),
        ('third-party/a.txt', b'notice'), ('docs/unlisted.md', b'ignored'), ('bin/other.dll', b'ignored')]
# Notice-set digest of GOOD (sorted "<path>\0<sha256>\n" lines), spelled out independently of the code under test.
NOTICES_SHA256 = hashlib.sha256(
    f'LICENSE\0{hashlib.sha256(b"license").hexdigest()}\n'
    f'third-party/a.txt\0{hashlib.sha256(b"notice").hexdigest()}\n'.encode()).hexdigest()


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def pin(**over) -> dict:
    value = {'version': 'v1', 'url': 'https://invalid.example/x.zip', 'sha256': '0' * 64, 'size': 1,
             'files': dict(FILES), 'notices': ['LICENSE', 'third-party/'], 'notices_sha256': NOTICES_SHA256}
    value.update(over)
    return value


def make_zip(path: Path, entries, method=zipfile.ZIP_STORED) -> Path:
    with warnings.catch_warnings(), zipfile.ZipFile(path, 'w', method) as zf:
        warnings.simplefilter('ignore')  # zipfile warns on duplicate names; some tests want them
        for name, data in entries:
            if isinstance(name, str):
                info = zipfile.ZipInfo(name)
                info.filename = name  # keep backslashes (ZipInfo rewrites os.sep on Windows)
                info.compress_type = method
                name = info
            zf.writestr(name, data)
    return path


class Base(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.dir = Path(self.temp.name)
        self.staging = self.dir / 'staging'
        self.staging.mkdir()
        self.root = self.dir / 'root'
        self.root.mkdir()
        self.log = contextlib.redirect_stderr(io.StringIO())
        self.log.__enter__()

    def tearDown(self):
        self.log.__exit__(None, None, None)
        self.temp.cleanup()

    def extract(self, entries, dep=None):
        archive = make_zip(self.dir / 'a.zip', entries)
        return fetch.extract('t', dep or pin(), archive, self.staging)

    def pinned_archive(self, entries=GOOD, name='good.zip'):
        archive = make_zip(self.dir / name, entries)
        data = archive.read_bytes()
        return archive, pin(size=len(data), sha256=sha(data))

    def install(self, entries=GOOD):
        archive, dep = self.pinned_archive(entries)
        tool = fetch.fetch(self.root, 't', dep, archive)
        return archive, dep, tool

    @contextlib.contextmanager
    def capped(self, **caps):
        old = {k: getattr(fetch, k) for k in caps}
        for k, v in caps.items():
            setattr(fetch, k, v)
        try:
            yield
        finally:
            for k, v in old.items():
                setattr(fetch, k, v)


class ArchiveChecks(Base):
    """M2-M4: download stream, size and sha256 checked before the archive is parsed."""

    def test_wrong_size_rejected_before_extract(self):
        archive, dep = self.pinned_archive()
        fetch.verify_archive('t', dep, archive)
        with self.assertRaisesRegex(fetch.FetchError, 'bytes, pin says'):
            fetch.verify_archive('t', dict(dep, size=dep['size'] + 1), archive)
        with self.assertRaisesRegex(fetch.FetchError, 'bytes, pin says'):
            fetch.fetch(self.root, 't', dict(dep, size=dep['size'] - 1), archive)
        self.assertFalse(tc.install_dir(self.root, 't', dep).exists())

    def test_tampered_archive_rejected(self):
        archive, dep = self.pinned_archive()
        data = bytearray(archive.read_bytes())
        data[len(data) // 2] ^= 0x01
        tampered = self.dir / 'tampered.zip'
        tampered.write_bytes(bytes(data))
        with self.assertRaisesRegex(fetch.FetchError, 'sha256 .* does not match'):
            fetch.fetch(self.root, 't', dep, tampered)
        dest = tc.install_dir(self.root, 't', dep)
        self.assertFalse(dest.exists())
        self.assertFalse(dest.with_name(dest.name + '.new').exists())

    def test_zip_parser_reads_the_verified_handle_not_the_path(self):
        """Archive opened once: the zip parser gets the very handle verify_handle hashed (no re-open by path)."""
        archive, dep = self.pinned_archive()
        verified, parsed = [], []
        real_verify, real_zipfile = fetch.verify_handle, zipfile.ZipFile

        def spy_verify(name, pinned, handle):
            real_verify(name, pinned, handle)
            verified.append(handle)

        def spy_zipfile(file, *args, **kwargs):
            parsed.append(file)
            return real_zipfile(file, *args, **kwargs)

        with unittest.mock.patch.object(fetch, 'verify_handle', spy_verify), \
                unittest.mock.patch.object(fetch.zipfile, 'ZipFile', spy_zipfile):
            fetch.fetch(self.root, 't', dep, archive)
        self.assertEqual(len(verified), 1)
        self.assertEqual(len(parsed), 1)
        self.assertIs(parsed[0], verified[0])
        self.assertNotIsInstance(parsed[0], (str, os.PathLike))

    def test_download_stream_longer_than_pin_rejected(self):
        with self.patched_urlopen(b'x' * 11), self.assertRaisesRegex(fetch.FetchError, 'more than the pinned 10'):
            fetch.download('https://invalid.example/a.zip', self.dir / 'long.part', 10)

    def test_download_stream_shorter_than_pin_rejected(self):
        with self.patched_urlopen(b'x' * 9), self.assertRaisesRegex(fetch.FetchError, '9 bytes, pin says 10'):
            fetch.download('https://invalid.example/a.zip', self.dir / 'short.part', 10)

    def test_download_exact_pin_size_accepted(self):
        with self.patched_urlopen(b'x' * 10):
            fetch.download('https://invalid.example/a.zip', self.dir / 'ok.part', 10)
        self.assertEqual((self.dir / 'ok.part').read_bytes(), b'x' * 10)

    def test_download_requires_https_including_redirects(self):
        with self.assertRaisesRegex(fetch.FetchError, 'only https'):
            fetch.download('http://invalid.example/a.zip', self.dir / 'h.part', 10)
        with self.patched_urlopen(b'x' * 10, final='http://evil.example/a.zip'), \
                self.assertRaisesRegex(fetch.FetchError, 'redirected to non-https'):
            fetch.download('https://invalid.example/a.zip', self.dir / 'r.part', 10)

    def test_download_wall_clock_deadline(self):
        # H.1 D10: TIMEOUT_S bounds each socket op only; a server dripping a byte per op must still end. Fake clock:
        # +1 s per reading; a dripping response (1 byte per read / read1); deadline 5 s, pin 100 bytes.
        class Drip:
            url = None

            def __init__(self):
                self.left = 100

            def read(self, _n=-1):
                if not self.left:
                    return b''
                self.left -= 1
                return b'x'

            read1 = read

            def __enter__(self):
                return self

            def __exit__(self, *_):
                return False

        ticks = iter(range(10_000))
        saved = fetch._open, getattr(fetch, '_clock', None), getattr(fetch, 'DOWNLOAD_DEADLINE_S', None)
        fetch._open = lambda url: Drip()
        fetch._clock = lambda: float(next(ticks))
        fetch.DOWNLOAD_DEADLINE_S = 5
        try:
            with self.assertRaisesRegex(fetch.FetchError, 'deadline of 5 s passed'):
                fetch.download('https://invalid.example/a.zip', self.dir / 'slow.part', 100)
            fetch.DOWNLOAD_DEADLINE_S = 1000
            fetch.download('https://invalid.example/a.zip', self.dir / 'fast.part', 100)
            self.assertEqual((self.dir / 'fast.part').read_bytes(), b'x' * 100)
        finally:
            fetch._open, fetch._clock, fetch.DOWNLOAD_DEADLINE_S = saved

    def test_download_deadline_covers_a_stalled_open(self):
        # H.2c (R135): connect / TLS / headers happen inside open, before any body read checks the clock. A stub open
        # that stalls for 3 s (bounded, so old code ends by assertion instead of hanging) against a 0.3 s deadline
        # must be red near the deadline, and the response that arrives late must be closed, never leaked.
        release = threading.Event()
        closed = threading.Event()

        class Late(io.BytesIO):
            url = None

            def close(self):
                closed.set()
                super().close()

        def stalled_open(url):
            release.wait(3)
            return Late(b'x' * 10)

        start = time.monotonic()
        with self.capped(_open=stalled_open, DOWNLOAD_DEADLINE_S=0.3), \
                self.assertRaisesRegex(fetch.FetchError, r'deadline of 0\.3 s passed while opening'):
            fetch.download('https://invalid.example/a.zip', self.dir / 'stall.part', 10)
        self.assertLess(time.monotonic() - start, 2.0)
        self.assertFalse((self.dir / 'stall.part').exists())
        release.set()
        self.assertTrue(closed.wait(5), 'late response not closed')

    def test_download_open_error_propagates(self):
        def failing_open(url):
            raise fetch.FetchError(f'{url}: plain http refused')

        with self.capped(_open=failing_open), self.assertRaisesRegex(fetch.FetchError, 'plain http refused'):
            fetch.download('https://invalid.example/a.zip', self.dir / 'err.part', 10)

    @contextlib.contextmanager
    def patched_urlopen(self, payload: bytes, final: str | None = None):
        class Response(io.BytesIO):
            url = final

        old = fetch._open
        fetch._open = lambda url: Response(payload)
        try:
            yield
        finally:
            fetch._open = old

    def test_redirect_hop_to_http_refused_before_follow(self):
        # Fake https server: first hop 302 -> http (plaintext), which must never be requested.
        requested = []

        class FakeHttps(urllib.request.HTTPSHandler):
            def https_open(self, req):
                requested.append(req.full_url)
                headers = email.message.Message()
                headers['Location'] = 'http://mirror.example/a.zip'
                response = urllib.response.addinfourl(io.BytesIO(b''), headers, req.full_url, 302)
                response.msg = 'Found'
                return response

        opener = fetch.build_opener(FakeHttps)
        with self.assertRaisesRegex(fetch.FetchError, 'redirect to non-https http://mirror.example'):
            opener.open('https://invalid.example/a.zip', timeout=5)
        self.assertEqual(requested, ['https://invalid.example/a.zip'])

    def test_https_to_https_redirect_followed(self):
        requested = []

        class FakeHttps(urllib.request.HTTPSHandler):
            def https_open(self, req):
                requested.append(req.full_url)
                headers = email.message.Message()
                code = 200
                if len(requested) == 1:
                    headers['Location'] = 'https://mirror.example/a.zip'
                    code = 302
                response = urllib.response.addinfourl(io.BytesIO(b'ok'), headers, req.full_url, code)
                response.msg = 'OK'
                return response

        with fetch.build_opener(FakeHttps).open('https://invalid.example/a.zip', timeout=5) as response:
            self.assertEqual(response.read(), b'ok')
        self.assertEqual(requested, ['https://invalid.example/a.zip', 'https://mirror.example/a.zip'])

    def test_opener_has_no_plain_http(self):
        with self.assertRaisesRegex(fetch.FetchError, 'plain http refused'):
            fetch.build_opener().open('http://127.0.0.1:9/a.zip', timeout=5)

    def test_symlinked_archive_override_rejected(self):
        archive, dep = self.pinned_archive()
        link = self.dir / 'link.zip'
        try:
            os.symlink(archive, link)
        except OSError as error:
            self.skipTest(f'cannot create symlinks here: {error}')
        with self.assertRaisesRegex(fetch.FetchError, 'not a plain file'):
            fetch.fetch(self.root, 't', dep, link)
        self.assertFalse(tc.install_dir(self.root, 't', dep).exists())


class EntryNames(Base):
    """M5-M7: every entry name validated, even entries that are never extracted."""

    BAD = {
        'parent': '../evil.dll', 'nested parent': 'a/../../evil', 'trailing parent': 'docs/..',
        'absolute': '/abs.dll', 'backslash absolute': '\\abs.dll', 'drive': 'C:/x.dll',
        'drive relative': 'c:evil', 'unc': '//server/share/x', 'alternate data stream': 'LICENSE:evil.dll',
        'empty segment': 'a//b', 'dot segment': './x', 'nul': 'a\0b', 'control char': 'a\nb',
        'device': 'docs/CON', 'device with ext': 'third-party/nul.txt', 'trailing dot': 'bin/tool.exe.',
        'trailing space': 'bin/tool.exe ', 'conin': 'docs/CONIN$', 'conout': 'docs/conout$.txt',
        'superscript com': 'docs/COM\u00b9', 'superscript lpt': 'docs/lpt\u00b2.txt', 'device space': 'docs/aux .txt',
        'too long': 'a/' * 600 + 'x', 'empty': '',
    }

    def test_each_unsafe_name_rejected(self):
        for label, bad in self.BAD.items():
            with self.subTest(label), self.assertRaises(ToolchainError):
                tc.normalize_entry(bad)

    def test_unsafe_name_in_unextracted_entry_rejects_archive(self):
        for bad in ('docs/../../escape.txt', 'C:/Windows/evil.dll', 'docs/aux.txt'):
            with self.subTest(bad), self.assertRaisesRegex(ToolchainError, 'unsafe archive entry'):
                self.extract(GOOD + [(bad, b'x')])
        self.assertEqual(list(self.staging.iterdir()), [])

    def test_symlink_entry_rejected(self):
        info = zipfile.ZipInfo('docs/link')
        info.create_system = 3
        info.external_attr = (stat.S_IFLNK | 0o777) << 16
        with self.assertRaisesRegex(fetch.FetchError, 'symlink'):
            self.extract(GOOD + [(info, b'C:/Windows/System32')])

    def test_exact_duplicate_rejected(self):
        archive = make_zip(self.dir / 'dup.zip', GOOD + [('bin/tool.exe', BIN)])
        with self.assertRaisesRegex(fetch.FetchError, 'duplicate entry bin/tool.exe'):
            fetch.extract('t', pin(), archive, self.staging)

    def test_case_duplicate_rejected(self):
        with self.assertRaisesRegex(fetch.FetchError, 'duplicate entry BIN/TOOL.EXE'):
            self.extract(GOOD + [('BIN/TOOL.EXE', BIN)])

    def test_slash_normalized_duplicate_rejected(self):
        with self.assertRaisesRegex(fetch.FetchError, 'duplicate entry'):
            self.extract(GOOD + [('bin\\tool.exe', BIN)])

    def test_file_vs_dir_clash_rejected(self):
        with self.assertRaisesRegex(fetch.FetchError, 'duplicate entry'):
            self.extract(GOOD + [('LICENSE/', b'')])
        with self.assertRaisesRegex(fetch.FetchError, 'parent is a file'):
            self.extract(GOOD + [('LICENSE/inner.txt', b'x')])


class Extraction(Base):
    """M8-M11: allowlist extraction, per-file hash, size caps, corrupt data."""

    def test_junction_at_licenses_refused_before_mkdir(self):
        if os.name != 'nt':
            self.skipTest('junctions are Windows only')
        target = self.dir / 'elsewhere-licenses'
        target.mkdir()
        link = self.staging / tc.LICENSES
        result = subprocess.run(['cmd', '/c', 'mklink', '/J', str(link), str(target)], capture_output=True)
        if result.returncode:
            self.skipTest(f'mklink /J failed: {result.stderr!r}')
        self.addCleanup(lambda: os.path.lexists(link) and os.rmdir(link))
        with self.assertRaisesRegex(fetch.FetchError, 'link / junction'):
            self.extract(GOOD)
        self.assertEqual(list(target.iterdir()), [])  # no licenses/<name>/ created behind it

    def test_happy_path_allowlist_only(self):
        written = self.extract(GOOD)
        files = sorted(p.relative_to(self.staging).as_posix() for p in self.staging.rglob('*') if p.is_file())
        self.assertEqual(files, ['lib.dll', 'licenses/t/LICENSE', 'licenses/t/third-party/a.txt', 'tool.exe'])
        self.assertEqual(sorted(written), files)
        self.assertEqual(written['tool.exe'], FILES['bin/tool.exe'])

    def test_tampered_binary_rejected(self):
        entries = [(n, b'MZ tampered' if n == 'bin/tool.exe' else d) for n, d in GOOD]
        with self.assertRaisesRegex(fetch.FetchError, 'bin/tool.exe sha256'):
            self.extract(entries)

    def test_notice_set_differs_from_pin_rejected(self):
        changed = [(n, b'other license' if n == 'LICENSE' else d) for n, d in GOOD]
        extra = GOOD + [('third-party/b.dll', b'MZ')]
        for label, entries in (('changed', changed), ('extra', extra)):
            shutil.rmtree(self.staging)
            self.staging.mkdir()
            with self.subTest(label), self.assertRaisesRegex(fetch.FetchError, 'notices_sha256'):
                self.extract(entries)

    def test_missing_binary_rejected(self):
        with self.assertRaisesRegex(fetch.FetchError, 'lacks pinned'):
            self.extract([e for e in GOOD if e[0] != 'bin\\x64\\lib.dll'])

    def test_oversized_binary_rejected(self):
        with self.capped(MAX_BIN_BYTES=len(BIN) - 1), self.assertRaisesRegex(fetch.FetchError, 'oversized'):
            self.extract(GOOD)

    def test_oversized_notice_rejected(self):
        with self.capped(MAX_NOTICE_BYTES=4), self.assertRaisesRegex(fetch.FetchError, 'oversized'):
            self.extract(GOOD)

    def test_notice_total_capped(self):
        # 'license' (7) + 'notice' (6) = 13 bytes > 12
        with self.capped(MAX_NOTICE_TOTAL=12), self.assertRaisesRegex(fetch.FetchError, 'notices exceed 12'):
            self.extract(GOOD)
        shutil.rmtree(self.staging)
        self.staging.mkdir()
        with self.capped(MAX_NOTICE_TOTAL=13):
            self.extract(GOOD)

    def test_entry_count_capped(self):
        with self.capped(MAX_ENTRIES=3), self.assertRaisesRegex(fetch.FetchError, 'entries'):
            self.extract(GOOD)

    def test_stream_longer_than_declared_size_capped(self):
        # A lying header size must still be caught while streaming.
        with self.assertRaisesRegex(fetch.FetchError, 'exceeds 4 bytes'):
            fetch.copy_bounded(io.BytesIO(b'12345'), self.dir / 'lying', 4)

    def test_corrupt_archive_data_is_fetch_error(self):
        pins = pin(files={'bin/tool.exe': sha(BIN * 64), 'bin/x64/lib.dll': sha(DLL * 64)})
        entries = [('bin/tool.exe', BIN * 64), ('bin/x64/lib.dll', DLL * 64)]
        archive = make_zip(self.dir / 'corrupt.zip', entries, zipfile.ZIP_DEFLATED)
        with zipfile.ZipFile(archive) as zf:
            info = zf.getinfo('bin/tool.exe')
        data = bytearray(archive.read_bytes())
        name_len, extra_len = struct.unpack_from('<HH', data, info.header_offset + 26)
        # Deflate block header 0b111 (final, reserved type 3) -> zlib.error from the inflater itself.
        data[info.header_offset + 30 + name_len + extra_len] = 0x07
        archive.write_bytes(bytes(data))
        with self.assertRaises(fetch.FetchError) as ctx:
            fetch.extract('t', pins, archive, self.staging)
        self.assertIsInstance(ctx.exception.__cause__, zlib.error)
        (self.dir / 'garbage.zip').write_bytes(b'PK\x03\x04 not a zip')
        with self.assertRaisesRegex(fetch.FetchError, 'corrupt archive'):
            fetch.extract('t', pins, self.dir / 'garbage.zip', self.staging)

    def test_local_header_name_mismatch_rejected(self):
        # Central directory says one name, the local header another (classic smuggling trick).
        archive = make_zip(self.dir / 'mismatch.zip', GOOD)
        data = bytearray(archive.read_bytes())
        first = data.index(b'bin/tool.exe')  # local header copy comes first
        data[first:first + 3] = b'xyz'
        archive.write_bytes(bytes(data))
        with self.assertRaisesRegex(fetch.FetchError, 'corrupt archive'):
            fetch.extract('t', pin(), archive, self.staging)


class Install(Base):
    """M1 + M12: own empty download dir, staging renamed last, failure leaves the old dir untouched."""

    def test_fetch_with_local_archive_installs_atomically(self):
        _, dep, tool = self.install()
        self.assertEqual(sorted(p.name for p in tool.dir.iterdir()), ['lib.dll', 'licenses', 'pins.json', 'tool.exe'])
        self.assertEqual(tool.path('tool.exe'), tool.dir / 'tool.exe')
        self.assertFalse(tool.dir.with_name(tool.dir.name + '.new').exists())
        self.assertEqual(tc.verify_tool(self.root, 't', dep).files, tool.files)

    def test_failed_install_keeps_previous_dest(self):
        archive, dep, tool = self.install()
        before = {p.relative_to(tool.dir).as_posix(): p.read_bytes() for p in tool.dir.rglob('*') if p.is_file()}
        (tool.dir / 'planted.dll').write_bytes(b'x')  # forces a reinstall attempt
        bad_entries = [(n, b'MZ tampered' if n == 'bin/tool.exe' else d) for n, d in GOOD]
        bad_archive, bad_dep = self.pinned_archive(bad_entries, 'bad.zip')
        with self.assertRaisesRegex(fetch.FetchError, 'sha256'):
            fetch.fetch(self.root, 't', dict(dep, size=bad_dep['size'], sha256=bad_dep['sha256']), bad_archive)
        self.assertFalse(tool.dir.with_name(tool.dir.name + '.new').exists())
        (tool.dir / 'planted.dll').unlink()
        after = {p.relative_to(tool.dir).as_posix(): p.read_bytes() for p in tool.dir.rglob('*') if p.is_file()}
        self.assertEqual(after, before)

    def contents(self, folder: Path) -> dict:
        return {p.relative_to(folder).as_posix(): p.read_bytes() for p in folder.rglob('*') if p.is_file()}

    def test_swap_fails_on_open_file_keeps_dest(self):
        if os.name != 'nt':
            self.skipTest('open files block a dir rename only on Windows')
        archive, dep, tool = self.install()
        (tool.dir / 'planted.dll').write_bytes(b'x')  # forces a reinstall
        before = self.contents(tool.dir)
        with (tool.dir / 'tool.exe').open('rb'):  # first rename point: dest -> .old fails
            with self.assertRaisesRegex(fetch.FetchError, 'install swap failed'):
                fetch.fetch(self.root, 't', dep, archive)
        self.assertEqual(self.contents(tool.dir), before)
        self.assertFalse(tool.dir.with_name(tool.dir.name + '.new').exists())
        self.assertFalse(tool.dir.with_name(tool.dir.name + '.old').exists())

    def test_swap_fails_on_staging_rename_restores_dest(self):
        archive, dep, tool = self.install()
        (tool.dir / 'planted.dll').write_bytes(b'x')
        before = self.contents(tool.dir)
        real_rename = Path.rename

        def failing_rename(self_path, target):
            if self_path.name.endswith('.new'):  # second rename point: staging -> dest
                raise PermissionError('simulated')
            return real_rename(self_path, target)

        Path.rename = failing_rename
        try:
            with self.assertRaisesRegex(fetch.FetchError, 'install swap failed'):
                fetch.fetch(self.root, 't', dep, archive)
        finally:
            Path.rename = real_rename
        self.assertEqual(self.contents(tool.dir), before)
        self.assertFalse(tool.dir.with_name(tool.dir.name + '.new').exists())
        self.assertFalse(tool.dir.with_name(tool.dir.name + '.old').exists())

    def junction(self, link: Path) -> Path:
        if os.name != 'nt':
            self.skipTest('junctions are Windows only')
        target = self.dir / f'target-{link.name}'
        target.mkdir()
        (target / 'keep.txt').write_bytes(b'keep')
        link.parent.mkdir(parents=True, exist_ok=True)
        result = subprocess.run(['cmd', '/c', 'mklink', '/J', str(link), str(target)], capture_output=True)
        if result.returncode:
            self.skipTest(f'mklink /J failed: {result.stderr!r}')
        self.addCleanup(lambda: os.path.lexists(link) and os.rmdir(link))
        return target

    def test_junction_at_staging_old_or_downloads_never_followed(self):
        archive, dep = self.pinned_archive()
        dest = tc.install_dir(self.root, 't', dep)
        for label, link, override in (('staging', dest.with_name(dest.name + '.new'), archive),
                                      ('old', dest.with_name(dest.name + '.old'), archive),
                                      ('downloads', fetch.download_dir(self.root, 't', dep), None)):
            with self.subTest(label):
                target = self.junction(link)
                with self.assertRaisesRegex(fetch.FetchError, 'link / junction'):
                    fetch.fetch(self.root, 't', dep, override)
                self.assertEqual((target / 'keep.txt').read_bytes(), b'keep')
                self.assertFalse(dest.exists())
                os.rmdir(link)

    # Paths (under root) a link-following fetch would create into or delete; planted behind each parent junction.
    KEEP = ('.local/toolchain/t-v1/keep.txt', '.local/toolchain/t-v1.new/keep.txt',
            '.local/toolchain/t-v1.old/keep.txt', '.local/toolchain/downloads/t-v1/keep.txt')
    PARENTS = ('.local', '.local/toolchain', '.local/toolchain/downloads')

    def parent_junction(self, root: Path, rel: str, label: str) -> Path:
        """Junction root/rel -> a fresh dir outside root; returns that dir."""
        if os.name != 'nt':
            self.skipTest('junctions are Windows only')
        link, target = root / rel, self.dir / f'elsewhere-{label}'
        target.mkdir()
        link.parent.mkdir(parents=True, exist_ok=True)
        result = subprocess.run(['cmd', '/c', 'mklink', '/J', str(link), str(target)], capture_output=True)
        if result.returncode:
            self.skipTest(f'mklink /J failed: {result.stderr!r}')
        self.addCleanup(lambda: os.path.lexists(link) and os.rmdir(link))
        return target

    def behind(self, rel: str, link_rel: str, target: Path) -> Path | None:
        return target / rel[len(link_rel) + 1:] if rel.startswith(link_rel + '/') else None

    def test_junction_at_any_parent_never_followed_by_fetch(self):
        archive, dep = self.pinned_archive()
        for index, link_rel in enumerate(self.PARENTS):
            with self.subTest(link_rel):
                root = self.dir / f'root-fetch-{index}'
                root.mkdir()
                target = self.parent_junction(root, link_rel, f'fetch-{index}')
                planted = {}
                for rel in self.KEEP:
                    path = self.behind(rel, link_rel, target)
                    if path is not None:
                        path.parent.mkdir(parents=True, exist_ok=True)
                        path.write_bytes(f'keep {rel}'.encode())
                        planted[path] = path.read_bytes()
                self.assertTrue(planted)
                before = self.contents(target)
                override = None if link_rel.endswith('downloads') else archive
                with unittest.mock.patch.object(fetch, 'download', side_effect=AssertionError('no download')), \
                        self.assertRaisesRegex(fetch.FetchError, 'link / junction'):
                    fetch.fetch(root, 't', dep, override)
                for path, data in planted.items():
                    self.assertEqual(path.read_bytes(), data)
                self.assertEqual(self.contents(target), before)  # nothing created behind the junction
                with self.assertRaisesRegex(ToolchainError, 'link / junction'):
                    tc.verify_tool(root, 't', dep)

    def test_valid_tool_behind_parent_junction_is_red(self):
        _, dep, tool = self.install()
        for index, link_rel in enumerate(self.PARENTS):
            with self.subTest(link_rel):
                root = self.dir / f'root-verify-{index}'
                root.mkdir()
                target = self.parent_junction(root, link_rel, f'verify-{index}')
                rel = '.local/toolchain/t-v1'
                shutil.copytree(tool.dir, self.behind(rel, link_rel, target) or root / rel)
                self.assertEqual(tc.verify_tool_dir('t', dep, tc.install_dir(root, 't', dep)).files, tool.files)
                before = self.contents(target)
                with self.assertRaisesRegex(ToolchainError, 'link / junction'):
                    tc.verify_tool(root, 't', dep)
                with self.assertRaisesRegex(fetch.FetchError, 'link / junction'):
                    fetch.fetch(root, 't', dict(dep, sha256='1' * 64), None)
                self.assertEqual(self.contents(target), before)

    # Mid-fetch parent swaps: a local writer replaces .local or .local/toolchain with a junction to `elsewhere`
    # between fetch's own checks. Every later create / rmtree / rename must re-check and leave elsewhere intact.
    SWAP_AT = ('.local', '.local/toolchain')

    def relink(self, root: Path, rel: str, target: Path) -> None:
        """Move root/rel aside and put a junction to target in its place."""
        link = root / rel
        os.rename(link, root / (rel + '.moved'))
        result = subprocess.run(['cmd', '/c', 'mklink', '/J', str(link), str(target)], capture_output=True)
        if result.returncode:
            self.skipTest(f'mklink /J failed: {result.stderr!r}')
        self.addCleanup(lambda: os.path.lexists(link) and os.rmdir(link))

    def swap_case(self, index: int, where: str, keep: tuple[str, ...], preinstall: bool):
        """Fresh root (+ installed tool forced to reinstall) and elsewhere/ holding keep files (paths under root)."""
        if os.name != 'nt':
            self.skipTest('junctions are Windows only')
        archive, dep = self.pinned_archive(name=f'swap-{index}.zip')
        root = self.dir / f'root-swap-{index}'
        root.mkdir()
        if preinstall:
            tool = fetch.fetch(root, 't', dep, archive)
            (tool.dir / tc.STAMP).write_bytes(b'{}')  # stamp red -> fetch reinstalls
        else:
            (root / '.local' / 'toolchain').mkdir(parents=True)
        elsewhere = self.dir / f'elsewhere-swap-{index}'
        elsewhere.mkdir()
        for rel in keep:
            path = self.behind(rel, where, elsewhere)
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(f'keep {rel}'.encode())
        return root, archive, dep, elsewhere

    def test_parent_swapped_mid_extract_then_failure_never_deletes_through_it(self):
        keep = ('.local/toolchain/t-v1.new/keep.txt', '.local/toolchain/t-v1.old/keep.txt')
        for index, where in enumerate(self.SWAP_AT):
            with self.subTest(where):
                root, archive, dep, elsewhere = self.swap_case(index, where, keep, preinstall=False)
                before = self.contents(elsewhere)
                real_extract = fetch.extract

                def bad_extract(name, pinned, handle, staging, _root=root, _where=where, _el=elsewhere):
                    real_extract(name, pinned, handle, staging)
                    self.relink(_root, _where, _el)
                    raise RuntimeError('boom')

                with unittest.mock.patch.object(fetch, 'extract', bad_extract), \
                        self.assertRaisesRegex(RuntimeError, '^boom$'):  # original error, not masked
                    fetch.fetch(root, 't', dep, archive)
                self.assertEqual(self.contents(elsewhere), before)

    def test_parent_swapped_mid_swap_never_renames_or_deletes_through_it(self):
        keep = ('.local/toolchain/t-v1.new/keep.txt', '.local/toolchain/t-v1.old/keep.txt')
        for index, where in enumerate(self.SWAP_AT):
            with self.subTest(where):
                root, archive, dep, elsewhere = self.swap_case(10 + index, where, keep, preinstall=True)
                before = self.contents(elsewhere)
                real_rename, calls = Path.rename, []

                def rename(self_path, target, _root=root, _where=where, _el=elsewhere):
                    calls.append(self_path.name)
                    if self_path.name.endswith('.new'):  # second rename point: staging -> dest
                        self.relink(_root, _where, _el)
                        raise PermissionError('simulated')
                    return real_rename(self_path, target)

                with unittest.mock.patch.object(Path, 'rename', rename), \
                        self.assertRaisesRegex(fetch.FetchError, 'install swap failed'):
                    fetch.fetch(root, 't', dep, archive)
                self.assertEqual(calls, ['t-v1', 't-v1.new'])  # dest parked, then the staging rename failed
                self.assertEqual(self.contents(elsewhere), before)  # no .old -> dest restore, no .new rmtree

    def test_parent_swapped_after_extract_never_written_through(self):
        keep = ('.local/toolchain/t-v1/keep.txt', '.local/toolchain/t-v1.new/keep.txt',
                '.local/toolchain/t-v1.old/keep.txt')
        for hook in ('extract', 'verify_tool_dir'):  # just before the stamp write / just before the swap
            for index, where in enumerate(self.SWAP_AT):
                for preinstall in (False, True):
                    with self.subTest(hook=hook, where=where, preinstall=preinstall):
                        case = 20 + 4 * (hook == 'verify_tool_dir') + 2 * index + preinstall
                        root, archive, dep, elsewhere = self.swap_case(case, where, (), preinstall)
                        owner = fetch if hook == 'extract' else tc
                        real, state = getattr(owner, hook), {}

                        def hooked(*args, _real=real, _root=root, _where=where, _el=elsewhere, _state=state):
                            result = _real(*args)
                            staging = args[3] if len(args) == 4 else args[2]
                            if staging.name.endswith('.new') and not _state:
                                moved = _root / (_where + '.moved')
                                self.relink(_root, _where, _el)
                                shutil.copytree(moved, _el, dirs_exist_ok=True, symlinks=True)  # mirrored tree
                                for rel in keep:
                                    path = self.behind(rel, _where, _el)
                                    path.parent.mkdir(parents=True, exist_ok=True)
                                    path.write_bytes(f'keep {rel}'.encode())
                                _state['before'] = self.contents(_el)
                            return result

                        with unittest.mock.patch.object(owner, hook, hooked), \
                                self.assertRaisesRegex(fetch.FetchError, 'link / junction'):
                            fetch.fetch(root, 't', dep, archive)
                        self.assertEqual(self.contents(elsewhere), state['before'])

    def test_stamp_never_overwrites_a_planted_file(self):
        archive, dep = self.pinned_archive()
        real_extract = fetch.extract

        def planting_extract(name, pinned, handle, staging):
            written = real_extract(name, pinned, handle, staging)
            (staging / tc.STAMP).write_bytes(b'planted')
            return written

        with unittest.mock.patch.object(fetch, 'extract', planting_extract), \
                self.assertRaisesRegex(fetch.FetchError, 'refusing to overwrite'):
            fetch.fetch(self.root, 't', dep, archive)
        dest = tc.install_dir(self.root, 't', dep)
        self.assertFalse(dest.exists())
        self.assertFalse(dest.with_name(dest.name + '.new').exists())

    def test_installed_tool_with_junction_at_staging_or_old_is_red(self):
        for index, leaf in enumerate(('t-v1.new', 't-v1.old')):
            with self.subTest(leaf):
                root = self.dir / f'root-leaf-{index}'
                root.mkdir()
                archive, dep = self.pinned_archive(name=f'leaf-{index}.zip')
                fetch.fetch(root, 't', dep, archive)
                tc.verify_tool(root, 't', dep)
                self.parent_junction(root, f'.local/toolchain/{leaf}', f'leaf-{index}')
                with self.assertRaisesRegex(ToolchainError, 'link / junction'):
                    tc.verify_tool(root, 't', dep)

    def test_require_plain_refuses_paths_outside_root(self):
        for path in (self.dir / 'other', self.root / '..' / 'other'):
            with self.subTest(str(path)), self.assertRaisesRegex(ToolchainError, 'not under|not a plain path'):
                tc.require_plain(self.root, path)
        self.parent_junction(self.root, '.local', 'resolve')
        with unittest.mock.patch.object(tc, 'is_link', return_value=False),                 self.assertRaisesRegex(ToolchainError, 'resolves outside'):  # link check missed it: resolve backstop
            tc.require_plain(self.root, self.root / '.local' / 'toolchain')

    def test_cached_bad_archive_refetched_into_empty_dir(self):
        archive, dep = self.pinned_archive()
        good_bytes = archive.read_bytes()
        folder = fetch.download_dir(self.root, 't', dep)
        folder.mkdir(parents=True)
        (folder / 't.zip').write_bytes(b'tampered cache' + good_bytes[14:])
        (folder / 'stray.dll').write_bytes(b'planted')
        calls = []

        def fake_download(url, target, size):
            calls.append(target.name)
            self.assertEqual(sorted(p.name for p in target.parent.iterdir()), [])  # own empty dir
            target.write_bytes(good_bytes)

        old = fetch.download
        fetch.download = fake_download
        try:
            tool = fetch.fetch(self.root, 't', dep, None)
            self.assertEqual(calls, ['t.zip.part'])
            self.assertEqual(sorted(p.name for p in folder.iterdir()), ['t.zip'])
            # Valid sole cached archive -> reused, no second download.
            shutil.rmtree(tool.dir)
            fetch.fetch(self.root, 't', dep, None)
            self.assertEqual(calls, ['t.zip.part'])
        finally:
            fetch.download = old

    def test_valid_cache_with_stray_file_is_wiped(self):
        archive, dep = self.pinned_archive()
        folder = fetch.download_dir(self.root, 't', dep)
        folder.mkdir(parents=True)
        shutil.copy(archive, folder / 't.zip')
        (folder / 'version.dll').write_bytes(b'planted')
        calls = []
        old = fetch.download
        fetch.download = lambda url, target, size: (calls.append(1), shutil.copy(archive, target))
        try:
            fetch.fetch(self.root, 't', dep, None)
        finally:
            fetch.download = old
        self.assertEqual(calls, [1])
        self.assertEqual(sorted(p.name for p in folder.iterdir()), ['t.zip'])

    def test_second_fetch_is_noop(self):
        archive, dep, tool = self.install()
        stamp = (tool.dir / tc.STAMP).stat().st_mtime_ns
        fetch.fetch(self.root, 't', dep, archive)
        self.assertEqual((tool.dir / tc.STAMP).stat().st_mtime_ns, stamp)

    def test_fetch_repairs_planted_dir(self):
        archive, dep, tool = self.install()
        (tool.dir / 'version.dll').write_bytes(b'planted')
        fetch.fetch(self.root, 't', dep, archive)
        self.assertFalse((tool.dir / 'version.dll').exists())
        tc.verify_tool(self.root, 't', dep)


class VerifyTools(Base):
    """M13: verify-tools is red (never self-heals) unless the dir holds exactly the pinned files."""

    def red(self, dep, pattern):
        with self.assertRaisesRegex(ToolchainError, pattern):
            tc.verify_tool(self.root, 't', dep)

    def test_not_fetched_is_red(self):
        self.red(pin(), 'not fetched')

    def test_planted_extra_file_is_red(self):
        _, dep, tool = self.install()
        (tool.dir / 'version.dll').write_bytes(b'planted')
        self.red(dep, r"extra \['version.dll'\]")

    def test_planted_file_in_licenses_is_red(self):
        _, dep, tool = self.install()
        (tool.dir / 'licenses' / 't' / 'evil.dll').write_bytes(b'planted')
        self.red(dep, 'extra')

    def test_planted_empty_dir_is_red(self):
        _, dep, tool = self.install()
        (tool.dir / 'plugins').mkdir()
        self.red(dep, 'unexpected dirs')

    def test_missing_file_is_red(self):
        _, dep, tool = self.install()
        (tool.dir / 'lib.dll').unlink()
        self.red(dep, r"missing \['lib.dll'\]")

    def test_binary_hash_mismatch_is_red(self):
        _, dep, tool = self.install()
        (tool.dir / 'tool.exe').write_bytes(b'MZ swapped')
        self.red(dep, 'tool.exe sha256')

    def test_notice_hash_mismatch_is_red(self):
        _, dep, tool = self.install()
        (tool.dir / 'licenses' / 't' / 'LICENSE').write_bytes(b'changed')
        self.red(dep, 'LICENSE sha256')

    def test_stamp_cannot_launder_a_swapped_binary(self):
        _, dep, tool = self.install()
        (tool.dir / 'tool.exe').write_bytes(b'MZ swapped')
        stamp = json.loads((tool.dir / tc.STAMP).read_text(encoding='utf-8'))
        stamp['files']['tool.exe'] = sha(b'MZ swapped')
        (tool.dir / tc.STAMP).write_text(json.dumps(stamp), encoding='utf-8')
        self.red(dep, 'dependencies.json sha256')

    def launder(self, tool, rel: str, data: bytes):
        """Plant a file AND add it to the stamp, as an attacker with write access to the dir would."""
        target = tool.dir / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        stamp = json.loads((tool.dir / tc.STAMP).read_text(encoding='utf-8'))
        stamp['files'][rel] = sha(data)
        (tool.dir / tc.STAMP).write_text(json.dumps(stamp), encoding='utf-8')

    def test_stamp_cannot_launder_a_root_file(self):
        _, dep, tool = self.install()
        self.launder(tool, 'version.dll', b'planted')
        self.red(dep, 'unexpected version.dll')

    def test_stamp_cannot_launder_a_notice_file(self):
        _, dep, tool = self.install()
        self.launder(tool, 'licenses/t/evil.dll', b'planted')
        self.red(dep, 'notices_sha256')

    def test_stamp_cannot_launder_a_changed_notice(self):
        _, dep, tool = self.install()
        self.launder(tool, 'licenses/t/LICENSE', b'changed')
        self.red(dep, 'notices_sha256')

    def test_stamp_for_other_pin_is_red(self):
        _, dep, _ = self.install()
        self.red(dict(dep, sha256='1' * 64), 'does not match the pin')

    def test_symlink_in_tool_dir_is_red(self):
        _, dep, tool = self.install()
        try:
            os.symlink(tool.dir / 'tool.exe', tool.dir / 'link.exe')
        except OSError as error:
            self.skipTest(f'cannot create symlinks here: {error}')
        self.red(dep, 'link / reparse point')

    def test_alternate_data_stream_is_red(self):
        if os.name != 'nt':
            self.skipTest('NTFS alternate data streams are Windows only')
        _, dep, tool = self.install()
        for label, carrier in (('file', 'tool.exe'), ('dir', 'licenses'), ('tool dir', '')):
            stream = f'{tool.dir / carrier if carrier else tool.dir}:evil.dll'
            with self.subTest(label):
                with open(stream, 'wb') as out:
                    out.write(b'MZ planted')
                self.red(dep, 'alternate data streams')
                os.remove(stream)
                tc.verify_tool(self.root, 't', dep)

    def test_junction_tool_dir_is_red(self):
        if os.name != 'nt':
            self.skipTest('junctions are Windows only')
        _, dep, tool = self.install()
        real = tool.dir.with_name('real')
        tool.dir.rename(real)
        result = subprocess.run(['cmd', '/c', 'mklink', '/J', str(tool.dir), str(real)], capture_output=True)
        if result.returncode:
            self.skipTest(f'mklink /J failed: {result.stderr!r}')
        try:
            self.red(dep, 'link / junction')  # require_plain fires first in verify_tool
            with self.assertRaisesRegex(ToolchainError, 'not a plain directory'):
                tc.verify_tool_dir('t', dep, tool.dir)  # leaf check of verify_tool_dir on its own
            with self.assertRaisesRegex(fetch.FetchError, 'junction'):
                fetch.fetch(self.root, 't', dict(dep, sha256='1' * 64), None)
            self.assertTrue((real / 'tool.exe').exists())  # never deleted through the junction
        finally:
            os.rmdir(tool.dir)


class Pins(Base):
    """M14: pins themselves are validated (paths, hashes, sizes, names)."""

    def write_deps(self, **pins) -> Path:
        path = self.dir / 'deps.json'
        path.write_text(json.dumps(pins), encoding='utf-8')
        return path

    def test_bad_pins_rejected(self):
        cases = {
            'missing key': {k: v for k, v in pin().items() if k != 'size'},
            'http url': pin(url='http://x/y.zip'),
            'bad sha': pin(sha256='Z' * 64),
            'upper sha': pin(sha256='A' * 64),
            'zero size': pin(size=0),
            'bool size': pin(size=True),
            'huge size': pin(size=tc.MAX_ARCHIVE_BYTES + 1),
            'version traversal': pin(version='../x'),
            'version slash': pin(version='v1/x'),
            'unsafe file path': pin(files={'../x.dll': '0' * 64}),
            'backslash file path': pin(files={'bin\\x.dll': '0' * 64}),
            'flat name collision': pin(files={'a/x.dll': '0' * 64, 'b/X.DLL': '1' * 64}),
            'reserved stamp name': pin(files={'bin/pins.json': '0' * 64}),
            'reserved licenses name': pin(files={'bin/licenses': '0' * 64}),
            'bad file sha': pin(files={'bin/x.dll': 'nothex'}),
            'bad notices sha': pin(notices_sha256='0' * 63),
            'missing notices sha': {k: v for k, v in pin().items() if k != 'notices_sha256'},
            'empty files': pin(files={}),
            'unsafe notice': pin(notices=['../LICENSE']),
            'notice is a binary': pin(notices=['bin/tool.exe']),
        }
        for label, value in cases.items():
            with self.subTest(label), self.assertRaises(ToolchainError):
                tc.load_pins(self.write_deps(t=value), ('t',))

    def test_deps_read_capped(self):
        path = self.dir / 'big.json'
        path.write_bytes(b' ' * (tc.MAX_DEPS_BYTES + 1))
        with self.assertRaisesRegex(ToolchainError, 'larger than'):
            tc.load_pins(path, ('t',))

    def test_real_pins_present_and_well_formed(self):
        pins = tc.load_pins(ROOT / 'dependencies.json')
        self.assertEqual(sorted(pins), sorted(tc.NAMES))
        self.assertIn('bin/slangc.exe', pins['slang']['files'])
        self.assertEqual(list(pins['dxc']['files']), ['bin/x64/dxcompiler.dll'])
        self.assertIn('install/bin/spirv-val.exe', pins['spirv_tools']['files'])
        for name in ('slang', 'dxc'):
            self.assertTrue(pins[name]['url'].startswith('https://github.com/'), name)
            self.assertTrue(pins[name]['notices'], name)
        notice = ROOT / 'third_party' / 'shader-tools' / 'spirv_tools' / 'LICENSE'
        self.assertEqual(tc.sha256_file(notice), 'cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30')


class Cli(Base):
    """CLI exit codes: red is exit 1 with one stderr line, green is exit 0."""

    def run_cli(self, *args):
        return subprocess.run([sys.executable, '-I', str(CLI), '--root', str(self.root), *args],
                              capture_output=True, text=True, timeout=120)

    def test_cli_fetch_and_verify(self):
        archive, dep = self.pinned_archive()
        deps = {name: dict(dep) for name in tc.NAMES}
        (self.root / 'dependencies.json').write_text(json.dumps(deps), encoding='utf-8')
        self.assertEqual(self.run_cli('verify-tools').returncode, 1)
        overrides = [f'--archive={name}={archive}' for name in tc.NAMES]
        result = self.run_cli('fetch', *overrides)
        self.assertEqual(result.returncode, 0, result.stderr)
        result = self.run_cli('verify-tools')
        self.assertEqual(result.returncode, 0, result.stderr)
        planted = tc.install_dir(self.root, 'dxc', dep) / 'dxil.dll'
        planted.write_bytes(b'planted')
        result = self.run_cli('verify-tools')
        self.assertEqual(result.returncode, 1)
        self.assertIn("extra ['dxil.dll']", result.stderr)
        tampered = self.dir / 'tampered.zip'
        data = bytearray(archive.read_bytes())
        data[len(data) // 2] ^= 0x01
        tampered.write_bytes(bytes(data))
        result = self.run_cli('fetch', f'--archive=dxc={tampered}')
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn('does not match dependencies.json', result.stderr)


def _online(host='github.com') -> bool:
    try:
        socket.create_connection((host, 443), timeout=5).close()
        return True
    except OSError:
        return False


@unittest.skipUnless(os.environ.get('RHIFT_SHADERS_NET') == '1',
                     'real fetch is opt-in: set RHIFT_SHADERS_NET=1 (downloads ~250 MB)')
class RealFetch(unittest.TestCase):
    def test_real_fetch_all_pins(self):
        if not _online():
            self.skipTest('offline: github.com:443 unreachable')
        with tempfile.TemporaryDirectory() as temp, contextlib.redirect_stderr(io.StringIO()):
            root = Path(temp)
            pins = tc.load_pins(ROOT / 'dependencies.json')
            chain = fetch.fetch_all(root, pins)
            self.assertEqual(tc.verify_tools(root, ROOT / 'dependencies.json').lock_entry(), chain.lock_entry())
            self.assertTrue(chain.slangc.is_file() and chain.spirv_val.is_file())
            self.assertTrue((chain.dxc_dir / 'dxcompiler.dll').is_file())


if __name__ == '__main__':
    unittest.main()

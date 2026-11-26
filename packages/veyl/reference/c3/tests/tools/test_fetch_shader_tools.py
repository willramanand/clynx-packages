"""tools/fetch-shader-tools.py: untrusted-archive rules (E-RHI R1.1 supply chain)."""
import contextlib
import hashlib
import io
import importlib.util
import shutil
import stat
import struct
import tempfile
import unittest
import zipfile
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
_spec = importlib.util.spec_from_file_location('fetch_shader_tools', ROOT / 'tools' / 'fetch-shader-tools.py')
fetch = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(fetch)

BIN = b'MZ fake pinned binary'
DLL = b'MZ fake pinned dll'


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def dep(**over):
    value = {'version': 'v1', 'url': 'https://invalid.example/x.zip', 'sha256': '0' * 64, 'size': 1,
             'files': {'bin/tool.exe': sha(BIN), 'bin\\x64\\lib.dll': sha(DLL)},
             'notices': ['LICENSE', 'third-party/']}
    value.update(over)
    return value


def make_zip(path: Path, entries) -> Path:
    with zipfile.ZipFile(path, 'w') as zf:
        for name, data in entries:
            if isinstance(name, zipfile.ZipInfo):
                zf.writestr(name, data)
            else:
                zf.writestr(name, data)
    return path


GOOD = [('bin/tool.exe', BIN), ('bin\\x64\\lib.dll', DLL), ('LICENSE', b'license'),
        ('third-party/a.txt', b'notice'), ('docs/unlisted.md', b'ignored'), ('bin/other.dll', b'ignored')]


class FetchShaderTools(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.dir = Path(self.temp.name)
        self.staging = self.dir / 'staging'
        self.staging.mkdir()

    def tearDown(self):
        self.temp.cleanup()

    def extract(self, entries, d=None):
        archive = make_zip(self.dir / 'a.zip', entries)
        d = d or dep(files={'bin/tool.exe': sha(BIN), 'bin/x64/lib.dll': sha(DLL)})
        fetch.extract('t', d, archive, self.staging)

    def test_allowlist_extraction_flat_bins_and_notices_only(self):
        self.extract(GOOD)
        files = sorted(p.relative_to(self.staging).as_posix() for p in self.staging.rglob('*') if p.is_file())
        self.assertEqual(files, ['lib.dll', 'licenses/t/LICENSE', 'licenses/t/third-party/a.txt', 'tool.exe'])

    def test_unsafe_entry_names_rejected_even_if_not_extracted(self):
        for bad in ('../evil.dll', 'a/../../evil', '/abs.dll', 'C:/x.dll', 'c:evil', 'a//b', './x',
                    'docs/CON', 'third-party/nul.txt', 'bin/tool.exe.', 'bin/tool.exe ', 'docs/CONIN$',
                    'docs/conout$.txt', 'docs/COM¹', 'docs/lpt².txt', 'docs/aux .txt'):
            with self.subTest(bad=bad), self.assertRaises(fetch.FetchError):
                fetch.normalize_entry(bad)
        with self.assertRaises(fetch.FetchError):
            self.extract(GOOD + [('docs/../../escape.txt', b'x')])

    def test_symlink_entry_rejected(self):
        info = zipfile.ZipInfo('docs/link')
        info.create_system = 3
        info.external_attr = (stat.S_IFLNK | 0o777) << 16
        with self.assertRaisesRegex(fetch.FetchError, 'symlink'):
            self.extract(GOOD + [(info, b'/etc/passwd')])

    def test_duplicate_entry_rejected(self):
        with self.assertRaisesRegex(fetch.FetchError, 'duplicate'):
            self.extract(GOOD + [('BIN/TOOL.EXE', BIN)])

    def test_tampered_binary_rejected(self):
        entries = [(n, b'MZ tampered' if n == 'bin/tool.exe' else d) for n, d in GOOD]
        with self.assertRaisesRegex(fetch.FetchError, 'sha256'):
            self.extract(entries)

    def test_missing_binary_rejected(self):
        with self.assertRaisesRegex(fetch.FetchError, 'lacks pinned'):
            self.extract([e for e in GOOD if e[0] != 'bin\\x64\\lib.dll'])

    def test_oversized_entry_rejected(self):
        old = fetch.MAX_NOTICE_BYTES
        fetch.MAX_NOTICE_BYTES = 4
        try:
            with self.assertRaisesRegex(fetch.FetchError, 'oversized'):
                self.extract(GOOD)
        finally:
            fetch.MAX_NOTICE_BYTES = old

    def test_entry_count_capped(self):
        old = fetch.MAX_ENTRIES
        fetch.MAX_ENTRIES = 3
        try:
            with self.assertRaisesRegex(fetch.FetchError, 'entries'):
                self.extract(GOOD)
        finally:
            fetch.MAX_ENTRIES = old

    def test_archive_size_and_hash_checked_before_extract(self):
        archive = make_zip(self.dir / 'b.zip', GOOD)
        data = archive.read_bytes()
        good = dep(size=len(data), sha256=sha(data))
        fetch.verify_archive('t', good, archive)
        with self.assertRaisesRegex(fetch.FetchError, 'bytes'):
            fetch.verify_archive('t', dep(size=len(data) + 1, sha256=sha(data)), archive)
        with self.assertRaisesRegex(fetch.FetchError, 'sha256'):
            fetch.verify_archive('t', dep(size=len(data), sha256='1' * 64), archive)

    def test_fetch_with_local_archive_installs_atomically(self):
        root = self.dir / 'root'
        root.mkdir()
        archive = make_zip(self.dir / 'c.zip', GOOD)
        data = archive.read_bytes()
        good = dep(size=len(data), sha256=sha(data), files={'bin/tool.exe': sha(BIN), 'bin/x64/lib.dll': sha(DLL)})
        with contextlib.redirect_stdout(io.StringIO()):
            dest = fetch.fetch(root, 't', good, archive)
        self.assertEqual(sorted(p.name for p in dest.iterdir()), ['lib.dll', 'licenses', 'pins.txt', 'tool.exe'])
        self.assertTrue(fetch.installed_ok('t', good, dest))
        self.assertFalse(dest.with_name(dest.name + '.new').exists())
        bad = dict(good, sha256='2' * 64)
        with self.assertRaises(fetch.FetchError):
            fetch.fetch(root, 't', bad, archive)
        self.assertFalse(dest.with_name(dest.name + '.new').exists())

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

    @contextlib.contextmanager
    def patched_urlopen(self, payload: bytes):
        old = fetch.urllib.request.urlopen
        fetch.urllib.request.urlopen = lambda url, timeout=None: io.BytesIO(payload)
        try:
            yield
        finally:
            fetch.urllib.request.urlopen = old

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

    def test_oversized_binary_rejected(self):
        with self.capped(MAX_BIN_BYTES=len(BIN) - 1), self.assertRaisesRegex(fetch.FetchError, 'oversized'):
            self.extract(GOOD)

    def test_stream_longer_than_declared_size_capped(self):
        # A lying header size must still be caught while streaming.
        with self.assertRaisesRegex(fetch.FetchError, 'exceeds 4 bytes'):
            fetch.copy_bounded(io.BytesIO(b'12345'), self.dir / 'lying', 4)

    def test_notice_total_capped(self):
        # 'license' (7) + 'notice' (6) = 13 bytes > 12
        with self.capped(MAX_NOTICE_TOTAL=12), self.assertRaisesRegex(fetch.FetchError, 'notices exceed 12'):
            self.extract(GOOD)
        staging = self.dir / 'staging2'
        staging.mkdir()
        with self.capped(MAX_NOTICE_TOTAL=13):
            fetch.extract('t', dep(files={'bin/tool.exe': sha(BIN), 'bin/x64/lib.dll': sha(DLL)}),
                          make_zip(self.dir / 'n.zip', GOOD), staging)

    def test_corrupt_archive_data_is_fetch_error(self):
        archive = self.dir / 'corrupt.zip'
        with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED) as zf:
            zf.writestr('bin/tool.exe', BIN * 64)
            zf.writestr('bin/x64/lib.dll', DLL * 64)
        data = bytearray(archive.read_bytes())
        start = data.index(b'bin/tool.exe') + len(b'bin/tool.exe')
        for i in range(start + 2, start + 12):
            data[i] ^= 0xFF
        archive.write_bytes(bytes(data))
        pins = dep(files={'bin/tool.exe': sha(BIN * 64), 'bin/x64/lib.dll': sha(DLL * 64)})
        with self.assertRaises(fetch.FetchError):
            fetch.extract('t', pins, archive, self.staging)
        # Deflate block header 0b111 (final, reserved type 3) -> zlib.error from the inflater itself.
        with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED) as zf:
            zf.writestr('bin/tool.exe', BIN * 64)
            zf.writestr('bin/x64/lib.dll', DLL * 64)
        with zipfile.ZipFile(archive) as zf:
            info = zf.getinfo('bin/tool.exe')
        data = bytearray(archive.read_bytes())
        name_len, extra_len = struct.unpack_from('<HH', data, info.header_offset + 26)
        data[info.header_offset + 30 + name_len + extra_len] = 0x07
        archive.write_bytes(bytes(data))
        shutil.rmtree(self.staging, ignore_errors=True)
        self.staging.mkdir()
        with self.assertRaises(fetch.FetchError) as ctx:
            fetch.extract('t', pins, archive, self.staging)
        self.assertIsInstance(ctx.exception.__cause__, zlib.error)

    def test_cached_bad_archive_is_deleted_and_refetched(self):
        root = self.dir / 'root'
        good_zip = make_zip(self.dir / 'good.zip', GOOD)
        good_bytes = good_zip.read_bytes()
        pin = dep(size=len(good_bytes), sha256=sha(good_bytes),
                  files={'bin/tool.exe': sha(BIN), 'bin/x64/lib.dll': sha(DLL)})
        download_dir = root / '.local' / 'toolchain' / 'downloads' / 't-v1'
        download_dir.mkdir(parents=True)
        (download_dir / 't.zip').write_bytes(b'tampered cache' + good_bytes[14:])
        (download_dir / 'stray.dll').write_bytes(b'planted')
        calls = []

        def fake_download(url, target, size):
            calls.append(target.name)
            self.assertEqual(sorted(p.name for p in target.parent.iterdir()), [])  # own empty dir
            target.write_bytes(good_bytes)

        old = fetch.download
        fetch.download = fake_download
        try:
            with contextlib.redirect_stdout(io.StringIO()):
                dest = fetch.fetch(root, 't', pin, None)
        finally:
            fetch.download = old
        self.assertEqual(calls, ['t.zip.part'])
        self.assertEqual(sorted(p.name for p in download_dir.iterdir()), ['t.zip'])
        self.assertEqual((download_dir / 't.zip').read_bytes(), good_bytes)
        self.assertTrue(fetch.installed_ok('t', pin, dest))

    def test_installed_dir_with_planted_file_is_not_ok(self):
        root = self.dir / 'root'
        archive = make_zip(self.dir / 'p.zip', GOOD)
        data = archive.read_bytes()
        pin = dep(size=len(data), sha256=sha(data), files={'bin/tool.exe': sha(BIN), 'bin/x64/lib.dll': sha(DLL)})
        with contextlib.redirect_stdout(io.StringIO()):
            dest = fetch.fetch(root, 't', pin, archive)
        self.assertTrue(fetch.installed_ok('t', pin, dest))
        (dest / 'version.dll').write_bytes(b'planted')
        self.assertFalse(fetch.installed_ok('t', pin, dest))
        with contextlib.redirect_stdout(io.StringIO()):
            fetch.fetch(root, 't', pin, archive)  # reinstall drops the planted file
        self.assertFalse((dest / 'version.dll').exists())

    def test_real_pins_present_and_well_formed(self):
        pins = fetch.load_pins(ROOT)
        self.assertEqual(len(pins['slang']['files']), 4)
        self.assertEqual(list(pins['dxc']['files']), ['bin/x64/dxcompiler.dll'])
        for name, value in pins.items():
            for digest in [value['sha256'], *value['files'].values()]:
                self.assertRegex(digest, r'^[0-9a-f]{64}$', name)


if __name__ == '__main__':
    unittest.main()

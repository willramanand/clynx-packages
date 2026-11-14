"""tools/fetch-shader-tools.py: untrusted-archive rules (E-RHI R1.1 supply chain)."""
import contextlib
import hashlib
import io
import importlib.util
import stat
import tempfile
import unittest
import zipfile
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
                    'docs/CON', 'third-party/nul.txt', 'bin/tool.exe.', 'bin/tool.exe '):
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

    def test_real_pins_present_and_well_formed(self):
        pins = fetch.load_pins(ROOT)
        self.assertEqual(len(pins['slang']['files']), 4)
        self.assertEqual(list(pins['dxc']['files']), ['bin/x64/dxcompiler.dll'])
        for name, value in pins.items():
            for digest in [value['sha256'], *value['files'].values()]:
                self.assertRegex(digest, r'^[0-9a-f]{64}$', name)


if __name__ == '__main__':
    unittest.main()

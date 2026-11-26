"""Shared cargo target (tools/lib/cargo-shared.ps1): each worktree must get the DLL built from its own sources.

Two temp "worktrees" hold the same crate with different content (an exported function returning 17 or 29) and build
into one shared target dir. No junctions are involved: the helper takes explicit shared / output / manifest paths.
"""
import ctypes
import os
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
POWERSHELL = shutil.which('pwsh')
CARGO = Path.home() / '.cargo/bin/cargo.exe'
HELPER = (ROOT / 'tools/lib/cargo-shared.ps1').as_posix()


def dll_value(path):
    library = ctypes.CDLL(str(path))
    try:
        library.wave_value.restype = ctypes.c_uint32
        return library.wave_value()
    finally:
        free = ctypes.WinDLL('kernel32').FreeLibrary
        free.argtypes = [ctypes.c_void_p]
        free.restype = ctypes.c_int
        free(library._handle)


@unittest.skipUnless(os.name == 'nt' and POWERSHELL and CARGO.is_file(), 'Windows PowerShell 7 + installed Rust toolchain required')
class SharedCargoTarget(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='ptah-cargo-shared-')
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.shared = self.base / 'shared'
        self.sources = {}
        for name, value in (('a', 17), ('b', 29)):
            crate = self.base / name / 'native/k'
            (crate / 'src').mkdir(parents=True)
            (crate / 'Cargo.toml').write_text('[package]\nname="ptah_k"\nversion="0.1.0"\nedition="2021"\n[lib]\ncrate-type=["cdylib"]\n', encoding='utf-8')
            (crate / 'Cargo.lock').write_text('version = 4\n[[package]]\nname="ptah_k"\nversion="0.1.0"\n', encoding='utf-8')
            self.write_source(crate, value)
            self.sources[name] = crate
        self.env = dict(os.environ, CARGO_HOME=str(self.base / 'cargo-home'), RUSTUP_AUTO_INSTALL='0')
        self.env.pop('CARGO_TARGET_DIR', None)

    @staticmethod
    def write_source(crate, value):
        (crate / 'src/lib.rs').write_text(f'#[no_mangle] pub extern "C" fn wave_value() -> u32 {{ {value} }}\n', encoding='utf-8')

    def out(self, name):
        return self.base / name / 'build/k-native'

    def start(self, name, extra_env=None, shared=None):
        shared = shared or self.shared
        script = (f". '{HELPER}'; $env:CARGO_TARGET_DIR='sentinel-must-be-restored'; "
                  f"Invoke-SharedCargoBuild -Cargo '{CARGO.as_posix()}' -ManifestDir '{self.sources[name].as_posix()}' "
                  f"-SharedTarget '{Path(shared).as_posix()}' -OutputRoot '{self.out(name).as_posix()}' | Out-Null; "
                  "if ($env:CARGO_TARGET_DIR -ne 'sentinel-must-be-restored') { throw 'leaked CARGO_TARGET_DIR' }; exit $LASTEXITCODE")
        return subprocess.Popen([POWERSHELL, '-NoProfile', '-NonInteractive', '-Command', script], env={**self.env, **(extra_env or {})},
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)

    def build(self, name, extra_env=None):
        process = self.start(name, extra_env)
        output, _ = process.communicate(timeout=300)
        return process.returncode, output

    def test_each_worktree_gets_dll_from_its_own_sources(self):
        for name, value in (('a', 17), ('b', 29)):
            code, output = self.build(name)
            self.assertEqual(code, 0, output)
            self.assertEqual(dll_value(self.out(name) / 'release/ptah_k.dll'), value)
            self.assertTrue((self.out(name) / 'release/ptah_k.dll.lib').is_file())

    def test_stale_mtime_source_with_other_content_is_rebuilt(self):
        # Cargo alone calls B "fresh" (0.02 s, nothing compiled) because B's files are older than A's shared build.
        code, output = self.build('a')
        self.assertEqual(code, 0, output)
        old = time.time() - 3 * 86400
        for path in (self.sources['b'] / 'src/lib.rs', self.sources['b'] / 'Cargo.toml', self.sources['b'] / 'Cargo.lock'):
            os.utime(path, (old, old))
        code, output = self.build('b')
        self.assertEqual(code, 0, output)
        self.assertIn('Compiling ptah_k', output)
        self.assertEqual(dll_value(self.out('b') / 'release/ptah_k.dll'), 29)
        self.assertEqual(dll_value(self.out('a') / 'release/ptah_k.dll'), 17, 'A keeps its own copy')

    def test_unchanged_sources_do_not_rebuild(self):
        self.assertEqual(self.build('a')[0], 0)
        code, output = self.build('a')
        self.assertEqual(code, 0, output)
        self.assertNotIn('Compiling', output)

    def test_concurrent_builds_each_copy_their_own_dll(self):
        # The delay widens the window between cargo exiting and the copy-out; without the per-dir lock the first
        # builder copies the DLL the second one just built.
        slow = {'PTAH_CARGO_SHARED_COPY_DELAY_MS': '2500'}
        for expected in ((17, 29), (29, 17)):  # second round swaps contents: invalidation in the other direction too
            self.write_source(self.sources['a'], expected[0])
            self.write_source(self.sources['b'], expected[1])
            processes = [self.start('a', slow), self.start('b', slow)]
            for process in processes:
                output, _ = process.communicate(timeout=300)
                self.assertEqual(process.returncode, 0, output)
            self.assertEqual((dll_value(self.out('a') / 'release/ptah_k.dll'), dll_value(self.out('b') / 'release/ptah_k.dll')), expected)

    def test_one_shared_dir_reached_through_a_junction_still_serialises(self):
        # <main>/.local and <worktree>/.local are the same directory under two spellings. The lock and the stamp must be
        # keyed on the real path, or the two builders race and one copies the other's DLL.
        real = self.base / 'real'
        real.mkdir()
        link = self.base / 'link'
        made = subprocess.run(['cmd', '/c', 'mklink', '/J', str(link), str(real)], capture_output=True, text=True)
        self.assertEqual(made.returncode, 0, made.stdout + made.stderr)
        self.addCleanup(lambda: os.rmdir(link))  # removes the junction only, never the target
        slow = {'PTAH_CARGO_SHARED_COPY_DELAY_MS': '2500'}
        for expected in ((17, 29), (29, 17)):
            self.write_source(self.sources['a'], expected[0])
            self.write_source(self.sources['b'], expected[1])
            processes = [self.start('a', slow, real / 'shared'), self.start('b', slow, link / 'shared')]
            for process in processes:
                output, _ = process.communicate(timeout=300)
                self.assertEqual(process.returncode, 0, output)
            self.assertEqual((dll_value(self.out('a') / 'release/ptah_k.dll'), dll_value(self.out('b') / 'release/ptah_k.dll')), expected)

    def test_failed_build_reports_cargo_exit_code_and_copies_nothing(self):
        (self.sources['a'] / 'src/lib.rs').write_text('this is not rust\n', encoding='utf-8')
        code, output = self.build('a')
        self.assertNotEqual(code, 0, output)
        self.assertFalse((self.out('a') / 'release/ptah_k.dll').exists())
        self.assertFalse((self.shared / 'ptah-source.sha256').exists(), 'a failed build must not be stamped')
        self.write_source(self.sources['a'], 17)
        code, output = self.build('a')
        self.assertEqual(code, 0, output)
        self.assertEqual(dll_value(self.out('a') / 'release/ptah_k.dll'), 17)


if __name__ == '__main__':
    unittest.main()

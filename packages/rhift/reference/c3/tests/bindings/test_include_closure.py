"""tools/bindings/include_closure.py (H.2c): every header a layout compile opened under the SDK root is pinned with
its sha256; a planted header that shadows a system one (Include/stdint.h) is red. Parsers: cl /showIncludes, gcc
dependency files. Run by tools/check.ps1 (generators step) with the other tests/bindings suites.
H.3h: sdk_snapshot.py (the gates' entry point) compiles against a snapshot of exactly the pinned headers; a header
swapped in the SDK dir during the compile is never read.
"""
from __future__ import annotations

import hashlib
import io
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
import unittest.mock
from contextlib import redirect_stdout
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'bindings'))
sys.dont_write_bytecode = True

import include_closure as ic  # noqa: E402
import sdk_snapshot as ss  # noqa: E402


class Closure(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name) / 'sdk'
        self.outside = Path(self.tmp.name) / 'msvc' / 'stdint.h'
        files = {'Include/vulkan/vulkan.h': b'#include "vulkan_core.h"\n',
                 'Include/vulkan/vulkan_core.h': b'/* core */\n'}
        for rel, data in files.items():
            (self.root / rel).parent.mkdir(parents=True, exist_ok=True)
            (self.root / rel).write_bytes(data)
        self.outside.parent.mkdir(parents=True)
        self.outside.write_bytes(b'/* system */\n')
        self.pins = {rel: hashlib.sha256(data).hexdigest() for rel, data in files.items()}
        self.core = [str(self.root / 'Include/vulkan/vulkan.h'), str(self.root / 'Include/vulkan/vulkan_core.h')]

    def tearDown(self):
        self.tmp.cleanup()

    def test_pinned_headers_and_system_headers_pass(self):
        opened, problems = ic.closure(self.core + [str(self.outside)], self.root, self.pins)
        self.assertEqual(problems, [])
        self.assertEqual(sorted(opened), sorted(self.pins))

    def test_planted_header_under_the_sdk_root_is_red(self):
        plant = self.root / 'Include' / 'stdint.h'
        plant.write_bytes(b'/* shadows <stdint.h> */\n')
        _, problems = ic.closure(self.core + [str(plant)], self.root, self.pins)
        self.assertEqual(len(problems), 1)
        self.assertIn('unpinned file under the SDK root opened', problems[0])
        self.assertIn('stdint.h', problems[0])

    def test_header_through_a_link_out_of_the_sdk_root_is_red(self):
        # A directory link under Include/ (Windows: a junction, no privilege needed; POSIX: a symlink) to a folder
        # outside the root: the opened path is under the root as the compiler spells it, so it must be pinned.
        elsewhere = Path(self.tmp.name) / 'elsewhere'
        elsewhere.mkdir()
        (elsewhere / 'stdint.h').write_bytes(b'/* shadows <stdint.h> */\n')
        link = self.root / 'Include' / 'sys'
        if sys.platform == 'win32':
            import _winapi
            _winapi.CreateJunction(str(elsewhere), str(link))
        else:
            link.symlink_to(elsewhere, target_is_directory=True)
        opened_path = str(link / 'stdint.h')
        self.assertTrue(Path(opened_path).is_file())
        _, problems = ic.closure(self.core + [opened_path], self.root, self.pins)
        self.assertEqual(len(problems), 1)
        self.assertIn('unpinned file under the SDK root opened', problems[0])

    def test_changed_pinned_header_is_red(self):
        (self.root / 'Include/vulkan/vulkan_core.h').write_bytes(b'/* core, edited */\n')
        _, problems = ic.closure(self.core, self.root, self.pins)
        self.assertEqual(len(problems), 1)
        self.assertIn('pinned file changed: Include/vulkan/vulkan_core.h', problems[0])

    def test_other_case_and_separators_still_match_on_windows(self):
        if sys.platform != 'win32':
            self.skipTest('case-insensitive paths: Windows only')
        odd = [p.upper().replace('/', '\\') for p in self.core]
        opened, problems = ic.closure(odd, self.root, self.pins)
        self.assertEqual(problems, [])
        self.assertEqual(len(opened), 2)


    def test_vulkan_header_outside_the_sdk_root_is_red(self):
        # H.3h: a header the SDK root lacks resolved from a distro copy (/usr/include/vulkan) instead.
        distro = Path(self.tmp.name) / 'usr' / 'include' / 'vulkan' / 'vulkan_xlib.h'
        _, problems = ic.closure(self.core + [str(distro)], self.root, self.pins)
        self.assertEqual(len(problems), 1)
        self.assertIn('Vulkan header opened outside the SDK root', problems[0])


def _spellings(path):
    """H.3i: names of one existing local Windows path: plain, `\\\\?\\` device form, and (when the admin share is
    reachable) `\\\\localhost\\X$` + `\\\\?\\UNC\\localhost\\X$`."""
    s = str(path)
    out = {'plain': s, 'device': '\\\\?\\' + s}
    share = '\\\\localhost\\' + s[0] + '$' + s[2:]
    if os.path.isdir('\\\\localhost\\' + s[0] + '$\\'):
        out['admin_share'] = share
        out['device_unc'] = '\\\\?\\UNC\\' + share[2:]
    return out


@unittest.skipUnless(sys.platform == 'win32', 'UNC / device path spellings: Windows only')
class Spellings(unittest.TestCase):
    """H.3i (H.2c gap): the compiler may report another spelling of the root than the gate passed. Old closure()
    compared lexically: every planted header below spelled differently from the root passed as "outside"."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name) / 'sdk'
        files = {'Include/vulkan/vulkan.h': b'#include "vulkan_core.h"\n',
                 'Include/vulkan/vulkan_core.h': b'/* core */\n'}
        for rel, data in files.items():
            (self.root / rel).parent.mkdir(parents=True, exist_ok=True)
            (self.root / rel).write_bytes(data)
        self.pins = {rel: hashlib.sha256(data).hexdigest() for rel, data in files.items()}
        self.plant = self.root / 'Include' / 'stdint.h'
        self.plant.write_bytes(b'/* shadows <stdint.h> */\n')
        self.names = _spellings(self.root)
        if 'admin_share' not in self.names:
            print('test_include_closure SKIP admin-share spellings: \\\\localhost\\X$ not reachable', file=sys.stderr)

    def tearDown(self):
        self.tmp.cleanup()

    def _pairs(self):
        for rk, rs in self.names.items():
            for pk, ps in self.names.items():
                yield f'root {rk}, paths {pk}', rs, ps

    def test_planted_header_in_any_spelling_is_red(self):
        for label, root, base in self._pairs():
            with self.subTest(label):
                plant = base + '\\Include\\stdint.h'
                _, problems = ic.closure([plant], root, self.pins)
                self.assertEqual(len(problems), 1, problems)
                self.assertIn('unpinned file under the SDK root opened', problems[0])

    def test_pinned_headers_in_any_spelling_pass_and_changed_is_red(self):
        for label, root, base in self._pairs():
            with self.subTest(label):
                core = [base + '\\Include\\vulkan\\vulkan.h', base + '\\Include\\vulkan\\vulkan_core.h']
                opened, problems = ic.closure(core, root, self.pins)
                self.assertEqual(problems, [])
                self.assertEqual(sorted(opened), sorted(self.pins))
        (self.root / 'Include/vulkan/vulkan_core.h').write_bytes(b'/* core, edited */\n')
        for label, root, base in self._pairs():
            with self.subTest('changed: ' + label):
                _, problems = ic.closure([base + '\\Include\\vulkan\\vulkan_core.h'], root, self.pins)
                self.assertEqual(len(problems), 1, problems)
                self.assertIn('pinned file changed', problems[0])

    def test_server_share_root_is_compared_lexically_without_io(self):
        # \\server\share: no lookup of an unreachable host (a lexical hit never stats); other case + separators.
        root = '\\\\rhift-no-such-host.invalid\\share\\sdk'
        _, problems = ic.closure(['//RHIFT-NO-SUCH-HOST.INVALID/Share/SDK/Include/stdint.h'], root, self.pins)
        self.assertEqual(len(problems), 1, problems)
        self.assertIn('unpinned file under the SDK root opened', problems[0])

    def test_device_spelling_with_root_of_unknown_identity_fails_closed(self):
        # Root path absent (no file identity): a \\?\ or UNC path outside it lexically cannot be placed -> red;
        # a plain drive path outside it (a system header) stays outside.
        root = Path(self.tmp.name) / 'absent'
        _, problems = ic.closure(['\\\\?\\' + str(self.plant), str(self.plant)], root, self.pins)
        self.assertEqual(len(problems), 1, problems)
        self.assertIn('path spelling not comparable', problems[0])

    def test_failed_ancestor_stat_on_device_spelling_is_red(self):
        # Review H.3i: a stat that fails while walking a `\\?\` path's ancestors (a case-sensitive directory, an
        # unreadable parent) must not read as "outside". Every lookup but the root's fails here.
        root_id = ic._identity(self.root)
        real = ic._identity
        with unittest.mock.patch.object(ic, '_identity', lambda p: root_id if p == self.root else None):
            _, problems = ic.closure(['\\\\?\\' + str(self.plant)], self.root, self.pins)
        self.assertIs(ic._identity, real)
        self.assertEqual(len(problems), 1, problems)
        self.assertIn('path spelling not comparable', problems[0])

    def test_planted_header_in_case_sensitive_directory_is_red(self):
        # Review H.3i: the walk stat'ed the normcased (lowercased) spelling, which names nothing in a case-sensitive
        # directory: the `\\?\` plant passed as "outside". Needs `fsutil file setCaseSensitiveInfo` (WSL feature).
        cs = Path(self.tmp.name) / 'cs'
        cs.mkdir()
        r = subprocess.run(['fsutil', 'file', 'setCaseSensitiveInfo', str(cs), 'enable'], capture_output=True)
        if r.returncode != 0:
            print('test_include_closure SKIP case-sensitive directory: fsutil setCaseSensitiveInfo failed',
                  file=sys.stderr)
            self.skipTest('fsutil setCaseSensitiveInfo unavailable')
        root = cs / 'SDK'
        shutil.copytree(self.root, root)
        self.assertFalse(os.path.exists(os.path.normcase(str(root))), 'directory is not case-sensitive')
        _, problems = ic.closure(['\\\\?\\' + str(root / 'Include' / 'stdint.h')], root, self.pins)
        self.assertEqual(len(problems), 1, problems)
        self.assertIn('unpinned file under the SDK root opened', problems[0])


PINNED = {'Include/vulkan/vulkan.h': b'#include "vulkan_core.h"\n', 'Include/vulkan/vulkan_core.h': b'/* core */\n'}
EVIL = b'/* swapped core: wrong layouts */\n'


class CheckedCompile(unittest.TestCase):
    """sdk_snapshot.checked_compile with a fake compiler: reads headers from the include root it is handed and
    reports them as cl /showIncludes would."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name).resolve()
        self.sdk, self.parent = base / 'sdk', base / 'snaps'
        self.parent.mkdir()
        for rel, data in PINNED.items():
            (self.sdk / rel).parent.mkdir(parents=True, exist_ok=True)
            (self.sdk / rel).write_bytes(data)
        self.pins = {rel: hashlib.sha256(data).hexdigest() for rel, data in PINNED.items()}
        self.seen = {}

    def tearDown(self):
        self.tmp.cleanup()

    def fake_cl(self, include_root, during=None):
        """Opens vulkan.h, vulkan_core.h and (if present under the include root) a planted stdint.h; `during`
        runs before the reads (mid-compile), with a matching undo after them."""
        if during:
            during[0]()
        notes = []
        for rel in ('Include/stdint.h', *PINNED):
            path = Path(include_root) / rel
            if path.is_file():
                self.seen[rel] = path.read_bytes()
                notes.append(f'Note: including file: {path}')
        if during:
            during[1]()
        return 'layout_vulkan.c\n' + '\n'.join(notes) + '\n'

    def test_mid_compile_header_swap_compiles_the_pinned_bytes(self):
        core = self.sdk / 'Include/vulkan/vulkan_core.h'
        swap = (lambda: core.write_bytes(EVIL), lambda: core.write_bytes(PINNED['Include/vulkan/vulkan_core.h']))
        opened, _ = ss.checked_compile(self.sdk, self.pins, lambda root: self.fake_cl(root, swap), 'msvc', self.parent)
        self.assertEqual(sorted(opened), sorted(PINNED))
        self.assertEqual(self.seen['Include/vulkan/vulkan_core.h'], PINNED['Include/vulkan/vulkan_core.h'])
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_snapshot_renamed_and_replaced_mid_compile_is_impossible_or_red(self):
        # Verifier (sdk_snapshot.py:72): a holder of FILE_DELETE_CHILD on the temp root renames the snapshot away and
        # plants its own (swapped vulkan_core.h) under the same name. Windows: the held handle refuses the rename;
        # POSIX: the identity check after the compile is red.
        events = []

        def substitute(root):
            moved = Path(str(root) + '-moved')
            try:
                os.rename(root, moved)
            except OSError:
                events.append('rename refused')
                return
            shutil.copytree(moved, root)
            (Path(root) / 'Include/vulkan/vulkan_core.h').write_bytes(EVIL)
            events.append(moved)

        try:
            opened, _ = ss.checked_compile(self.sdk, self.pins, lambda root: self.fake_cl(root, (
                lambda: substitute(root), lambda: None)), 'msvc', self.parent)
        except ss.SnapshotError as error:
            self.assertIn('replaced while in use', str(error))
            self.assertIsInstance(events[0], Path)
        else:
            self.assertEqual(events, ['rename refused'], 'compile read a substituted snapshot')
            self.assertEqual(self.seen['Include/vulkan/vulkan_core.h'], PINNED['Include/vulkan/vulkan_core.h'])
        finally:
            for path in events:
                if isinstance(path, Path):
                    shutil.rmtree(path, ignore_errors=True)
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_planted_unpinned_header_is_not_in_the_snapshot(self):
        (self.sdk / 'Include' / 'stdint.h').write_bytes(b'/* shadows <stdint.h> */\n')
        ss.checked_compile(self.sdk, self.pins, self.fake_cl, 'msvc', self.parent)
        self.assertNotIn('Include/stdint.h', self.seen)

    def test_changed_header_red_before_compile_and_cleaned(self):
        (self.sdk / 'Include/vulkan/vulkan_core.h').write_bytes(EVIL)
        compiled = []
        with self.assertRaisesRegex(ss.SnapshotError, 'vulkan_core.h sha256 .* != pinned'):
            ss.checked_compile(self.sdk, self.pins, lambda root: compiled.append(root), 'msvc', self.parent)
        self.assertEqual(compiled, [])
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_compile_error_cleans_up(self):
        def boom(root):
            raise ss.SnapshotError('compiler cl.exe exit 2')
        with self.assertRaisesRegex(ss.SnapshotError, 'exit 2'):
            ss.checked_compile(self.sdk, self.pins, boom, 'msvc', self.parent)
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_missing_pinned_header_and_bad_pin_names_red(self):
        (self.sdk / 'Include/vulkan/vulkan.h').unlink()
        with self.assertRaises(ss.SnapshotError):
            ss.checked_compile(self.sdk, self.pins, self.fake_cl, 'msvc', self.parent)
        self.assertEqual(list(self.parent.iterdir()), [])
        for bad in ('Include/../x.h', 'Include//x.h', 'Include/a\\b.h', 'Include/C:x.h', 'Include/NUL.h',
                    'Include/com1', 'Include/x.h.', 'Include/x.h ', 'Include/x/', 'Include/\x01.h'):
            with self.subTest(bad), self.assertRaisesRegex(ss.SnapshotError, 'not a plain relative path'):
                ss.pinned_headers({'vulkan_sdk': {'headers': {bad: '0' * 64}}})
        for digest in ('A' * 64, '0' * 63, 'g' * 64, '0' * 64 + '\n', 64):
            with self.subTest(digest), self.assertRaisesRegex(ss.SnapshotError, 'sha256 malformed'):
                ss.pinned_headers({'vulkan_sdk': {'headers': {'Include/x.h': digest}}})

    def test_snapshot_dir_others_may_write_refused(self):
        # The dir's access is read back (DACL on Windows, mode on POSIX), never assumed from mkdtemp.
        real = tempfile.mkdtemp

        def loose(*args, **kwargs):
            path = real(*args, **kwargs)
            if sys.platform == 'win32':
                subprocess.run(['icacls', path, '/grant', '*S-1-1-0:(OI)(CI)(M)'], check=True, capture_output=True)
            else:
                os.chmod(path, 0o777)
            return path

        compiled = []
        tempfile.mkdtemp = loose
        try:
            with self.assertRaisesRegex(ss.SnapshotError, 'is not private'):
                ss.checked_compile(self.sdk, self.pins, lambda root: compiled.append(root), 'msvc', self.parent)
        finally:
            tempfile.mkdtemp = real
        self.assertEqual(compiled, [])
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_hung_compiler_with_grandchild_on_stdout_times_out_and_cleans_up(self):
        # link.exe -> VCTIP: a grandchild that inherited stdout must not hold the compile timeout open (pipes would
        # wait for it), so sdk_snapshot times out itself and removes the snapshot before the gate's step kill.
        tools = Path(self.tmp.name) / 'tools'
        tools.mkdir()
        fake = tools / 'hang_cc.py'
        fake.write_text("import subprocess, sys, time\n"
                        "grand = subprocess.Popen([sys.executable, '-I', '-c', 'import time; time.sleep(25)'])\n"
                        "open(sys.argv[1], 'w').write(str(grand.pid))\n"
                        "print('cc up', flush=True)\n"
                        "time.sleep(60)\n", encoding='utf-8')
        pid_file = tools / 'grand.pid'
        real_pins, real_timeout = ss.pinned_headers, ss.COMPILE_TIMEOUT
        ss.pinned_headers, ss.COMPILE_TIMEOUT = (lambda deps: self.pins), 3
        start = time.monotonic()
        try:
            with self.assertRaisesRegex(SystemExit, 'compiler'):
                ss.main(['--src', str(self.sdk), '--format', 'msvc', '--parent', str(self.parent), '--',
                         sys.executable, '-I', str(fake), str(pid_file), '@SDK@/Include'])
        finally:
            ss.pinned_headers, ss.COMPILE_TIMEOUT = real_pins, real_timeout
            try:
                os.kill(int(pid_file.read_text()), signal.SIGTERM)
            except (OSError, ValueError):
                pass
        self.assertLess(time.monotonic() - start, 12)
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_cli_make_depfile_with_token(self):
        # The gate path: argv @SDK@ substituted, depfile read after the compile, closure over the snapshot.
        tools = Path(self.tmp.name) / 'tools'
        tools.mkdir()
        fake = tools / 'fake_gcc.py'
        fake.write_text('import sys\nfrom pathlib import Path\ninc, dep = Path(sys.argv[1]), Path(sys.argv[2])\n'
                        'heads = [str(inc / "vulkan" / n) for n in ("vulkan.h", "vulkan_core.h")]\n'
                        'assert all(Path(h).is_file() for h in heads)\n'
                        'dep.write_text("x.o: x.c " + " ".join(heads) + "\\n")\n', encoding='utf-8')
        dep = Path(self.tmp.name) / 'x.d'
        dep.write_text('stale.o: /stale/vulkan/vulkan_core.h\n', encoding='utf-8')
        real = ss.pinned_headers
        ss.pinned_headers = lambda deps: self.pins
        out = io.StringIO()
        try:
            with redirect_stdout(out):
                ss.main(['--src', str(self.sdk), '--format', 'make', '--depfile', str(dep), '--parent',
                         str(self.parent), '--', sys.executable, '-I', str(fake), '@SDK@/Include', str(dep)])
        finally:
            ss.pinned_headers = real
        self.assertIn('include_closure: 2 SDK headers opened, all pinned', out.getvalue())
        self.assertIn(str(self.parent), dep.read_text(encoding='utf-8'))
        self.assertEqual(list(self.parent.iterdir()), [])


class Parsers(unittest.TestCase):
    def test_msvc_show_includes(self):
        text = ('layout_vulkan.c\n'
                'Note: including file: C:\\VulkanSDK\\1.4\\Include\\vulkan\\vulkan.h\n'
                'Note: including file:  C:\\VulkanSDK\\1.4\\Include\\vulkan\\vulkan_core.h\n'
                'C:\\x.c(1): warning C4000: not an include\n')
        self.assertEqual(ic.parse_msvc(text), ['C:\\VulkanSDK\\1.4\\Include\\vulkan\\vulkan.h',
                                               'C:\\VulkanSDK\\1.4\\Include\\vulkan\\vulkan_core.h'])

    def test_make_depfile(self):
        text = ('layout_vulkan: /src/layout_vulkan.c /sdk/Include/vulkan/vulkan.h \\\n'
                ' /sdk/Include/vulkan/vulkan_core.h /usr/include/stdint.h \\\n'
                ' /odd\\ dir/x.h\n')
        self.assertEqual(ic.parse_make(text), ['/src/layout_vulkan.c', '/sdk/Include/vulkan/vulkan.h',
                                               '/sdk/Include/vulkan/vulkan_core.h', '/usr/include/stdint.h',
                                               '/odd dir/x.h'])

    def test_output_without_the_sdk_core_header_is_red(self):
        with tempfile.TemporaryDirectory() as t:
            deps = Path(t) / 'out.txt'
            deps.write_text('layout_vulkan.c\n', encoding='utf-8')
            with self.assertRaises(SystemExit) as cm:
                ic.main(['--root', t, '--format', 'msvc', str(deps)])
            self.assertIn('vulkan_core.h not among 0 parsed includes', str(cm.exception))


if __name__ == '__main__':
    unittest.main()

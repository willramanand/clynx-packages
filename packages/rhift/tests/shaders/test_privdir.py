"""rhift_shaders.privdir (H.3h review + verifier): temp dirs whose privacy is read back, not assumed, and which cannot
be renamed / replaced while held; child runs whose timeout a grandchild holding stdout cannot stretch, into an output
file no second handle can write. No tools needed.
"""
from __future__ import annotations

import os
import signal
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'shaders'))

from rhift_shaders import ToolchainError  # noqa: E402
from rhift_shaders import privdir  # noqa: E402

# Child that starts a grandchild inheriting its stdout (as link.exe -> VCTIP does), records the grandchild pid,
# then hangs. argv: <pid file>.
HANG_WITH_GRANDCHILD = '''import subprocess, sys, time
grand = subprocess.Popen([sys.executable, '-I', '-c', 'import time; time.sleep(25)'])
open(sys.argv[1], 'w').write(str(grand.pid))
print('child up', flush=True)
time.sleep(60)
'''
EVERYONE = 'S-1-1-0'
USER = 'S-1-5-21-1-2-3-1001'


def loosen(path: str) -> None:
    """Grant Everyone (Windows) / group + other (POSIX) write on a dir: what an unfixed mkdtemp could leave."""
    if os.name == 'nt':
        subprocess.run(['icacls', path, '/grant', f'*{EVERYONE}:(OI)(CI)(M)'], check=True, capture_output=True)
    else:
        os.chmod(path, 0o777)


class LoosenedMkdtemp:
    """Context: tempfile.mkdtemp (process-wide, so every caller sees it) returns a dir others may write."""

    def __init__(self, change=loosen):
        self.change = change

    def __enter__(self):
        self.real = tempfile.mkdtemp

        def loose(*args, **kwargs):
            path = self.real(*args, **kwargs)
            self.change(path)
            return path

        tempfile.mkdtemp = loose
        return self

    def __exit__(self, *exc):
        tempfile.mkdtemp = self.real


def second_write_handle(path) -> bool:
    """Windows: can a second FILE_APPEND_DATA handle (sharing read / write / delete) be opened on `path`?"""
    import ctypes
    from ctypes import wintypes
    kernel = ctypes.WinDLL('kernel32', use_last_error=True)
    kernel.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p, wintypes.DWORD,
                                   wintypes.DWORD, wintypes.HANDLE]
    kernel.CreateFileW.restype = wintypes.HANDLE
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    handle = kernel.CreateFileW(str(path), 0x4, 0x7, None, 3, 0, None)  # FILE_APPEND_DATA, share all, OPEN_EXISTING
    if handle is None or handle == wintypes.HANDLE(-1).value:
        return False
    kernel.CloseHandle(handle)
    return True


def kill_pid_file(path: Path) -> None:
    try:
        os.kill(int(path.read_text()), signal.SIGTERM)
    except (OSError, ValueError):
        pass


class PrivateDir(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.parent = Path(self.tmp.name).resolve()
        if os.name != 'nt':
            os.chmod(self.parent, 0o700)

    def tearDown(self):
        if os.name == 'nt':
            subprocess.run(['icacls', str(self.parent), '/reset', '/T', '/C', '/Q'], capture_output=True)
        self.tmp.cleanup()

    def test_fresh_dir_reads_back_private(self):
        path = privdir.make('rhift-test-', self.parent)
        try:
            self.assertEqual(privdir.acl_problems(path), [])
            privdir.verify(path)
        finally:
            privdir.remove(path)
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_loosened_dir_refused_and_removed(self):
        with LoosenedMkdtemp(), self.assertRaisesRegex(ToolchainError, 'is not private'):
            privdir.make('rhift-test-', self.parent)
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_acl_problems_names_the_grant(self):
        path = tempfile.mkdtemp(dir=self.parent)
        loosen(path)
        problems = privdir.acl_problems(Path(path))
        self.assertTrue(problems)
        self.assertIn(EVERYONE if os.name == 'nt' else 'group / other', ' '.join(problems))

    def test_planted_non_empty_dir_refused(self):
        # what a swap between mkdtemp and the pin could hand over: a dir with content -> refused, left alone (a
        # refused dir is never deleted recursively: it may be someone else's tree)
        with LoosenedMkdtemp(lambda path: Path(path, 'evil.dll').write_bytes(b'MZ')), \
                self.assertRaisesRegex(ToolchainError, 'not empty'):
            privdir.make('rhift-test-', self.parent)
        self.assertEqual([p.name for p in self.parent.glob('*/*')], ['evil.dll'])

    def test_held_dir_cannot_be_renamed_or_replacement_is_detected(self):
        # Verifier: anyone with FILE_DELETE_CHILD on the parent may rename a dir whatever its own DACL says.
        # Windows: parent grants Everyone F (DC included, this dir only); the held handle (no FILE_SHARE_DELETE)
        # still makes rename + delete fail for every opener: an open needs DELETE to pass both the access check
        # (done first: a SID without rights gets access denied) and the share check (a SID with DC gets a sharing
        # violation), and no user-mode opener skips the share check. Shown here as the owner, who holds every
        # right a foreign user could, so the path keeps naming our dir.
        # POSIX (sticky / private parent: only we can rename): a rename + replace is caught by the identity check.
        moved = self.parent / 'moved'
        if os.name == 'nt':
            subprocess.run(['icacls', str(self.parent), '/grant', f'*{EVERYONE}:(F)'], check=True,
                           capture_output=True)
        path = privdir.make('rhift-test-', self.parent)
        try:
            if os.name == 'nt':
                with self.assertRaises(PermissionError) as caught:
                    os.rename(path, moved)
                self.assertEqual(caught.exception.winerror, 32)  # ERROR_SHARING_VIOLATION
                with self.assertRaises(PermissionError):
                    os.rmdir(path)
                privdir.verify(path)
            else:
                os.rename(path, moved)
                os.mkdir(path, 0o700)
                with self.assertRaisesRegex(ToolchainError, 'replaced while in use'):
                    privdir.verify(path)
        finally:
            privdir.remove(path, ignore_errors=True)
            if moved.exists():
                os.rmdir(moved)
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_foreign_owner_refused_through_make(self):
        # make() itself, owner seam patched (a foreign-owned dir cannot be made without privileges): refused, and
        # the dir, still empty, removed.
        if os.name == 'nt':
            real = privdir._win.acl
            privdir._win.acl = lambda handle: ('S-1-5-21-9-9-9-500', real(handle)[1])
            restore = lambda: setattr(privdir._win, 'acl', real)  # noqa: E731
        else:
            from unittest import mock
            patcher = mock.patch.object(privdir.os, 'getuid', return_value=os.getuid() + 4242)
            patcher.start()
            restore = patcher.stop
        try:
            with self.assertRaisesRegex(ToolchainError, 'is not private .*owned by'):
                privdir.make('rhift-test-', self.parent)
        finally:
            restore()
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_foreign_owner_refused(self):
        self.assertEqual(privdir.judge_acl(USER, USER, [(0, 0x1F01FF, USER)]), [])
        self.assertEqual(privdir.judge_acl(privdir.ADMINS, USER, []), [])  # elevated token's default owner
        problems = privdir.judge_acl('S-1-5-21-9-9-9-500', USER, [(0, 0x1F01FF, USER)])
        self.assertIn('owned by S-1-5-21-9-9-9-500', ' '.join(problems))
        # the owner gets no free pass on the ACEs either: a write grant to a foreign owner SID is a problem
        self.assertTrue(privdir.judge_acl(USER, USER, [(0, 0x2, 'S-1-5-21-9-9-9-500')]))
        mine = os.stat_result((stat.S_IFDIR | 0o700, 0, 0, 0, 1000, 0, 0, 0, 0, 0))
        theirs = os.stat_result((stat.S_IFDIR | 0o700, 0, 0, 0, 1001, 0, 0, 0, 0, 0))
        tmp = os.stat_result((stat.S_IFDIR | 0o1777, 0, 0, 0, 0, 0, 0, 0, 0, 0))
        self.assertEqual(privdir.judge_posix(mine, tmp, 1000), [])
        self.assertIn('owned by uid 1001', ' '.join(privdir.judge_posix(theirs, tmp, 1000)))

    def test_parent_others_may_rename_refused_posix(self):
        mine = os.stat_result((stat.S_IFDIR | 0o700, 0, 0, 0, 1000, 0, 0, 0, 0, 0))
        open_parent = os.stat_result((stat.S_IFDIR | 0o777, 0, 0, 0, 0, 0, 0, 0, 0, 0))  # no sticky bit
        foreign_parent = os.stat_result((stat.S_IFDIR | 0o700, 0, 0, 0, 1001, 0, 0, 0, 0, 0))
        self.assertIn('not sticky', ' '.join(privdir.judge_posix(mine, open_parent, 1000)))
        self.assertIn('parent owned by uid 1001', ' '.join(privdir.judge_posix(mine, foreign_parent, 1000)))
        if os.name != 'nt':
            os.chmod(self.parent, 0o777)
            with self.assertRaisesRegex(ToolchainError, 'not sticky'):
                privdir.make('rhift-test-', self.parent)


class BoundedRun(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name).resolve()
        self.script = self.dir / 'hang.py'
        self.script.write_text(HANG_WITH_GRANDCHILD, encoding='utf-8')
        self.pid_file = self.dir / 'grand.pid'

    def tearDown(self):
        kill_pid_file(self.pid_file)
        self.tmp.cleanup()

    def test_grandchild_holding_stdout_does_not_stretch_the_timeout(self):
        start = time.monotonic()
        with self.assertRaises(subprocess.TimeoutExpired):
            privdir.run([sys.executable, '-I', str(self.script), str(self.pid_file)], 3, 1024, self.dir)
        self.assertLess(time.monotonic() - start, 12)  # pipes: waits for the 25 s grandchild
        # the tree was killed: no grandchild keeps the output file / cwd open, the run dir is gone
        self.assertEqual(sorted(p.name for p in self.dir.iterdir()), ['grand.pid', 'hang.py'])

    def test_output_merged_and_capped(self):
        code = 'import sys; sys.stdout.write("o" * 100); sys.stdout.flush(); sys.stderr.write("E")'
        rc, data = privdir.run([sys.executable, '-I', '-c', code], 30, 10)
        self.assertEqual((rc, data), (0, b'o' * 10))
        rc, data = privdir.run([sys.executable, '-I', '-c', code + '; sys.exit(3)'], 30, 1000)
        self.assertEqual((rc, data), (3, b'o' * 100 + b'E'))

    def test_output_file_admits_no_second_handle(self):
        # Verifier: TemporaryFile in %TEMP% inherits its DACL; a second handle could forge diagnostics /
        # /showIncludes. The output file sits in a held private dir and (Windows) has share mode 0.
        work = privdir.make('rhift-test-', self.dir)
        try:
            out, path = privdir._open_output(work)
            with out:
                out.write(b'real')
                out.flush()
                if os.name == 'nt':
                    for mode in ('ab', 'rb', 'r+b'):
                        with self.assertRaises(PermissionError, msg=mode):
                            open(path, mode).close()
                    # what another user with write access would do: CreateFile asking to share everything
                    self.assertFalse(second_write_handle(path), 'a second write handle opened')
                else:
                    self.assertEqual(stat.S_IMODE(os.lstat(path).st_mode), 0o600)
                self.assertEqual(privdir.acl_problems(work), [])
                out.seek(0)
                self.assertEqual(out.read(), b'real')
        finally:
            privdir.remove(work)

    def test_run_child_cannot_open_its_output_by_path(self):
        # the child itself (any process) fails to open a second handle on the output file it writes to
        code = ('try:\n    open("out.txt", "ab").write(b"FORGED")\n'
                'except OSError:\n    print("denied out.txt")')
        rc, data = privdir.run([sys.executable, '-I', '-c', code], 30, 1000)
        self.assertEqual(rc, 0)
        if os.name == 'nt':  # share mode 0: not even this user's second handle
            self.assertEqual(data.strip(), b'denied out.txt')
            self.assertNotIn(b'FORGED', data)
        # POSIX: the same uid may (same-user writer is no boundary); others cannot enter the 0700 dir (PrivateDir)

    def test_grandchild_outliving_a_normal_exit_leaves_no_run_dir(self):
        # link.exe -> VCTIP: a grandchild inherits stdout and outlives the child, which exits 0. Its handle keeps the
        # output file open; through our own handle the file is renamed beside the run dir and marked
        # delete-on-last-close, so the run dir goes now and the file goes with the grandchild.
        code = ('import subprocess, sys\n'
                'subprocess.Popen([sys.executable, "-I", "-c", "import time; time.sleep(5)"])\nprint("bye")')
        start = time.monotonic()
        rc, data = privdir.run([sys.executable, '-I', '-c', code], 30, 100, self.dir, cwd=str(self.dir))
        self.assertEqual((rc, data.strip()), (0, b'bye'))
        self.assertLess(time.monotonic() - start, 4.5)  # did not wait for the grandchild
        self.assertEqual([p.name for p in self.dir.glob('rhift-run-*')], [])  # the run dir went at once
        # Windows: the still-open output file was moved beside it, delete-on-last-close: gone with the grandchild
        deadline = time.monotonic() + 15
        while list(self.dir.glob('rhift-out-*')) and time.monotonic() < deadline:
            time.sleep(0.2)
        self.assertEqual(sorted(p.name for p in self.dir.iterdir()), ['hang.py'])

    def test_held_dirs_reverified_around_every_child(self):
        calls = []
        real = privdir.verify_held
        privdir.verify_held = lambda: calls.append(1) or real()
        try:
            privdir.run([sys.executable, '-I', '-c', 'pass'], 30, 10)
        finally:
            privdir.verify_held = real
        self.assertEqual(len(calls), 2)


if __name__ == '__main__':
    unittest.main()

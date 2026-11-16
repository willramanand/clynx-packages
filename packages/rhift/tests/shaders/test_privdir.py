"""rhift_shaders.privdir (H.3h review): temp dirs whose privacy is read back, not assumed, and child runs whose timeout
a grandchild holding stdout cannot stretch. No tools needed.
"""
from __future__ import annotations

import os
import signal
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


def loosen(path: str) -> None:
    """Grant Everyone (Windows) / group + other (POSIX) write on a dir: what an unfixed mkdtemp could leave."""
    if os.name == 'nt':
        subprocess.run(['icacls', path, '/grant', '*S-1-1-0:(OI)(CI)(M)'], check=True, capture_output=True)
    else:
        os.chmod(path, 0o777)


class LoosenedMkdtemp:
    """Context: tempfile.mkdtemp (process-wide, so every caller sees it) returns a dir others may write."""

    def __enter__(self):
        self.real = tempfile.mkdtemp

        def loose(*args, **kwargs):
            path = self.real(*args, **kwargs)
            loosen(path)
            return path

        tempfile.mkdtemp = loose
        return self

    def __exit__(self, *exc):
        tempfile.mkdtemp = self.real


def kill_pid_file(path: Path) -> None:
    try:
        os.kill(int(path.read_text()), signal.SIGTERM)
    except (OSError, ValueError):
        pass


class PrivateDir(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.parent = Path(self.tmp.name).resolve()

    def tearDown(self):
        self.tmp.cleanup()

    def test_fresh_dir_reads_back_private(self):
        path = privdir.make('rhift-test-', self.parent)
        self.assertEqual(privdir.acl_problems(path), [])
        if os.name == 'nt':
            owner, user, aces = privdir._win_acl(path)
            self.assertTrue(aces, 'DACL parsed to no ACEs')
            self.assertTrue(owner.startswith('S-1-') and user.startswith('S-1-'))

    def test_loosened_dir_refused_and_removed(self):
        with LoosenedMkdtemp(), self.assertRaisesRegex(ToolchainError, 'is not private'):
            privdir.make('rhift-test-', self.parent)
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_acl_problems_names_the_grant(self):
        path = tempfile.mkdtemp(dir=self.parent)
        loosen(path)
        problems = privdir.acl_problems(Path(path))
        self.assertTrue(problems)
        self.assertIn('S-1-1-0' if os.name == 'nt' else 'group / other', ' '.join(problems))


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
            privdir.run([sys.executable, '-I', str(self.script), str(self.pid_file)], 3, 1024,
                        cwd=tempfile.gettempdir())
        self.assertLess(time.monotonic() - start, 12)  # pipes: waits for the 25 s grandchild

    def test_output_merged_and_capped(self):
        code = 'import sys; sys.stdout.write("o" * 100); sys.stdout.flush(); sys.stderr.write("E")'
        rc, data = privdir.run([sys.executable, '-I', '-c', code], 30, 10)
        self.assertEqual((rc, data), (0, b'o' * 10))
        rc, data = privdir.run([sys.executable, '-I', '-c', code + '; sys.exit(3)'], 30, 1000)
        self.assertEqual((rc, data), (3, b'o' * 100 + b'E'))


if __name__ == '__main__':
    unittest.main()

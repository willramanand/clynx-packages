"""Private temp dirs + bounded child runs (H.3h review): shared by snapshot.py, compile.py and
tools/bindings/sdk_snapshot.py.

`make()`: `mkdtemp`, then the dir is pinned and its access read back, never assumed.
- Windows: a handle to the dir is opened WITHOUT FILE_SHARE_DELETE and held until `remove()`, so nobody (a holder of
  FILE_DELETE_CHILD on %TEMP% included) can rename or delete the dir while it is in use: the path keeps naming our
  dir. Through that handle: owner must be this process's user (or Administrators, an elevated token's default owner),
  every allow ACE that grants a write / delete / owner / DACL right must name SYSTEM, Administrators, OWNER RIGHTS,
  CREATOR OWNER or that owner; NULL DACL, other ACE types, a reparse point, a non-directory or a non-empty dir ->
  refused. (A dir swapped in between mkdtemp and the open is owned by the swapper -> refused.) Owner-only DACLs come
  from `mkdtemp` only on Pythons with the CVE-2024-4030 fix (3.13+), and the gate's Get-Python accepts any Python 3.
- POSIX: the parent must be sticky or writable by its owner only, and owned by us or root (else another user could
  rename our dir away); the dir must be ours (uid), mode without group / other bits, a real empty directory.
`verify_held()` re-checks every held dir's identity (volume + file ID / st_dev + st_ino) by path; `run()` calls it
before the child starts and after it exits, i.e. before every exec and every read-back.

`run()`: child stdout + stderr go to a file, not pipes. With pipes, `subprocess.run(timeout=)` waits in communicate()
until every handle to the pipe closes, so a grandchild that inherited stdout (link.exe -> VCTIP) holds the timeout
open past its deadline; with a file the wait is on the child process only. The file lives in its own private dir and
(Windows) is opened with share mode 0, so no second handle can write forged output into it. Output read back capped.
"""
from __future__ import annotations

import os
import shutil
import stat
import subprocess
import tempfile
from pathlib import Path

from . import ToolchainError

# Allow-ACE rights that let a principal change what is in the dir or who may: FILE_WRITE_DATA / ADD_FILE,
# FILE_APPEND_DATA / ADD_SUBDIRECTORY, FILE_WRITE_EA, FILE_DELETE_CHILD, FILE_WRITE_ATTRIBUTES, DELETE, WRITE_DAC,
# WRITE_OWNER, GENERIC_ALL, GENERIC_WRITE, MAXIMUM_ALLOWED, ACCESS_SYSTEM_SECURITY.
WRITE_RIGHTS = (0x2 | 0x4 | 0x10 | 0x40 | 0x100 | 0x10000 | 0x40000 | 0x80000 | 0x10000000 | 0x40000000
                | 0x02000000 | 0x01000000)
ADMINS = 'S-1-5-32-544'
TRUSTED_SIDS = {'S-1-5-18', ADMINS, 'S-1-3-4', 'S-1-3-0'}  # SYSTEM, Administrators, OWNER RIGHTS, CREATOR OWNER
ACCESS_ALLOWED, ACCESS_DENIED = 0, 1

_HELD: dict = {}  # str(path) -> (os handle or None, identity)


class _Win:
    """ctypes bindings, loaded once on Windows."""

    def __init__(self):
        import ctypes
        from ctypes import wintypes
        self.ctypes, self.wintypes = ctypes, wintypes
        self.advapi = advapi = ctypes.WinDLL('advapi32', use_last_error=True)
        self.kernel = kernel = ctypes.WinDLL('kernel32', use_last_error=True)
        PSID = ctypes.c_void_p
        kernel.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p,
                                       wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE]
        kernel.CreateFileW.restype = wintypes.HANDLE
        kernel.CloseHandle.argtypes = [wintypes.HANDLE]
        kernel.GetCurrentProcess.restype = wintypes.HANDLE
        kernel.LocalFree.argtypes = [ctypes.c_void_p]
        kernel.SetFileInformationByHandle.argtypes = [wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD]
        self.ntdll = ctypes.WinDLL('ntdll')
        self.ntdll.NtResumeProcess.argtypes = [wintypes.HANDLE]
        self.ntdll.NtResumeProcess.restype = ctypes.c_long
        kernel.CreateJobObjectW.argtypes = [ctypes.c_void_p, wintypes.LPCWSTR]
        kernel.CreateJobObjectW.restype = wintypes.HANDLE
        kernel.AssignProcessToJobObject.argtypes = [wintypes.HANDLE, wintypes.HANDLE]
        kernel.TerminateJobObject.argtypes = [wintypes.HANDLE, wintypes.UINT]
        kernel.QueryInformationJobObject.argtypes = [wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD,
                                                     ctypes.c_void_p]

        class FileInfo(ctypes.Structure):
            _fields_ = [('attrs', wintypes.DWORD), ('t0', wintypes.FILETIME), ('t1', wintypes.FILETIME),
                        ('t2', wintypes.FILETIME), ('volume', wintypes.DWORD), ('size_hi', wintypes.DWORD),
                        ('size_lo', wintypes.DWORD), ('links', wintypes.DWORD), ('index_hi', wintypes.DWORD),
                        ('index_lo', wintypes.DWORD)]

        self.FileInfo = FileInfo
        kernel.GetFileInformationByHandle.argtypes = [wintypes.HANDLE, ctypes.POINTER(FileInfo)]
        advapi.GetSecurityInfo.argtypes = [wintypes.HANDLE, ctypes.c_int, wintypes.DWORD, ctypes.POINTER(PSID),
                                           ctypes.POINTER(PSID), ctypes.POINTER(ctypes.c_void_p),
                                           ctypes.POINTER(ctypes.c_void_p), ctypes.POINTER(ctypes.c_void_p)]
        advapi.GetSecurityInfo.restype = wintypes.DWORD
        advapi.ConvertSidToStringSidW.argtypes = [PSID, ctypes.POINTER(wintypes.LPWSTR)]
        advapi.GetAce.argtypes = [ctypes.c_void_p, wintypes.DWORD, ctypes.POINTER(ctypes.c_void_p)]
        advapi.OpenProcessToken.argtypes = [wintypes.HANDLE, wintypes.DWORD, ctypes.POINTER(wintypes.HANDLE)]
        advapi.GetTokenInformation.argtypes = [wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD,
                                               ctypes.POINTER(wintypes.DWORD)]
        self._user = None

    def error(self, what: str) -> ToolchainError:
        return ToolchainError(f'{what} failed (Windows error {self.ctypes.get_last_error()})')

    def open(self, path, access: int, share: int, disposition: int, flags: int) -> int:
        handle = self.kernel.CreateFileW(str(path), access, share, None, disposition, flags, None)
        if handle is None or handle == self.wintypes.HANDLE(-1).value:
            raise self.error(f'{path}: CreateFile')
        return handle

    def open_dir(self, path, pin: bool) -> int:
        """Directory handle (the reparse point itself, never its target). pin: no FILE_SHARE_DELETE + list access
        (sharing is only enforced for data access), so rename / delete of the dir fail while it is open."""
        backup, reparse = 0x02000000, 0x00200000
        if pin:
            return self.open(path, 0x80000000 | 0x00020000, 0x1 | 0x2, 3, backup | reparse)  # GENERIC_READ|READ_CONTROL
        return self.open(path, 0x80 | 0x00020000, 0x7, 3, backup | reparse)  # FILE_READ_ATTRIBUTES|READ_CONTROL

    def info(self, handle) -> tuple:
        data = self.FileInfo()
        if not self.kernel.GetFileInformationByHandle(handle, self.ctypes.byref(data)):
            raise self.error('GetFileInformationByHandle')
        return data.attrs, (data.volume, data.index_hi, data.index_lo)

    def sid_text(self, sid) -> str:
        text = self.wintypes.LPWSTR()
        if not self.advapi.ConvertSidToStringSidW(sid, self.ctypes.byref(text)):
            raise self.error('ConvertSidToStringSid')
        try:
            return text.value
        finally:
            self.kernel.LocalFree(text)

    def acl(self, handle) -> tuple[str, list]:
        """(owner SID, [(ace type, mask, SID string)]) through a handle; a [None] entry for a NULL DACL."""
        ctypes = self.ctypes
        owner, dacl, descriptor = ctypes.c_void_p(), ctypes.c_void_p(), ctypes.c_void_p()
        error = self.advapi.GetSecurityInfo(handle, 1, 0x1 | 0x4, ctypes.byref(owner), None, ctypes.byref(dacl), None,
                                            ctypes.byref(descriptor))  # SE_FILE_OBJECT, OWNER | DACL
        if error:
            raise ToolchainError(f'cannot read the DACL (Windows error {error})')
        try:
            owner_sid = self.sid_text(owner)
            aces: list = []
            if not dacl.value:
                aces.append(None)
            else:
                count = ctypes.cast(dacl.value + 4, ctypes.POINTER(ctypes.c_ushort))[0]  # ACL.AceCount
                for index in range(count):
                    ace = ctypes.c_void_p()
                    if not self.advapi.GetAce(dacl, index, ctypes.byref(ace)):
                        raise self.error('GetAce')
                    ace_type = ctypes.cast(ace, ctypes.POINTER(ctypes.c_ubyte))[0]
                    mask = ctypes.cast(ace.value + 4, ctypes.POINTER(self.wintypes.DWORD))[0]
                    sid = self.sid_text(ace.value + 8) if ace_type in (ACCESS_ALLOWED, ACCESS_DENIED) else ''
                    aces.append((ace_type, mask, sid))
        finally:
            self.kernel.LocalFree(descriptor)
        return owner_sid, aces

    def user(self) -> str:
        if self._user is None:
            ctypes, wintypes = self.ctypes, self.wintypes
            token = wintypes.HANDLE()
            if not self.advapi.OpenProcessToken(self.kernel.GetCurrentProcess(), 0x0008, ctypes.byref(token)):
                raise self.error('OpenProcessToken')
            try:
                size = wintypes.DWORD()
                self.advapi.GetTokenInformation(token, 1, None, 0, ctypes.byref(size))  # TokenUser: size probe
                buffer = ctypes.create_string_buffer(size.value)
                if not self.advapi.GetTokenInformation(token, 1, buffer, size, ctypes.byref(size)):
                    raise self.error('GetTokenInformation')
                self._user = self.sid_text(ctypes.cast(buffer, ctypes.POINTER(ctypes.c_void_p))[0])
            finally:
                self.kernel.CloseHandle(token)
        return self._user


_win = _Win() if os.name == 'nt' else None


def judge_acl(owner_sid: str, user_sid: str, aces: list) -> list[str]:
    """Windows policy: why a dir with this owner / DACL is not private to `user_sid` ([] = private)."""
    problems = []
    if owner_sid not in (user_sid, ADMINS):
        problems.append(f'owned by {owner_sid}, not {user_sid}')
    trusted = TRUSTED_SIDS | {user_sid}
    for ace in aces:
        if ace is None:
            problems.append('NULL DACL (everyone has full access)')
        elif ace[0] == ACCESS_DENIED:
            continue
        elif ace[0] != ACCESS_ALLOWED:
            problems.append(f'ACE type {ace[0]} (not a plain allow / deny ACE)')
        elif ace[1] & WRITE_RIGHTS and ace[2] not in trusted:
            problems.append(f'{ace[2]} granted write rights 0x{ace[1]:08x}')
    return problems


def judge_posix(info: os.stat_result, parent: os.stat_result, uid: int) -> list[str]:
    """POSIX policy: why a dir (lstat) under `parent` (stat) is not private to `uid` ([] = private)."""
    problems = []
    if not stat.S_ISDIR(info.st_mode):
        problems.append('not a plain directory')
    if info.st_uid != uid:
        problems.append(f'owned by uid {info.st_uid}, not {uid}')
    if info.st_mode & 0o077:
        problems.append(f'mode {stat.S_IMODE(info.st_mode):o} grants group / other access')
    if parent.st_uid not in (uid, 0):
        problems.append(f'parent owned by uid {parent.st_uid}')
    if parent.st_mode & 0o022 and not parent.st_mode & stat.S_ISVTX:
        problems.append(f'parent mode {stat.S_IMODE(parent.st_mode):o}: others may rename entries (not sticky)')
    return problems


def _handle_problems(handle) -> list[str]:
    attrs, _ = _win.info(handle)
    problems = []
    if not attrs & 0x10 or attrs & 0x400:  # FILE_ATTRIBUTE_DIRECTORY, FILE_ATTRIBUTE_REPARSE_POINT
        problems.append(f'not a plain directory (attributes 0x{attrs:x})')
    owner_sid, aces = _win.acl(handle)
    return problems + judge_acl(owner_sid, _win.user(), aces)


def acl_problems(path: Path) -> list[str]:
    """Why `path` is not private to this user ([] = private)."""
    if os.name != 'nt':
        return judge_posix(os.lstat(path), os.stat(Path(path).parent), os.getuid())
    handle = _win.open_dir(path, pin=False)
    try:
        return _handle_problems(handle)
    finally:
        _win.kernel.CloseHandle(handle)


def make(prefix: str, parent: Path | None = None) -> Path:
    """Fresh empty dir only this user (+ SYSTEM / Administrators) can write, pinned (Windows: held handle) until
    `remove()`. Refused -> removed, raises ToolchainError."""
    path = Path(tempfile.mkdtemp(prefix=prefix, dir=parent)).resolve()
    handle = None
    try:
        if os.name == 'nt':
            handle = _win.open_dir(path, pin=True)  # from here on the path cannot be renamed away
            problems = _handle_problems(handle)
            identity = _win.info(handle)[1]
        else:
            info = os.lstat(path)
            problems = judge_posix(info, os.stat(path.parent), os.getuid())
            identity = (info.st_dev, info.st_ino)
        if not problems:
            with os.scandir(path) as entries:
                if any(entries):
                    problems.append('not empty')
    except BaseException:
        _drop(path, handle)
        raise
    if problems:
        _drop(path, handle)
        raise ToolchainError(f'temp dir {path} is not private ({"; ".join(problems)}); refusing to use it '
                             f'(a Python with the CVE-2024-4030 fix gives owner-only temp dirs on Windows)')
    _HELD[str(path)] = (handle, identity)
    return path


def _drop(path: Path, handle) -> None:
    """Refused / failed dir: only an empty dir (or bare link) goes, never a tree that may be someone else's."""
    if handle is not None:
        _win.kernel.CloseHandle(handle)
    try:
        os.rmdir(path)
    except OSError:
        pass


def verify(path: Path) -> None:
    """The held dir `path` still names the same directory (it was not renamed / replaced)."""
    handle, identity = _HELD[str(path)]
    if os.name == 'nt':
        probe = _win.open_dir(path, pin=False)
        try:
            now = _win.info(probe)[1]
        finally:
            _win.kernel.CloseHandle(probe)
    else:
        info = os.lstat(path)
        now = (info.st_dev, info.st_ino)
    if now != identity:
        raise ToolchainError(f'temp dir {path} was replaced while in use')


def verify_held() -> None:
    for path in list(_HELD):
        verify(Path(path))


def remove(path: Path, ignore_errors: bool = False) -> None:
    """Delete the dir's contents while it is still pinned (the path cannot have been swapped), then release the pin
    and remove the (now empty) dir itself with a plain rmdir: a swap after the release can cost nothing but an
    empty dir."""
    entry = _HELD.pop(str(path), None)
    try:
        try:
            with os.scandir(path) as entries:
                children = list(entries)
            for child in children:
                if not child.is_dir(follow_symlinks=False):
                    os.unlink(child.path)
                elif getattr(child, 'is_junction', lambda: False)():  # the link itself, never its target
                    os.rmdir(child.path)
                else:
                    shutil.rmtree(child.path)
        finally:
            if entry is not None and entry[0] is not None:
                _win.kernel.CloseHandle(entry[0])
        os.rmdir(path)
    except OSError:
        if not ignore_errors:
            raise


def _open_output(directory: Path):
    """Exclusive output file in a held private dir: Windows share mode 0 (no second handle of any kind that reads,
    writes or deletes), POSIX O_EXCL | O_NOFOLLOW 0600. Returns (binary file object, path)."""
    path = directory / 'out.txt'
    if os.name == 'nt':
        import msvcrt
        handle = _win.open(path, 0x80000000 | 0x40000000 | 0x10000, 0, 1, 0x100)  # GENERIC_READ|WRITE|DELETE,
        # no sharing, CREATE_NEW, FILE_ATTRIBUTE_TEMPORARY
        fd = msvcrt.open_osfhandle(handle, os.O_RDWR | os.O_BINARY)
    else:
        fd = os.open(path, os.O_RDWR | os.O_CREAT | os.O_EXCL | getattr(os, 'O_NOFOLLOW', 0), 0o600)
    return os.fdopen(fd, 'w+b'), path


def run(argv: list, timeout: int, limit: int, parent: Path | None = None, **kwargs) -> tuple[int, bytes]:
    """Run argv (no shell, stdin closed) with stdout + stderr into an exclusive file in a fresh private dir (under
    `parent`, default the temp dir; also the child's cwd unless `cwd` is given); the timeout waits on the child only.
    Every held dir is re-verified before the child starts and after it exits. Returns (rc, first `limit` output
    bytes). TimeoutExpired propagates (child killed)."""
    work = make('rhift-run-', parent)
    try:
        kwargs.setdefault('cwd', str(work))
        out, path = _open_output(work)
        with out:
            verify_held()
            rc = _run_tree(argv, out, timeout, kwargs)
            verify_held()
            out.seek(0)
            data = out.read(limit)
            _unlink_open(out, path)  # a grandchild may still hold it open: the name goes now, the dir can go
            return rc, data
    finally:
        remove(work, ignore_errors=True)


def _unlink_open(out, path: Path) -> None:
    """Remove the output file's name while handles (ours, an outliving grandchild's) are still open."""
    if os.name != 'nt':
        os.unlink(path)
        return
    # A grandchild's inherited handle is a duplicate of our file object, so even POSIX-semantics delete waits for
    # it. Instead the file is renamed (through our handle) next to the run dir, then marked delete-on-last-close:
    # the run dir empties now, the file vanishes when the grandchild lets go. Share mode 0 still holds over there.
    import msvcrt
    import secrets
    ctypes = _win.ctypes
    handle = msvcrt.get_osfhandle(out.fileno())
    target = str(Path(path).parent.parent / f'rhift-out-{secrets.token_hex(8)}.tmp')
    name = ctypes.create_unicode_buffer(target)
    offset = ctypes.sizeof(ctypes.c_void_p) * 2 + 4  # FILE_RENAME_INFO: Flags (padded), RootDirectory, length
    buffer = ctypes.create_string_buffer(offset + ctypes.sizeof(name))
    ctypes.cast(ctypes.addressof(buffer) + offset - 4, ctypes.POINTER(ctypes.c_uint32))[0] = len(target) * 2
    ctypes.memmove(ctypes.addressof(buffer) + offset, name, ctypes.sizeof(name))
    _win.kernel.SetFileInformationByHandle(handle, 3, buffer, len(buffer))  # FileRenameInfo; on failure: stays
    delete = ctypes.c_ubyte(1)  # FileDispositionInfo: gone with the last handle (ours or a grandchild's)
    _win.kernel.SetFileInformationByHandle(handle, 4, ctypes.byref(delete), 1)


def _run_tree(argv: list, out, timeout: int, kwargs: dict) -> int:
    """Start argv in its own process tree (Windows: job object, child created suspended so nothing escapes before it
    is assigned; POSIX: own session). Timeout -> the whole tree is killed (grandchildren too: none keeps the output
    file / cwd open, so the run dir can be removed) and TimeoutExpired raised. A normal exit leaves descendants
    alone (mspdbsrv may serve later compiles)."""
    common = dict(stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT, shell=False, **kwargs)
    if os.name != 'nt':
        proc = subprocess.Popen(argv, start_new_session=True, **common)
        try:
            return proc.wait(timeout)
        except subprocess.TimeoutExpired:
            try:
                os.killpg(proc.pid, 9)
            except OSError:
                pass
            proc.wait()
            raise
    kernel, ctypes = _win.kernel, _win.ctypes
    job = kernel.CreateJobObjectW(None, None)
    if not job:
        raise _win.error('CreateJobObject')
    try:
        proc = subprocess.Popen(argv, creationflags=0x4, **common)  # CREATE_SUSPENDED
        if not kernel.AssignProcessToJobObject(job, int(proc._handle)):
            error = _win.error('AssignProcessToJobObject')
            proc.kill()
            proc.wait()
            raise error
        if _win.ntdll.NtResumeProcess(int(proc._handle)):
            proc.kill()
            proc.wait()
            raise ToolchainError(f'{argv[0]}: NtResumeProcess failed')
        try:
            return proc.wait(timeout)
        except subprocess.TimeoutExpired:
            kernel.TerminateJobObject(job, 1)
            proc.wait()
            _wait_job_empty(job, 10)
            raise
    finally:
        kernel.CloseHandle(job)


def _wait_job_empty(job, seconds: float) -> None:
    """Until no process of the job is alive (TerminateJobObject does not wait), at most `seconds`."""
    import time
    ctypes = _win.ctypes
    info = (ctypes.c_ubyte * 48)()  # JOBOBJECT_BASIC_ACCOUNTING_INFORMATION, ActiveProcesses at offset 40
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if not _win.kernel.QueryInformationJobObject(job, 1, info, 48, None):
            return
        if ctypes.cast(ctypes.addressof(info) + 40, ctypes.POINTER(ctypes.c_uint32))[0] == 0:
            return
        time.sleep(0.05)

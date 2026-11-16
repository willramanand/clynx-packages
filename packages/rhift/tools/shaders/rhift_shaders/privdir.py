"""Private temp dirs + bounded child runs (H.3h review): shared by snapshot.py and tools/bindings/sdk_snapshot.py.

`make()`: `mkdtemp`, then the access actually granted is read back, never assumed. POSIX: owned by us, mode without
group / other bits. Windows: owner-only DACLs come from `mkdtemp` only on Pythons with the CVE-2024-4030 fix (3.13+,
backports), and the gate's Get-Python accepts any Python 3, so the dir's DACL is read (GetNamedSecurityInfoW) and every
allow ACE that grants any write / delete / owner / DACL right must name SYSTEM, Administrators, OWNER RIGHTS, the
dir's owner or this process's user; a NULL DACL or any other ACE type that can grant -> refused, dir removed.

`run()`: child stdout + stderr go to an anonymous temp file, not pipes. With pipes, `subprocess.run(timeout=)` waits in
communicate() until every handle to the pipe closes, so a grandchild that inherited stdout (link.exe -> VCTIP) holds
the timeout open past its deadline; with a file the wait is on the child process only. Output read back capped.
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
TRUSTED_SIDS = {'S-1-5-18', 'S-1-5-32-544', 'S-1-3-4', 'S-1-3-0'}  # SYSTEM, Administrators, OWNER RIGHTS, CREATOR OWNER
ACCESS_ALLOWED, ACCESS_DENIED = 0, 1


def _win_acl(path: Path) -> tuple[str, str, list]:
    """(owner SID, process user SID, [(ace type, mask, SID string)]) of a dir; [None] entry for a NULL DACL."""
    import ctypes
    from ctypes import wintypes

    advapi = ctypes.WinDLL('advapi32', use_last_error=True)
    kernel = ctypes.WinDLL('kernel32', use_last_error=True)
    PSID = ctypes.c_void_p
    advapi.GetNamedSecurityInfoW.argtypes = [wintypes.LPCWSTR, ctypes.c_int, wintypes.DWORD, ctypes.POINTER(PSID),
                                             ctypes.POINTER(PSID), ctypes.POINTER(ctypes.c_void_p),
                                             ctypes.POINTER(ctypes.c_void_p), ctypes.POINTER(ctypes.c_void_p)]
    advapi.GetNamedSecurityInfoW.restype = wintypes.DWORD
    advapi.ConvertSidToStringSidW.argtypes = [PSID, ctypes.POINTER(wintypes.LPWSTR)]
    advapi.GetAce.argtypes = [ctypes.c_void_p, wintypes.DWORD, ctypes.POINTER(ctypes.c_void_p)]
    advapi.OpenProcessToken.argtypes = [wintypes.HANDLE, wintypes.DWORD, ctypes.POINTER(wintypes.HANDLE)]
    advapi.GetTokenInformation.argtypes = [wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD,
                                           ctypes.POINTER(wintypes.DWORD)]
    kernel.GetCurrentProcess.restype = wintypes.HANDLE
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    kernel.LocalFree.argtypes = [ctypes.c_void_p]

    def sid_text(sid) -> str:
        text = wintypes.LPWSTR()
        if not advapi.ConvertSidToStringSidW(sid, ctypes.byref(text)):
            raise ToolchainError(f'{path}: ConvertSidToStringSid failed ({ctypes.get_last_error()})')
        try:
            return text.value
        finally:
            kernel.LocalFree(text)

    owner, dacl, descriptor = PSID(), ctypes.c_void_p(), ctypes.c_void_p()
    owner_info, dacl_info, se_file_object = 0x1, 0x4, 1
    error = advapi.GetNamedSecurityInfoW(str(path), se_file_object, owner_info | dacl_info, ctypes.byref(owner), None,
                                         ctypes.byref(dacl), None, ctypes.byref(descriptor))
    if error:
        raise ToolchainError(f'{path}: cannot read its DACL (Windows error {error})')
    try:
        owner_sid = sid_text(owner)
        aces: list = []
        if not dacl.value:
            aces.append(None)
        else:
            class AclHeader(ctypes.Structure):
                _fields_ = [('AclRevision', ctypes.c_ubyte), ('Sbz1', ctypes.c_ubyte), ('AclSize', ctypes.c_ushort),
                            ('AceCount', ctypes.c_ushort), ('Sbz2', ctypes.c_ushort)]

            count = ctypes.cast(dacl, ctypes.POINTER(AclHeader)).contents.AceCount
            for index in range(count):
                ace = ctypes.c_void_p()
                if not advapi.GetAce(dacl, index, ctypes.byref(ace)):
                    raise ToolchainError(f'{path}: GetAce failed ({ctypes.get_last_error()})')
                ace_type = ctypes.cast(ace, ctypes.POINTER(ctypes.c_ubyte))[0]
                mask = ctypes.cast(ace.value + 4, ctypes.POINTER(wintypes.DWORD))[0]
                sid = sid_text(ace.value + 8) if ace_type in (ACCESS_ALLOWED, ACCESS_DENIED) else ''
                aces.append((ace_type, mask, sid))
    finally:
        kernel.LocalFree(descriptor)
    token = wintypes.HANDLE()
    if not advapi.OpenProcessToken(kernel.GetCurrentProcess(), 0x0008, ctypes.byref(token)):  # TOKEN_QUERY
        raise ToolchainError(f'OpenProcessToken failed ({ctypes.get_last_error()})')
    try:
        size = wintypes.DWORD()
        advapi.GetTokenInformation(token, 1, None, 0, ctypes.byref(size))  # TokenUser: size probe
        buffer = ctypes.create_string_buffer(size.value)
        if not advapi.GetTokenInformation(token, 1, buffer, size, ctypes.byref(size)):
            raise ToolchainError(f'GetTokenInformation failed ({ctypes.get_last_error()})')
        user_sid = sid_text(ctypes.cast(buffer, ctypes.POINTER(ctypes.c_void_p))[0])
    finally:
        kernel.CloseHandle(token)
    return owner_sid, user_sid, aces


def acl_problems(path: Path) -> list[str]:
    """Why `path` is not private to this user ([] = private)."""
    if os.name != 'nt':
        info = os.lstat(path)
        problems = []
        if not stat.S_ISDIR(info.st_mode):
            problems.append('not a plain directory')
        if info.st_uid != os.getuid():
            problems.append(f'owned by uid {info.st_uid}, not {os.getuid()}')
        if info.st_mode & 0o077:
            problems.append(f'mode {stat.S_IMODE(info.st_mode):o} grants group / other access')
        return problems
    owner_sid, user_sid, aces = _win_acl(path)
    trusted = TRUSTED_SIDS | {owner_sid, user_sid}
    problems = []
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


def make(prefix: str, parent: Path | None = None) -> Path:
    """Fresh dir only this user (+ SYSTEM / Administrators) can write, read back. Refused -> removed, raises."""
    path = Path(tempfile.mkdtemp(prefix=prefix, dir=parent)).resolve()
    try:
        problems = acl_problems(path)
    except BaseException:
        shutil.rmtree(path, ignore_errors=True)
        raise
    if problems:
        shutil.rmtree(path, ignore_errors=True)
        raise ToolchainError(f'temp dir {path} is not private ({"; ".join(problems)}); refusing to use it '
                             f'(a Python with the CVE-2024-4030 fix gives owner-only temp dirs on Windows)')
    return path


def run(argv: list, timeout: int, limit: int, **kwargs) -> tuple[int, bytes]:
    """Run argv (no shell, stdin closed) with stdout + stderr into an anonymous temp file; the timeout waits on the
    child only. Returns (rc, first `limit` output bytes). TimeoutExpired propagates (child killed)."""
    with tempfile.TemporaryFile(prefix='rhift-out-') as out:
        proc = subprocess.run(argv, stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT,
                              timeout=timeout, shell=False, **kwargs)
        out.seek(0)
        return proc.returncode, out.read(limit)

"""Win32 (kernel32) extern generator for the Rhift PAL (M0 step 0.2b).

One table -> two outputs, so the C3 declarations and their checks cannot drift:
  - src/pal/win32/kernel32.c3: `extern fn` declarations (C3 types) for the plain Win32 C functions the PAL uses.
  - tests/c/kernel32_check.c: C11 program cl compiles against the pinned Windows SDK. Each prototype is checked
    with `_Generic(&Fn, <exact SDK fn-pointer type>: 1)` (return + every parameter type + order + WINAPI), and each
    SDK type used is checked for size + signedness against the C3 type it maps to.
COM (D3D12/DXGI/DComp) and Vulkan stay in their own generators. Grow FUNCTIONS on demand; never hand-edit outputs.
"""
import argparse
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT_C3 = ROOT / 'src/pal/win32/kernel32.c3'
OUT_C = ROOT / 'tests/c/kernel32_check.c'

# SDK type -> (C3 type, kind). kind: 'u<N>' / 's<N>' = integer of N bytes and that signedness, 'ptr' = pointer.
TYPES = {
    'void': ('void', 'void'),
    'BOOL': ('int', 's4'),
    'BOOLEAN': ('char', 'u1'),
    'int': ('int', 's4'),
    'UINT': ('uint', 'u4'),
    'DWORD': ('uint', 'u4'),
    'SIZE_T': ('usz', 'u8'),
    'HANDLE': ('void*', 'ptr'),
    'HMODULE': ('void*', 'ptr'),
    'FARPROC': ('void*', 'ptr'),
    'LPVOID': ('void*', 'ptr'),
    'LPCVOID': ('void*', 'ptr'),
    'LPCSTR': ('char*', 'ptr'),
    'LPCCH': ('char*', 'ptr'),
    'LPCWSTR': ('ushort*', 'ptr'),
    'LPWSTR': ('ushort*', 'ptr'),
    'LPDWORD': ('uint*', 'ptr'),
    'PSRWLOCK': ('void*', 'ptr'),
    'LARGE_INTEGER *': ('long*', 'ptr'),
    'LPSECURITY_ATTRIBUTES': ('void*', 'ptr'),
    'LPOVERLAPPED': ('void*', 'ptr'),
}
# Pointee layout facts the C3 side relies on (pointer params whose pointee C3 reads or writes).
POINTEES = [('SRWLOCK', 8, 8), ('LARGE_INTEGER', 8, 8)]

# name, return type, [(param type, param name)]. Grouped by area; C3 name = snake_case(name) (C3 reserves upper
# case for types), @cname = the Win32 name.
FUNCTIONS = [
    # memory
    ('GetProcessHeap', 'HANDLE', []),
    ('HeapAlloc', 'LPVOID', [('HANDLE', 'heap'), ('DWORD', 'flags'), ('SIZE_T', 'bytes')]),
    ('HeapFree', 'BOOL', [('HANDLE', 'heap'), ('DWORD', 'flags'), ('LPVOID', 'mem')]),
    # locks + threads
    ('AcquireSRWLockExclusive', 'void', [('PSRWLOCK', 'lock')]),
    ('ReleaseSRWLockExclusive', 'void', [('PSRWLOCK', 'lock')]),
    ('TryAcquireSRWLockExclusive', 'BOOLEAN', [('PSRWLOCK', 'lock')]),
    ('GetCurrentThreadId', 'DWORD', []),
    # time
    ('QueryPerformanceCounter', 'BOOL', [('LARGE_INTEGER *', 'count')]),
    ('QueryPerformanceFrequency', 'BOOL', [('LARGE_INTEGER *', 'frequency')]),
    # wait objects
    ('CreateEventW', 'HANDLE', [('LPSECURITY_ATTRIBUTES', 'attributes'), ('BOOL', 'manual_reset'),
                                ('BOOL', 'initial_state'), ('LPCWSTR', 'name')]),
    ('SetEvent', 'BOOL', [('HANDLE', 'event')]),
    ('ResetEvent', 'BOOL', [('HANDLE', 'event')]),
    ('WaitForSingleObject', 'DWORD', [('HANDLE', 'handle'), ('DWORD', 'milliseconds')]),
    ('CloseHandle', 'BOOL', [('HANDLE', 'object')]),
    # dynamic libraries
    ('LoadLibraryExW', 'HMODULE', [('LPCWSTR', 'file_name'), ('HANDLE', 'file'), ('DWORD', 'flags')]),
    ('GetProcAddress', 'FARPROC', [('HMODULE', 'lib'), ('LPCSTR', 'proc_name')]),
    ('FreeLibrary', 'BOOL', [('HMODULE', 'lib')]),
    ('MultiByteToWideChar', 'int', [('UINT', 'code_page'), ('DWORD', 'flags'), ('LPCCH', 'multi_byte'),
                                    ('int', 'multi_byte_len'), ('LPWSTR', 'wide'), ('int', 'wide_len')]),
    # debug output + crash plumbing (SetErrorMode: test hosts only, never called by the PAL)
    ('OutputDebugStringA', 'void', [('LPCSTR', 'text')]),
    ('IsDebuggerPresent', 'BOOL', []),
    ('GetStdHandle', 'HANDLE', [('DWORD', 'std_handle')]),
    ('WriteFile', 'BOOL', [('HANDLE', 'file'), ('LPCVOID', 'buffer'), ('DWORD', 'bytes'), ('LPDWORD', 'written'),
                           ('LPOVERLAPPED', 'overlapped')]),
    ('SetErrorMode', 'UINT', [('UINT', 'mode')]),
]


def snake(name):
    return re.sub(r'(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])', '_', name).lower()


def c3_decl(name, ret, params):
    args = ', '.join(f'{TYPES[t][0]} {p}' for t, p in params)
    return f'extern fn {TYPES[ret][0]} {snake(name)}({args}) @cname("{name}");'


def c_check(name, ret, params):
    args = ', '.join(t for t, _ in params) or 'void'
    return f'_Static_assert(_Generic(&{name}, {ret} (WINAPI *)({args}): 1, default: 0), "{name} prototype");'


def type_check(sdk, c3, kind):
    if kind == 'void':
        return None
    if kind == 'ptr':
        return f'_Static_assert(sizeof({sdk}) == sizeof(void *), "{sdk} -> {c3}: pointer size");'
    sign, size = kind[0], int(kind[1:])
    rel = '<' if sign == 's' else '>'
    return (f'_Static_assert(sizeof({sdk}) == {size} && ({sdk})-1 {rel} 0, '
            f'"{sdk} -> {c3}: {size}-byte {"signed" if sign == "s" else "unsigned"}");')


def generate():
    used = sorted({t for _, r, ps in FUNCTIONS for t in [r] + [p for p, _ in ps]})
    missing = [t for t in used if t not in TYPES]
    if missing:
        raise SystemExit(f'unmapped Win32 types: {missing}')
    c3 = ['// GENERATED by tools/bindings/win32.py; do not edit. Checked by tests/c/kernel32_check.c (cl vs pinned SDK).',
          '// Plain Win32 C functions used by the PAL; only src/pal/win32/ may import this module.',
          'module rhift::pal::kernel32 @feat(WIN32);', '']
    c3 += [c3_decl(*f) for f in FUNCTIONS]
    cc = ['/* GENERATED by tools/bindings/win32.py; do not edit. cl /std:c11 against the pinned SDK: every Win32',
          '   prototype in src/pal/win32/kernel32.c3 matches the SDK exactly, every SDK type matches its C3 mapping. */',
          '#define WIN32_LEAN_AND_MEAN', '#include <windows.h>', '#include <stdio.h>', '']
    cc += [c for t in used if (c := type_check(t, *TYPES[t]))]
    cc += [f'_Static_assert(sizeof({n}) == {s} && _Alignof({n}) == {a}, "{n} layout");' for n, s, a in POINTEES]
    cc += [''] + [c_check(*f) for f in FUNCTIONS]
    cc += ['', 'int main(void)', '{',
           f'    puts("kernel32_check: {len(FUNCTIONS)} prototypes, {len(used)} types match SDK");',
           '    return 0;', '}']
    return {OUT_C3: '\n'.join(c3) + '\n', OUT_C: '\n'.join(cc) + '\n'}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true', help='fail if committed output differs')
    args = parser.parse_args()
    for path, content in generate().items():
        if args.check:
            if not path.exists() or path.read_bytes() != content.encode('utf-8'):
                raise SystemExit(f'generated file differs: {path.relative_to(ROOT)} (run tools/bindings/win32.py)')
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding='utf-8', newline='\n')
    print('win32 bindings verified' if args.check else 'win32 bindings generated')


if __name__ == '__main__':
    main()

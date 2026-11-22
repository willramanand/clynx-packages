"""Win32 (kernel32) extern generator for the Rhift PAL (M0 step 0.2b).

One table -> two outputs, so the C3 declarations and their checks cannot drift:
  - src/pal/win32/kernel32.c3: `extern fn` declarations (C3 types) for the plain Win32 C functions the PAL uses.
  - tests/c/kernel32_check.c: C11 program cl compiles against the pinned Windows SDK. Each prototype is checked
    with `_Generic(&Fn, <exact SDK fn-pointer type>: 1)` (return + every parameter type + order + WINAPI), and each
    SDK type used is checked for size + signedness against its kind (and, for typed pointers, the pointee's).
  The C3 side of the same table is checked too: kernel32.c3 carries `$assert`s that each mapped C3 type (and
  pointee) has the kind's size + signedness, so a wrong C3 mapping fails the C3 build, a wrong kind fails cl.
COM (D3D12/DXGI/DComp) and Vulkan stay in their own generators. Grow FUNCTIONS on demand; never hand-edit outputs.
"""
import argparse
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT_C3 = ROOT / 'src/pal/win32/kernel32.c3'
OUT_C = ROOT / 'tests/c/kernel32_check.c'

# SDK type -> (C3 type, kind, pointee). kind: 'u<N>' / 's<N>' = integer of N bytes and that signedness,
# 'x<N>' = N bytes, signedness irrelevant (byte strings), 'ptr' = pointer. pointee = (SDK pointee type, kind) for
# typed C3 pointers (C3 reads / writes through them); None for void* (opaque to C3, layout via POINTEES).
TYPES = {
    'void': ('void', 'void', None),
    'BOOL': ('int', 's4', None),
    'BOOLEAN': ('char', 'u1', None),
    'int': ('int', 's4', None),
    'UINT': ('uint', 'u4', None),
    'DWORD': ('uint', 'u4', None),
    'SIZE_T': ('usz', 'u8', None),
    'HANDLE': ('void*', 'ptr', None),
    'HMODULE': ('void*', 'ptr', None),
    'FARPROC': ('void*', 'ptr', None),
    'LPVOID': ('void*', 'ptr', None),
    'LPCVOID': ('void*', 'ptr', None),
    'LPCSTR': ('char*', 'ptr', ('CHAR', 'x1')),
    'LPCCH': ('char*', 'ptr', ('CHAR', 'x1')),
    'LPCWSTR': ('ushort*', 'ptr', ('WCHAR', 'u2')),
    'LPWSTR': ('ushort*', 'ptr', ('WCHAR', 'u2')),
    'LPDWORD': ('uint*', 'ptr', ('DWORD', 'u4')),
    'PSRWLOCK': ('void*', 'ptr', None),
    'LARGE_INTEGER *': ('long*', 'ptr', ('LONGLONG', 's8')),  # QuadPart
    'HMODULE *': ('void*', 'ptr', None),  # C3 writes one HMODULE (void*) through it: layout via POINTEES
    'LPSECURITY_ATTRIBUTES': ('void*', 'ptr', None),
    'LPOVERLAPPED': ('void*', 'ptr', None),
}
# Pointee layout facts the C3 side relies on (pointer params whose pointee C3 reads or writes).
POINTEES = [('SRWLOCK', 8, 8), ('LARGE_INTEGER', 8, 8), ('HMODULE', 8, 8)]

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
    ('TlsAlloc', 'DWORD', []),
    ('TlsFree', 'BOOL', [('DWORD', 'index')]),
    ('TlsGetValue', 'LPVOID', [('DWORD', 'index')]),
    ('TlsSetValue', 'BOOL', [('DWORD', 'index'), ('LPVOID', 'value')]),
    # time
    ('QueryPerformanceCounter', 'BOOL', [('LARGE_INTEGER *', 'count')]),
    ('QueryPerformanceFrequency', 'BOOL', [('LARGE_INTEGER *', 'frequency')]),
    ('Sleep', 'void', [('DWORD', 'milliseconds')]),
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
    ('GetModuleHandleExW', 'BOOL', [('DWORD', 'flags'), ('LPCWSTR', 'module_name'), ('HMODULE *', 'out_module')]),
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


def int_kind(kind):
    return kind[0], int(kind[1:])


def type_check(sdk, c3, kind, pointee):
    """C side: the SDK type (+ pointee) has the kind."""
    if kind == 'void':
        return []
    if kind == 'ptr':
        out = [f'_Static_assert(sizeof({sdk}) == sizeof(void *), "{sdk} -> {c3}: pointer size");']
        if pointee:
            name, pk = pointee
            sign, size = int_kind(pk)
            out.append(f'_Static_assert(sizeof(*({sdk})0) == {size} && sizeof({name}) == {size}, "{sdk} pointee {name}: {size} byte(s)");')
            if sign != 'x':
                rel = '<' if sign == 's' else '>'
                out.append(f'_Static_assert(({name})-1 {rel} 0, "{sdk} pointee {name}: {"signed" if sign == "s" else "unsigned"}");')
        return out
    sign, size = int_kind(kind)
    rel = '<' if sign == 's' else '>'
    return [f'_Static_assert(sizeof({sdk}) == {size} && ({sdk})-1 {rel} 0, '
            f'"{sdk} -> {c3}: {size}-byte {"signed" if sign == "s" else "unsigned"}");']


def c3_int_assert(c3, kind, what):
    sign, size = int_kind(kind)
    cond = f'{c3}::size == {size}'
    if sign == 's':
        cond += f' && {c3}::min < 0'
    elif sign == 'u':
        cond += f' && {c3}::min == 0'
    return f'$assert {cond} : "{what}";'


def c3_type_check(sdk, c3, kind, pointee):
    """C3 side: the mapped C3 type (+ pointee) has the same kind."""
    if kind == 'void':
        return [] if c3 == 'void' else [f'$assert false : "{sdk}: void must map to void";']
    if kind == 'ptr':
        if not c3.endswith('*'):
            raise SystemExit(f'{sdk}: pointer kind needs a C3 pointer type, got {c3}')
        out = [f'$assert {c3}::size == 8 : "{sdk} -> {c3}: pointer size";']
        target = c3[:-1]
        if pointee:
            out.append(c3_int_assert(target, pointee[1], f'{sdk} -> {c3}: pointee {pointee[0]}'))
        elif target != 'void':
            raise SystemExit(f'{sdk}: typed C3 pointer {c3} needs a pointee kind')
        return out
    return [c3_int_assert(c3, kind, f'{sdk} -> {c3}')]


def generate():
    used = sorted({t for _, r, ps in FUNCTIONS for t in [r] + [p for p, _ in ps]})
    missing = [t for t in used if t not in TYPES]
    if missing:
        raise SystemExit(f'unmapped Win32 types: {missing}')
    c3 = ['// GENERATED by tools/bindings/win32.py; do not edit. Checked by tests/c/kernel32_check.c (cl vs pinned SDK).',
          '// Plain Win32 C functions used by the PAL; only src/pal/win32/ may import this module.',
          'module rhift::pal::kernel32 @feat(WIN32);', '']
    c3 += ['// Type map facts (same table as the cl check): each C3 type has the size + signedness of its SDK type.']
    c3 += [a for t in used for a in c3_type_check(t, *TYPES[t])]
    c3 += [''] + [c3_decl(*f) for f in FUNCTIONS]
    cc = ['/* GENERATED by tools/bindings/win32.py; do not edit. cl /std:c11 against the pinned SDK: every Win32',
          '   prototype in src/pal/win32/kernel32.c3 matches the SDK exactly, every SDK type matches its C3 mapping. */',
          '#define WIN32_LEAN_AND_MEAN', '#include <windows.h>', '#include <stdio.h>', '']
    cc += [c for t in used for c in type_check(t, *TYPES[t])]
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

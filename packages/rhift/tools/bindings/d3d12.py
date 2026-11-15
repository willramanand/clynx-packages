"""D3D12/DXGI binding generator prototype (M0 step 0.1).

Reads hash-pinned Windows SDK headers, selects an allowlist of COM interfaces/methods, exported functions,
enum constants and structs, and emits a C3 module (slots, IIDs, fn-pointer signatures, layout asserts) plus a C
check program that cl compiles against the same SDK headers (vtable offsets, struct layout, enum values, IIDs).

Vtable slots come from the C `typedef struct <I>Vtbl` blocks (already flattened in ABI order). Each slot is one
DECLSPEC_XFGVIRT marker; struct-returning methods carry `#if !defined(_WIN32)` / `#else` twins, and the `#else`
(_WIN32 ABI: hidden return pointer) form is taken. Never hand-write slots: grow this into 0.4.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SDK_PIN = json.loads((ROOT / 'dependencies.json').read_text(encoding='utf-8'))['windows_sdk']
SDK_VERSION = SDK_PIN['version']
SDK = Path(SDK_PIN['root']) / 'Include' / SDK_VERSION
HEADERS = {
    'um/d3dcommon.h': '1eae450a81bc357709f07feb724ca5813dde3c3fd8bb44f603f2172ae9e43b04',
    'um/d3d12.h': 'f8dea334693a9b57aaecd297af6af478b611b9b9a0b2cbfcfe8e04a521209492',
    'shared/dxgi.h': '4b983ac75717296191a5faef4a87ff0b02b0e8d6202cd5af85bf75accea2cbbe',
    'shared/dxgi1_2.h': '437968928ac29f1b5facb43035b89e85d2ac605f57bdbd354af94d57d9b3c31a',
    'shared/dxgi1_3.h': '481308a20158c062d70fee7801a23d390827ddfe2b40d792cdb31d532650db99',
    'shared/dxgi1_4.h': '69f8a3028afe3560fbb026dbdc3dfa923e17d4a8bfe93173a1737a522fd95e11',
}
INTERFACES = {
    'IDXGIFactory4': ['EnumWarpAdapter'],
    'IDXGIAdapter1': [],
    'ID3D12Device': ['CreateCommandQueue', 'CreateFence'],
    'ID3D12CommandQueue': ['Signal'],
    'ID3D12Fence': ['GetCompletedValue', 'SetEventOnCompletion'],
}
IUNKNOWN = ['AddRef', 'Release']  # shared slots, checked identical on every interface above
FUNCTIONS = {'CreateDXGIFactory2': 'create_dxgi_factory2', 'D3D12CreateDevice': 'd3d12_create_device'}  # C -> C3
ENUM_CONSTANTS = [
    'D3D_FEATURE_LEVEL_11_0',
    'D3D12_COMMAND_LIST_TYPE_DIRECT',
    'D3D12_COMMAND_QUEUE_FLAG_NONE',
    'D3D12_COMMAND_QUEUE_PRIORITY_NORMAL',
    'D3D12_FENCE_FLAG_NONE',
]
STRUCTS = ['D3D12_COMMAND_QUEUE_DESC']
OUT_C3 = ROOT / 'probes/feasibility/generated/d3d12.c3'
OUT_C = ROOT / 'probes/feasibility/generated/d3d12_check.c'

SCALARS = {  # SDK typedef -> (C3 type, size)
    'void': ('void', 0), 'UINT': ('uint', 4), 'INT': ('int', 4), 'UINT64': ('ulong', 8), 'ULONG': ('uint', 4),
    'HRESULT': ('int', 4), 'BOOL': ('int', 4), 'FLOAT': ('float', 4), 'SIZE_T': ('usz', 8), 'HANDLE': ('void*', 8),
}
SAL = re.compile(r'\b_[A-Za-z0-9_]*_\b(\s*\((?:[^()]|\([^()]*\))*\))?')


def strip_comments(text):
    return re.sub(r'//[^\n]*', '', re.sub(r'/\*.*?\*/', '', text, flags=re.S))


def split_params(text):
    parts, depth, cur = [], 0, ''
    for ch in text:
        if ch == ',' and depth == 0:
            parts.append(cur); cur = ''; continue
        depth += ch == '('; depth -= ch == ')'; cur += ch
    if cur.strip(): parts.append(cur)
    return [p.strip() for p in parts]


class Api:
    def __init__(self, sources):
        self.vtbls, self.iids, self.functions, self.enums, self.enum_types, self.structs = {}, {}, {}, {}, set(), {}
        for text in sources:
            text = strip_comments(text)
            for name, body in re.findall(r'typedef struct (\w+)Vtbl\s*\{(.*?)\}\s*\1Vtbl;', text, re.S):
                self.vtbls[name] = self.parse_vtbl(name, body)
            for guid, name in re.findall(r'MIDL_INTERFACE\("([0-9a-fA-F-]+)"\)\s*(\w+)\s*:', text):
                self.iids[name] = guid.lower()
            for ret, name, params in re.findall(r'\b(HRESULT)\s+WINAPI\s+(\w+)\s*\(([^;]*?)\)\s*;', text, re.S):
                self.functions.setdefault(name, (ret, split_params(params)))
            for ename, body in re.findall(r'typedef\s+enum\s+(\w+)\s*\{(.*?)\}\s*\w+\s*;', text, re.S):
                self.enum_types.add(ename)
                value = -1
                for item in [i.strip() for i in body.split(',') if i.strip()]:
                    m = re.fullmatch(r'(\w+)\s*(?:=\s*(.+))?', item, re.S)
                    if not m: raise RuntimeError(f'enum item not understood: {ename}: {item!r}')
                    member, expr = m.groups()
                    # None = not a literal/known member; implicit successors stay unknown. Only an allowlisted
                    # unknown constant is an error (raised at selection).
                    value = self.eval_enum(expr.strip()) if expr else (None if value is None else value + 1)
                    self.enums[member] = value
            for sname, body in re.findall(r'typedef struct (\w+)\s*\{([^{}]*)\}\s*\1\s*;', text, re.S):
                fields = []
                for decl in [d.strip() for d in body.split(';') if d.strip()]:
                    m = re.fullmatch(r'(\w+)\s+(\w+)(?:\s*\[\s*(\d+)\s*\])?', decl)
                    fields.append(m.groups() if m else None)
                self.structs[sname] = fields

    def eval_enum(self, expr):
        if re.fullmatch(r'-?(0x[0-9a-fA-F]+|\d+)', expr): return int(expr, 0)
        if expr in self.enums: return self.enums[expr]
        return None  # Not needed unless allowlisted (checked at selection).

    @staticmethod
    def parse_vtbl(name, body):
        # One slot per DECLSPEC_XFGVIRT marker; for #if !_WIN32 / #else twins keep the #else (_WIN32) form.
        body = re.sub(r'#if !defined\(_WIN32\).*?#else(.*?)#endif', r'\1', body, flags=re.S)
        if '#if' in body or '#else' in body: raise RuntimeError(f'{name}Vtbl: unhandled preprocessor block')
        chunks = re.split(r'DECLSPEC_XFGVIRT\(\s*\w+\s*,\s*(\w+)\s*\)', body)[1:]
        slots = []
        for method, decl in zip(chunks[0::2], chunks[1::2]):
            m = re.search(r'([\w\s\*]+?)\s*\(\s*STDMETHODCALLTYPE\s*\*\s*(\w+)\s*\)\s*\((.*?)\)\s*;', decl, re.S)
            if not m or m.group(2) != method: raise RuntimeError(f'{name}Vtbl: cannot parse slot {method}')
            slots.append((method, m.group(1).strip(), split_params(m.group(3))))
        if not slots or [s[0] for s in slots[:3]] != ['QueryInterface', 'AddRef', 'Release']:
            raise RuntimeError(f'{name}Vtbl: not an IUnknown-derived vtable')
        return slots


def c3_type(api, ctype, where):
    ctype = SAL.sub(' ', ctype)
    ctype = re.sub(r'\b(const|struct|CONST)\b', ' ', ctype)
    stars = ctype.count('*')
    base = ctype.replace('*', ' ').split()
    if len(base) != 1: raise RuntimeError(f'{where}: type not understood: {ctype!r}')
    base = base[0]
    if base in ('REFIID', 'REFGUID'): return 'Guid*' + '*' * stars
    if stars: return (struct_name(base) + '*' if base in STRUCTS else 'void*') + '*' * (stars - 1)
    if base in SCALARS: return SCALARS[base][0]
    if base in api.enum_types: return 'int'
    raise RuntimeError(f'{where}: unmapped by-value type {base} (extend SCALARS or the allowlist)')


def param(api, text, where):
    text = SAL.sub(' ', text).strip()
    m = re.fullmatch(r'(.*?)(\w+)', text, re.S)
    if not m or not m.group(1).strip(): raise RuntimeError(f'{where}: parameter not understood: {text!r}')
    return c3_type(api, m.group(1), where), m.group(2)


def struct_name(c):  # D3D12_COMMAND_QUEUE_DESC -> D3D12CommandQueueDesc (C3 type names need a lowercase letter)
    head, *rest = c.split('_')
    return head + ''.join(w[:1] + w[1:].lower() for w in rest)


def member_name(c): return c[:1].lower() + c[1:]


def fn_sig(api, ret, params, where, name=''):
    args = [param(api, p, where) for p in params if p.strip() != 'void']
    arglist = ', '.join(f'{t} {"self" if n == "This" else member_name(n)}' for t, n in args)
    return f'fn {c3_type(api, ret, where)}{" " + name if name else ""}({arglist})'


def guid_init(g):
    a, b, c, d, e = g.split('-')
    tail = d + e
    bytes_ = ', '.join(f'0x{tail[i:i + 2]}' for i in range(0, 16, 2))
    return f'{{ 0x{a}, 0x{b}, 0x{c}, {{ {bytes_} }} }}'


def generate():
    sources = []
    for rel, digest in HEADERS.items():
        raw = (SDK / rel).read_bytes()
        actual = hashlib.sha256(raw).hexdigest()
        if actual != digest: raise RuntimeError(f'SDK header identity changed: {rel} sha256 {actual}')
        sources.append(raw.decode('utf-8', 'replace'))
    api = Api(sources)
    hdr = ', '.join(HEADERS)
    c3 = [f'// GENERATED by tools/bindings/d3d12.py from pinned Windows SDK {SDK_VERSION} headers; do not edit.',
          f'// Inputs: {hdr}. Microsoft SDK declarations (interface layout facts only).',
          'module rhift_probe::d3d12;', '',
          'struct Guid { uint data1; ushort data2; ushort data3; char[8] data4; }', '']
    cc = ['/* GENERATED by tools/bindings/d3d12.py; do not edit. Compiled by cl against the same SDK headers:',
          '   every generated slot, struct layout, enum value and IID must match the SDK C declarations. */',
          '#define COBJMACROS', '#include <stddef.h>', '#include <stdio.h>', '#include <string.h>',
          '#include <d3d12.h>', '#include <dxgi1_4.h>', '',
          'static int check_iid(const char *name, const IID *sdk, unsigned long d1, unsigned short d2,',
          '                     unsigned short d3, const unsigned char d4[8])',
          '{',
          '    if (sdk->Data1 == d1 && sdk->Data2 == d2 && sdk->Data3 == d3 && memcmp(sdk->Data4, d4, 8) == 0) return 0;',
          '    fprintf(stderr, "IID mismatch: %s\\n", name);',
          '    return 1;',
          '}', '']
    # Enum constants.
    for name in ENUM_CONSTANTS:
        value = api.enums.get(name)
        if value is None: raise RuntimeError(f'enum constant not found or not literal: {name}')
        c3.append(f'const int {name} = {value:#x};' if value >= 0 else f'const int {name} = {value};')
        cc.append(f'_Static_assert({name} == {value}, "{name}");')
    c3.append(''); cc.append('')
    # Structs (natural C layout; asserted both sides).
    for sname in STRUCTS:
        fields = api.structs.get(sname)
        if not fields or None in fields: raise RuntimeError(f'struct not found or not understood: {sname}')
        offset, align, members = 0, 1, []
        for ftype, fname, count in fields:
            t = c3_type(api, ftype, f'{sname}.{fname}')
            size = 4 if ftype in api.enum_types else SCALARS[ftype][1]
            offset = (offset + size - 1) // size * size
            n = int(count) if count else 1
            members.append((t if not count else f'{t}[{n}]', member_name(fname), fname, offset))
            offset += size * n; align = max(align, size)
        total = (offset + align - 1) // align * align
        cname = struct_name(sname)
        c3.append(f'struct {cname}')
        c3.append('{')
        c3 += [f'    {t} {m};' for t, m, _, _ in members]
        c3.append('}')
        c3.append(f'$assert {cname}::size == {total};')
        cc.append(f'_Static_assert(sizeof({sname}) == {total}, "{sname} size");')
        for _, m, f, off in members:
            c3.append(f'$assert $reflect({cname}.{m}).offset == {off};')
            cc.append(f'_Static_assert(offsetof({sname}, {f}) == {off}, "{sname}.{f} offset");')
        c3.append('')
    cc.append('')
    # Exported functions.
    for fname, local in FUNCTIONS.items():
        if fname not in api.functions: raise RuntimeError(f'function not found: {fname}')
        ret, params = api.functions[fname]
        c3.append(f'extern {fn_sig(api, ret, params, fname, local)} @cname("{fname}");')
    c3.append('')
    # Shared IUnknown slots: every allowlisted interface must agree on index + signature; asserted per interface.
    for method in IUNKNOWN:
        forms = set()
        for iface in INTERFACES:
            if iface not in api.vtbls: raise RuntimeError(f'interface not found: {iface}')
            names = [s[0] for s in api.vtbls[iface]]
            if names.count(method) != 1: raise RuntimeError(f'{iface}.{method}: found {names.count(method)} slots')
            index = names.index(method)
            _, ret, params = api.vtbls[iface][index]
            forms.add((index, fn_sig(api, ret, params, f'{iface}.{method}')))  # `This` maps to void* self
            cc.append(f'_Static_assert(offsetof({iface}Vtbl, {method}) == {index} * sizeof(void *), '
                      f'"{iface}.{method}");')
        if len(forms) != 1: raise RuntimeError(f'IUnknown.{method} differs across interfaces: {forms}')
        index, sig = forms.pop()
        c3.append(f'const usz IUNKNOWN_{method.upper()} = {index};')
        c3.append(f'alias FnIUnknown_{method} = {sig};')
    c3.append('')
    # IIDs, slots, signatures.
    iid_checks = []
    for iface, methods in INTERFACES.items():
        if iface not in api.vtbls or iface not in api.iids: raise RuntimeError(f'interface not found: {iface}')
        slots = api.vtbls[iface]
        c3.append(f'Guid iid_{iface} = {guid_init(api.iids[iface])};')
        a, b, c, d, e = api.iids[iface].split('-')
        tail = d + e
        d4 = ', '.join(f'0x{tail[i:i + 2]}' for i in range(0, 16, 2))
        iid_checks.append(f'    {{ static const unsigned char d4[8] = {{ {d4} }}; '
                          f'failures += check_iid("{iface}", &IID_{iface}, 0x{a}ul, 0x{b}, 0x{c}, d4); }}')
        names = [s[0] for s in slots]
        for method in methods:
            if names.count(method) != 1: raise RuntimeError(f'{iface}.{method}: found {names.count(method)} slots')
            index = names.index(method)
            _, ret, params = slots[index]
            const = f'{iface.upper()}_{method.upper()}'
            c3.append(f'const usz {const} = {index};')
            c3.append(f'alias Fn{iface}_{method} = {fn_sig(api, ret, params, f"{iface}.{method}")};')
            cc.append(f'_Static_assert(offsetof({iface}Vtbl, {method}) == {index} * sizeof(void *), "{const}");')
        c3.append('')
    cc += ['', 'int main(void)', '{', '    int failures = 0;'] + iid_checks + [
        '    if (failures) return 1;',
        f'    puts("d3d12_check: {sum(len(m) for m in INTERFACES.values()) + len(IUNKNOWN) * len(INTERFACES)} slots, {len(STRUCTS)} structs, '
        f'{len(ENUM_CONSTANTS)} enums, {len(INTERFACES)} IIDs match SDK");',
        '    return 0;', '}']
    return {OUT_C3: '\n'.join(c3).rstrip() + '\n', OUT_C: '\n'.join(cc) + '\n'}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true', help='fail if committed output differs')
    args = parser.parse_args()
    for path, content in generate().items():
        if args.check:
            if not path.exists() or path.read_bytes() != content.encode('utf-8'):
                raise SystemExit(f'generated file differs: {path.relative_to(ROOT)} (run tools/bindings/d3d12.py)')
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding='utf-8', newline='\n')
    print('d3d12 bindings verified' if args.check else 'd3d12 bindings generated')


if __name__ == '__main__':
    main()

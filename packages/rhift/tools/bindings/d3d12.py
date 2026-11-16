"""D3D12 / DXGI / DComp binding generator (M0 step 0.4; grown from the 0.1 prototype).

Reads the Windows SDK headers pinned (path + sha256) in dependencies.json `windows_sdk.headers` and emits:
  - src/backend/d3d12/gen/{d3d12,dxgi,dcomp}.c3  (module rhift::backend::d3d12::gen, WIN32 only): every struct /
    union / enum / integer #define / simple typedef of the pinned headers that maps to C3, IIDs, vtable slot
    constants + method fn-pointer aliases for the INTERFACES allowlist (all methods, ancestors pulled in), PFN
    aliases for FUNCTIONS (loaded at runtime via pal::lib_symbol; no externs, no import libs), C3 `$assert`s on
    every struct size / member offset and every mapped type's size + signedness.
  - tests/c/layout_d3d12.c (cl /std:c11 vs the same headers): struct size / align / member offset + size, enum and
    #define values, vtable slot offsets (offsetof in the C <I>Vtbl), method + export signatures (_Generic on the
    exact SDK pointer type re-spelled from the parse), IIDs / GUIDs, type-map kinds.
  - tests/c/layout_dcomp.cpp (cl /TP): dcomp.h is C++ only (no C Vtbl, overloaded virtuals), so slot order is
    checked by calling every method through the real SDK interface on a fake object whose vtable records the slot
    hit, and signatures by member-pointer casts to the parsed type.

Slot rules: C-form (MIDL) headers -> one slot per DECLSPEC_XFGVIRT in the flattened <I>Vtbl; for struct-return
`#if !defined(_WIN32)` / `#else` twins the `#else` (_WIN32: hidden RetVal pointer) form. C++-form
(DECLARE_INTERFACE_IID_) -> base slots, then own methods in declaration order with same-name overloads grouped at
the first one in reverse declaration order (MSVC); the C++ check is the authority. Never hand-write slots.
"""
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_common import (DEPS, ROOT, ExprError, c3_ident, c3_int_literal, c3_type_name, c_int_literal, eval_c_int,  # noqa: E402
                        lower_camel, read_pinned, run, to_i32)

PIN = DEPS['windows_sdk']
SDK_VERSION = PIN['version']
SDK = Path(PIN['root']) / 'Include' / SDK_VERSION
HEADERS = PIN['headers']  # rel -> sha256, in parse order (enum / #define names resolve against earlier headers)
FAMILY = {  # header -> output file
    'shared/winerror.h': 'dxgi', 'shared/dxgiformat.h': 'dxgi', 'shared/dxgicommon.h': 'dxgi',
    'shared/dxgitype.h': 'dxgi', 'shared/dxgi.h': 'dxgi', 'shared/dxgi1_2.h': 'dxgi', 'shared/dxgi1_3.h': 'dxgi',
    'shared/dxgi1_4.h': 'dxgi', 'shared/dxgi1_5.h': 'dxgi', 'shared/dxgi1_6.h': 'dxgi', 'um/dxgidebug.h': 'dxgi',
    'um/d3dcommon.h': 'd3d12', 'um/d3d12.h': 'd3d12', 'um/d3d12sdklayers.h': 'd3d12',
    'shared/dcomptypes.h': 'dcomp', 'um/dcomp.h': 'dcomp',
}
MODULE = 'rhift::backend::d3d12::gen'
OUT_DIR = ROOT / 'src/backend/d3d12/gen'
OUT_C = ROOT / 'tests/c/layout_d3d12.c'
OUT_CPP = ROOT / 'tests/c/layout_dcomp.cpp'

# M1 interface set (every method of each; bases are pulled in automatically).
INTERFACES = [
    # d3dcommon / d3d12 / d3d12sdklayers
    'ID3D10Blob',
    'ID3D12Object', 'ID3D12DeviceChild', 'ID3D12Pageable', 'ID3D12RootSignature', 'ID3D12Heap', 'ID3D12Heap1',
    'ID3D12Resource', 'ID3D12Resource1', 'ID3D12Resource2', 'ID3D12CommandAllocator', 'ID3D12Fence', 'ID3D12Fence1',
    'ID3D12PipelineState', 'ID3D12DescriptorHeap', 'ID3D12QueryHeap', 'ID3D12CommandSignature', 'ID3D12CommandList',
    'ID3D12GraphicsCommandList', 'ID3D12GraphicsCommandList1', 'ID3D12GraphicsCommandList2',
    'ID3D12GraphicsCommandList3', 'ID3D12GraphicsCommandList4', 'ID3D12GraphicsCommandList5',
    'ID3D12GraphicsCommandList6', 'ID3D12GraphicsCommandList7', 'ID3D12CommandQueue',
    'ID3D12Device', 'ID3D12Device1', 'ID3D12Device2', 'ID3D12Device3', 'ID3D12Device4', 'ID3D12Device5',
    'ID3D12Device6', 'ID3D12Device7', 'ID3D12Device8', 'ID3D12Device9', 'ID3D12Device10',
    'ID3D12PipelineLibrary', 'ID3D12PipelineLibrary1',
    'ID3D12DeviceRemovedExtendedDataSettings', 'ID3D12DeviceRemovedExtendedDataSettings1',
    'ID3D12DeviceRemovedExtendedDataSettings2', 'ID3D12DeviceRemovedExtendedData',
    'ID3D12DeviceRemovedExtendedData1', 'ID3D12DeviceRemovedExtendedData2',
    'ID3D12Debug', 'ID3D12Debug1', 'ID3D12Debug2', 'ID3D12Debug3', 'ID3D12Debug4', 'ID3D12Debug5', 'ID3D12Debug6',
    'ID3D12InfoQueue', 'ID3D12InfoQueue1', 'ID3D12DebugDevice', 'ID3D12DebugDevice1', 'ID3D12DebugDevice2',
    # dxgi
    'IDXGIObject', 'IDXGIFactory', 'IDXGIFactory1', 'IDXGIFactory2', 'IDXGIFactory3', 'IDXGIFactory4',
    'IDXGIFactory5', 'IDXGIFactory6', 'IDXGIFactory7', 'IDXGIAdapter', 'IDXGIAdapter1', 'IDXGIAdapter2',
    'IDXGIAdapter3', 'IDXGIAdapter4', 'IDXGIOutput', 'IDXGIOutput1', 'IDXGIOutput2', 'IDXGIOutput3', 'IDXGIOutput4',
    'IDXGIOutput5', 'IDXGIOutput6', 'IDXGIDevice', 'IDXGIDeviceSubObject', 'IDXGISwapChain', 'IDXGISwapChain1', 'IDXGISwapChain2',
    'IDXGISwapChain3', 'IDXGISwapChain4', 'IDXGIDebug', 'IDXGIDebug1',
    # dcomp
    'IDCompositionDevice', 'IDCompositionTarget', 'IDCompositionVisual',
]
FUNCTIONS = [  # DLL exports, as PFN aliases (resolved at runtime)
    'D3D12CreateDevice', 'D3D12GetDebugInterface', 'D3D12GetInterface', 'D3D12EnableExperimentalFeatures',
    'D3D12SerializeVersionedRootSignature', 'D3D12CreateVersionedRootSignatureDeserializer',
    'CreateDXGIFactory2', 'DXGIGetDebugInterface1',
    'DCompositionCreateDevice', 'DCompositionCreateDevice2', 'DCompositionCreateDevice3',
]
HRESULTS = [  # winerror.h codes the backend maps (first definition = the _WIN32 one; cl confirms)
    'S_OK', 'S_FALSE', 'E_FAIL', 'E_INVALIDARG', 'E_OUTOFMEMORY', 'E_NOINTERFACE', 'E_NOTIMPL', 'E_ACCESSDENIED',
    'DXGI_ERROR_INVALID_CALL', 'DXGI_ERROR_NOT_FOUND', 'DXGI_ERROR_MORE_DATA', 'DXGI_ERROR_UNSUPPORTED',
    'DXGI_ERROR_DEVICE_REMOVED', 'DXGI_ERROR_DEVICE_HUNG', 'DXGI_ERROR_DEVICE_RESET', 'DXGI_ERROR_WAS_STILL_DRAWING',
    'DXGI_ERROR_DRIVER_INTERNAL_ERROR', 'DXGI_ERROR_ACCESS_LOST', 'DXGI_ERROR_WAIT_TIMEOUT',
    'DXGI_ERROR_SDK_COMPONENT_MISSING', 'DXGI_STATUS_OCCLUDED', 'DXGI_STATUS_MODE_CHANGED',
    'D3D12_ERROR_ADAPTER_NOT_FOUND', 'D3D12_ERROR_DRIVER_VERSION_MISMATCH', 'D3D12_ERROR_INVALID_REDIST',
]
DEFINE_PREFIXES = ('D3D12_', 'D3D_', 'DXGI_', 'DCOMPOSITION_')

# Base Windows types (windef / winnt / guiddef: not parsed). kind: s<N>/u<N> integer, f<N> float, x<N> size only,
# ptr pointer, struct = BUILTIN_STRUCTS. Every entry used is cl-checked (size, signedness) and C3-asserted.
SCALARS = {
    'BOOL': ('int', 's4'), 'BOOLEAN': ('char', 'u1'), 'BYTE': ('char', 'u1'), 'UINT8': ('char', 'u1'),
    'INT8': ('ichar', 's1'), 'CHAR': ('char', 'x1'), 'char': ('char', 'x1'), 'WCHAR': ('ushort', 'u2'),
    'USHORT': ('ushort', 'u2'), 'UINT16': ('ushort', 'u2'), 'WORD': ('ushort', 'u2'), 'SHORT': ('short', 's2'),
    'INT16': ('short', 's2'), 'UINT': ('uint', 'u4'), 'UINT32': ('uint', 'u4'), 'DWORD': ('uint', 'u4'),
    'ULONG': ('uint', 'u4'), 'INT': ('int', 's4'), 'INT32': ('int', 's4'), 'LONG': ('int', 's4'), 'int': ('int', 's4'),
    'UINT64': ('ulong', 'u8'), 'ULONGLONG': ('ulong', 'u8'), 'ULONG64': ('ulong', 'u8'), 'INT64': ('long', 's8'),
    'LONGLONG': ('long', 's8'), 'FLOAT': ('float', 'f4'), 'float': ('float', 'f4'), 'DOUBLE': ('double', 'f8'),
    'double': ('double', 'f8'), 'SIZE_T': ('usz', 'u8'), 'LONG_PTR': ('long', 's8'), 'UINT_PTR': ('usz', 'u8'), 'ULONG_PTR': ('usz', 'u8'),
    'HRESULT': ('int', 's4'), 'LARGE_INTEGER': ('long', 'x8'),
    'HANDLE': ('void*', 'ptr'), 'HWND': ('void*', 'ptr'), 'HMONITOR': ('void*', 'ptr'), 'HMODULE': ('void*', 'ptr'),
    'HDC': ('void*', 'ptr'), 'HINSTANCE': ('void*', 'ptr'), 'LPVOID': ('void*', 'ptr'), 'PVOID': ('void*', 'ptr'),
    'LPCVOID': ('void*', 'ptr'), 'LPCSTR': ('char*', 'ptr'), 'LPSTR': ('char*', 'ptr'),
    'LPCWSTR': ('ushort*', 'ptr'), 'LPWSTR': ('ushort*', 'ptr'),
    'REFIID': ('Guid*', 'ptr'), 'REFGUID': ('Guid*', 'ptr'), 'REFCLSID': ('Guid*', 'ptr'),
}
BUILTIN_STRUCTS = {  # name -> [(C type, C field)]; aliases share the layout
    'GUID': [('DWORD', 'Data1'), ('WORD', 'Data2'), ('WORD', 'Data3'), ('BYTE', 'Data4[8]')],
    'LUID': [('DWORD', 'LowPart'), ('LONG', 'HighPart')],
    'RECT': [('LONG', 'left'), ('LONG', 'top'), ('LONG', 'right'), ('LONG', 'bottom')],
    'POINT': [('LONG', 'x'), ('LONG', 'y')],
}
BUILTIN_ALIASES = {'IID': 'GUID', 'CLSID': 'GUID'}
C3_NAMES = {'GUID': 'Guid', 'LUID': 'Luid', 'RECT': 'Rect', 'POINT': 'Point'}
SAL = re.compile(r'\b_[A-Za-z0-9_]*_\b(\s*\((?:[^()]|\([^()]*\))*\))?|\b__RPC__\w+\b|\bCONST_VTBL\b')


def strip_comments(text):
    return re.sub(r'//[^\n]*', '', re.sub(r'/\*.*?\*/', '', text, flags=re.S))


def split_top(text, sep):
    parts, depth, cur = [], 0, ''
    for ch in text:
        if ch == sep and depth == 0:
            parts.append(cur); cur = ''; continue
        if ch in '({[': depth += 1
        if ch in ')}]': depth -= 1
        cur += ch
    if cur.strip(): parts.append(cur)
    return [p.strip() for p in parts if p.strip()]


def match_brace(text, start):
    depth = 0
    for i in range(start, len(text)):
        if text[i] == '{': depth += 1
        elif text[i] == '}':
            depth -= 1
            if depth == 0: return i
    raise SystemExit('unbalanced braces')


class Field:
    """A struct / union member: plain (ctype, stars, dims) or nested aggregate (kind, members)."""
    def __init__(self, name, ctype=None, stars=0, dims=(), kind=None, members=None, text=''):
        self.name, self.ctype, self.stars, self.dims = name, ctype, stars, list(dims)
        self.kind, self.members, self.text = kind, members, text


class Aggregate:
    def __init__(self, name, kind, members, family, problem=None):
        self.name, self.kind, self.members, self.family, self.problem = name, kind, members, family, problem


class Iface:
    def __init__(self, name, base, iid, family, form, own):
        self.name, self.base, self.iid, self.family, self.form = name, base, iid, family, form
        self.own = own  # [(slot name, method name, ret text, [param texts])] for C++ form; full vtbl for C form


def clean_decl(text):
    text = SAL.sub(' ', text)
    return ' '.join(text.split())


def parse_type(text, where):
    """'const D3D12_X *const *pName[4]' -> (base, stars, name, dims, ref). Qualifiers dropped."""
    t = clean_decl(text)
    t = re.sub(r'\b(const|CONST|struct|enum|volatile|interface)\b', ' ', t)
    m = re.fullmatch(r'\s*(\w+)\s*((?:[*&]\s*)*)(\w+)?\s*((?:\[\s*\w+\s*\]\s*)*)', t)
    if not m: raise ValueError(f'{where}: declaration not understood: {text!r}')
    base, ptrs, name, dims = m.groups()
    dims = re.findall(r'\[\s*(\w+)\s*\]', dims or '')
    return base, ptrs.count('*') + ptrs.count('&'), name, dims, '&' in ptrs


def expand_macros(expr, macros, depth=8):
    """Expand calls of integer function-like #defines (name -> (params, body)) in a #define expression, e.g.
    D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING = D3D12_ENCODE_SHADER_4_COMPONENT_MAPPING(0,1,2,3) (H.2c). Each argument
    and each expansion is parenthesized; nesting is bounded. Unknown calls stay (the caller's eval then refuses)."""
    for _ in range(depth):
        m = next((m for m in re.finditer(r'\b(\w+)\s*\(', expr) if m.group(1) in macros), None)
        if m is None: return expr
        params, body = macros[m.group(1)]
        level, i = 1, m.end()
        while i < len(expr) and level:
            level += {'(': 1, ')': -1}.get(expr[i], 0); i += 1
        if level: raise ExprError(f'unbalanced call of {m.group(1)}: {expr!r}')
        args = [a.strip() for a in split_top(expr[m.end():i - 1], ',')]
        if len(args) != len(params): raise ExprError(f'{m.group(1)}: {len(args)} argument(s), want {len(params)}')
        sub = dict(zip(params, args))
        out = re.sub(r'\b\w+\b', lambda w: f'({sub[w.group(0)]})' if w.group(0) in sub else w.group(0), body)
        expr = f'{expr[:m.start()]}({out}){expr[i:]}'
    raise ExprError(f'macro expansion deeper than {depth}: {expr!r}')


class Api:
    def __init__(self, sources):
        self.aggs, self.enums, self.typedefs, self.interface_names = {}, {}, {}, set()
        self.funcptrs, self.ifaces, self.functions, self.defines, self.guids = set(), {}, {}, {}, {}
        self.consts = {}  # every enum member / define value seen (expression resolution)
        self.macros = {}  # function-like #define name -> (params, body), for expand_macros
        self.enum_order = []
        self.tags = {}
        for rel, text in sources:
            fam = FAMILY[rel]
            text = strip_comments(text)
            if rel == 'shared/winerror.h':
                self.parse_hresults(text)
                continue
            self.parse_aggregates(text, fam, rel)
            for name in re.findall(r'\btypedef\s+interface\s+(\w+)\s+\w+\s*;', text): self.interface_names.add(name)
            for name in re.findall(r'\btypedef\s+[\w\s]+?\(\s*(?:__stdcall|WINAPI|STDMETHODCALLTYPE|CALLBACK)?\s*\*\s*(\w+)\s*\)\s*\(', text):
                self.funcptrs.add(name)
            for target, star, name in re.findall(r'\btypedef\s+(?:const\s+)?(\w+)\s*(\*?)\s*(\w+)\s*;', text):
                if target in ('interface', 'struct', 'union', 'enum') or star: continue
                if name in self.typedefs and self.typedefs[name][0] != target:
                    raise SystemExit(f'{rel}: typedef {name} redefined')
                self.typedefs[name] = (target, fam)
            for name, body in re.findall(r'typedef struct (\w+)Vtbl\s*\{(.*?)\}\s*\1Vtbl;', text, re.S):
                self.parse_vtbl(name, body, fam)
            for guid, name, base in re.findall(r'MIDL_INTERFACE\("([0-9a-fA-F-]+)"\)\s*(\w+)\s*:\s*public\s+(\w+)', text):
                if name in self.ifaces: self.ifaces[name].iid, self.ifaces[name].base = guid.lower(), base
            for name, base, guid, body in re.findall(
                    r'DECLARE_INTERFACE_IID_\(\s*(\w+)\s*,\s*(\w+)\s*,\s*"([0-9a-fA-F-]+)"\s*\)\s*\{(.*?)\n\};', text, re.S):
                self.parse_cpp_iface(name, base, guid.lower(), body, fam)
                self.interface_names.add(name)
            for ret, name, params in re.findall(r'\b(HRESULT)\s+WINAPI\s+(\w+)\s*\(([^;]*?)\)\s*;', text, re.S):
                self.functions.setdefault(name, (ret, split_top(params, ','), fam, 'WINAPI'))
            for name, params in re.findall(r'\bSTDAPI\s+(\w+)\s*\(([^;]*?)\)\s*;', text, re.S):
                self.functions.setdefault(name, ('HRESULT', split_top(params, ','), fam, 'STDAPICALLTYPE'))
            for name, args in re.findall(r'\bDEFINE_GUID\(\s*(\w+)\s*,([^)]*)\)', text):
                if not name.startswith('IID_'): self.guids.setdefault(name, ([int(a.strip(), 16) for a in args.split(',')], fam))
            joined = re.sub(r'\\[ \t]*\n', ' ', text)  # line continuations (multi-line function-like macros)
            for name, params, body in re.findall(r'(?m)^[ \t]*#[ \t]*define[ \t]+(\w+)\(([\w, \t]*)\)[ \t]+([^\n]*?)[ \t]*$', joined):
                if name.startswith(DEFINE_PREFIXES): self.macros.setdefault(name, ([p.strip() for p in params.split(',')], body))
            for name, expr in re.findall(r'(?m)^[ \t]*#[ \t]*define[ \t]+(\w+)[ \t]+([^\n]*?)[ \t]*$', text):
                if not name.startswith(DEFINE_PREFIXES) or '(' in name: continue
                try:
                    v = eval_c_int(expand_macros(expr, self.macros), self.consts,
                                   casts=('UINT', 'INT', 'HRESULT', 'DWORD', 'ULONG'))
                except ExprError:
                    continue
                self.defines.setdefault(name, (v, fam)); self.consts.setdefault(name, v)

    def parse_hresults(self, text):
        for name, expr in re.findall(r'(?m)^[ \t]*#[ \t]*define[ \t]+(\w+)[ \t]+([^\n]*?)[ \t]*$', text):
            if name not in HRESULTS or name in self.defines: continue
            expr = re.sub(r'_HRESULT_TYPEDEF_\((.*)\)', r'\1', expr)
            self.defines[name] = (to_i32(eval_c_int(expr, {}, casts=('HRESULT',))), 'hresult')
        missing = [n for n in HRESULTS if n not in self.defines]
        if missing: raise SystemExit(f'winerror.h: HRESULT(s) not found: {missing}')

    def parse_aggregates(self, text, fam, rel):
        pos = 0
        pat = re.compile(r'\b(typedef\s+)?(struct|union|enum)\s+(\w+)?\s*\{')
        while True:
            m = pat.search(text, pos)
            if not m: break
            close = match_brace(text, m.end() - 1)
            body = text[m.end():close]
            tail = re.match(r'\s*(\w+)?\s*(?:,[^;]*)?;', text[close + 1:])
            pos = close + 1
            if not tail: continue
            name = (tail.group(1) if m.group(1) else None) or (m.group(3) if not m.group(1) else None)
            if m.group(1) and not tail.group(1): continue
            if not name or name.endswith('Vtbl') or name in BUILTIN_STRUCTS: continue  # builtins: own cl-checked copy
            kind = m.group(2)
            if not m.group(1): self.tags[name] = kind  # tag-only declaration: C spells it `struct X`
            if kind == 'enum':
                self.parse_enum(name, body, fam, rel)
            else:
                problem = None
                try:
                    members = self.parse_members(body, name)
                except ValueError as e:
                    members, problem = [], str(e)
                agg = Aggregate(name, kind, members, fam, problem)
                old = self.aggs.get(name)
                if old and (old.problem, [f.text for f in old.members]) != (agg.problem, [f.text for f in agg.members]):
                    raise SystemExit(f'{rel}: {kind} {name} redefined differently')
                self.aggs[name] = agg

    def parse_members(self, body, where):
        body = '\n'.join(l for l in body.split('\n') if not l.strip().startswith('#'))
        out = []
        for decl in split_top(body, ';'):
            nested = re.fullmatch(r'(struct|union)\s*(\w+)?\s*\{(.*)\}\s*(\w+)?', decl, re.S)
            if nested:
                kind, _, inner, name = nested.groups()
                out.append(Field(name, kind=kind, members=self.parse_members(inner, where), text=' '.join(decl.split())))
                continue
            if re.search(r':\s*\d+\s*$', decl): raise ValueError(f'{where}: bitfield member {" ".join(decl.split())!r}')
            if ',' in decl: raise ValueError(f'{where}: multi-declarator {decl!r}')
            base, stars, name, dims, _ = parse_type(decl, where)
            if not name: raise ValueError(f'{where}: unnamed member {decl!r}')
            out.append(Field(name, base, stars, dims, text=' '.join(clean_decl(decl).split())))
        return out

    def parse_enum(self, name, body, fam, rel):
        body = '\n'.join(l for l in body.split('\n') if not l.strip().startswith('#'))
        members, value = [], -1
        for item in split_top(body, ','):
            m = re.fullmatch(r'(\w+)\s*(?:=\s*(.+))?', item, re.S)
            if not m: raise SystemExit(f'{rel}: enum {name}: item not understood: {item!r}')
            member, expr = m.groups()
            if expr is None: value = value + 1
            else:
                try:
                    value = eval_c_int(expr, self.consts)
                except ExprError as e:
                    raise SystemExit(f'{rel}: enum {name}.{member}: {e}')
            value = to_i32(value)
            members.append((member, value)); self.consts[member] = value
        if name in self.enums:
            if self.enums[name][0] != members: raise SystemExit(f'{rel}: enum {name} redefined differently')
            return
        self.enums[name] = (members, fam); self.enum_order.append(name)

    def parse_vtbl(self, name, body, fam):
        body = re.sub(r'#if !defined\(_WIN32\).*?#else(.*?)#endif', r'\1', body, flags=re.S)
        if '#if' in body or '#else' in body: raise SystemExit(f'{name}Vtbl: unhandled preprocessor block')
        chunks = re.split(r'DECLSPEC_XFGVIRT\(\s*\w+\s*,\s*(\w+)\s*\)', body)[1:]
        slots = []
        for method, decl in zip(chunks[0::2], chunks[1::2]):
            m = re.search(r'([\w\s\*]+?)\s*\(\s*STDMETHODCALLTYPE\s*\*\s*(\w+)\s*\)\s*\((.*?)\)\s*;', decl, re.S)
            if not m or m.group(2) != method: raise SystemExit(f'{name}Vtbl: cannot parse slot {method}')
            slots.append((method, method, ' '.join(m.group(1).split()), split_top(m.group(3), ',')))
        if [s[0] for s in slots[:3]] != ['QueryInterface', 'AddRef', 'Release']:
            raise SystemExit(f'{name}Vtbl: not an IUnknown-derived vtable')
        self.ifaces[name] = Iface(name, None, None, fam, 'c', slots)

    def parse_cpp_iface(self, name, base, guid, body, fam):
        methods = []
        for ret, mname, plain, this, params in re.findall(
                r'STDMETHOD(?:_\(\s*([^,]+?)\s*,\s*(\w+)\s*\)|\((\w+)\))\s*\(\s*(THIS_?)(.*?)\)\s*PURE\s*;', body, re.S):
            methods.append((mname or plain, ret or 'HRESULT', [] if this == 'THIS' else split_top(params, ',')))
        if not methods and re.search(r'STDMETHOD', body): raise SystemExit(f'{name}: STDMETHOD not parsed')
        # MSVC: same-name overloads grouped at the first declaration, in reverse declaration order.
        order, seen = [], set()
        for mname, _, _ in methods:
            if mname in seen: continue
            seen.add(mname)
            order += [m for m in methods if m[0] == mname][::-1]
        own = []
        for mname, ret, params in order:
            group = [m for m in methods if m[0] == mname]
            slot = mname
            if len(group) > 1:  # suffix = this overload's type at the first parameter where the overloads differ
                sigs = [[parse_type(t, f'{name}.{mname}')[0] for t in g[2]] for g in group]
                mine = [parse_type(t, f'{name}.{mname}')[0] for t in params]
                k = next(k for k in range(max(map(len, sigs)) + 1)
                         if len({tuple(sg[k:k + 1]) for sg in sigs}) > 1)
                slot = f'{mname}_{mine[k] if k < len(mine) else "void"}'
            own.append((slot, mname, ret, params))
        if len({s for s, *_ in own}) != len(own): raise SystemExit(f'{name}: overload slot names collide')
        self.ifaces[name] = Iface(name, base, guid, fam, 'cpp', own)

    # --- type model ------------------------------------------------------------------------------------------
    def resolve(self, name):
        """Follow SDK typedefs: -> (category, final name). category: scalar / builtin / agg / enum / iface / fnptr / unknown."""
        seen = 0
        while True:
            if name in SCALARS: return 'scalar', name
            if name in BUILTIN_ALIASES: name = BUILTIN_ALIASES[name]
            if name in BUILTIN_STRUCTS: return 'builtin', name
            if name in self.aggs: return 'agg', name
            if name in self.enums: return 'enum', name
            if name in self.ifaces or name in self.interface_names or name == 'IUnknown': return 'iface', name
            if name in self.funcptrs: return 'fnptr', name
            if name in self.typedefs and seen < 16:
                name = self.typedefs[name][0]; seen += 1; continue
            return 'unknown', name


def guid_parts(g):
    if isinstance(g, str):
        a, b, c, d, e = g.split('-')
        tail = d + e
        return [int(a, 16), int(b, 16), int(c, 16)] + [int(tail[i:i + 2], 16) for i in range(0, 16, 2)]
    return g


_CONSTS = {}


def c3_const(c_name):
    """C3 const names are all uppercase (D3D12_..._0xFFFF -> ..._0XFFFF); collisions are an error."""
    n = c_name.upper()
    if _CONSTS.setdefault(n, c_name) != c_name: raise SystemExit(f'C3 const name collision: {n}')
    return n


def c3_guid(p):
    return f'{{ 0x{p[0]:08X}, 0x{p[1]:04X}, 0x{p[2]:04X}, {{ {", ".join(f"0x{x:02X}" for x in p[3:])} }} }}'


class Gen:
    def __init__(self, api):
        self.api = api
        self.layouts = {}
        self.kinds = {}  # spelled C type -> (C3 type, kind)
        self.names = {}  # C3 type name -> C name (collision check)

    def c3name(self, c):
        n = C3_NAMES.get(c) or c3_type_name(c)
        if self.names.setdefault(n, c) != c: raise SystemExit(f'C3 type name collision: {n} <- {c}, {self.names[n]}')
        return n

    def translatable(self, name):
        cat, final = self.api.resolve(name)
        if cat == 'agg': return self.layout_agg(final) is not None
        return cat in ('scalar', 'builtin', 'enum', 'fnptr')

    def value_layout(self, name, where):
        """(size, align) of a by-value type, or raise ValueError."""
        cat, final = self.api.resolve(name)
        if cat == 'scalar':
            kind = SCALARS[final][1]
            if kind == 'ptr': return 8, 8
            n = int(kind[1:]); return n, n
        if cat == 'builtin': return self.layout_fields(BUILTIN_STRUCTS[final], final)
        if cat == 'enum': return 4, 4
        if cat == 'fnptr': return 8, 8
        if cat == 'agg':
            lay = self.layout_agg(final)
            if lay is None: raise ValueError(f'{where}: by-value {final}: {self.api.aggs[final].problem}')
            return lay[0], lay[1]
        raise ValueError(f'{where}: by-value type {name} ({cat})')

    def layout_fields(self, fields, where):
        off, align = 0, 1
        for ctype, cname in fields:
            base, stars, name, dims, _ = parse_type(f'{ctype} {cname}', where)
            size, a = (8, 8) if stars else self.value_layout(base, where)
            for d in dims: size *= int(d)
            off = (off + a - 1) // a * a + size; align = max(align, a)
        return (off + align - 1) // align * align, align

    def field_layout(self, f, where):
        if f.kind:
            size, align, _ = self.layout_members(f.kind, f.members, where)
            return size, align
        size, align = (8, 8) if f.stars else self.value_layout(f.ctype, f'{where}.{f.name}')
        for d in f.dims:
            n = self.api.consts.get(d) if not d.isdigit() else int(d)
            if n is None: raise ValueError(f'{where}.{f.name}: array size {d}')
            size *= n
        return size, align

    def layout_members(self, kind, members, where):
        """-> (size, align, [(field, offset)]) with natural C (MSVC x64) layout."""
        off, align, placed = 0, 1, []
        for f in members:
            size, a = self.field_layout(f, where)
            start = 0 if kind == 'union' else (off + a - 1) // a * a
            placed.append((f, start))
            off = max(off, size) if kind == 'union' else start + size
            align = max(align, a)
        return (off + align - 1) // align * align, align, placed

    def layout_agg(self, name):
        if name in self.layouts: return self.layouts[name]
        self.layouts[name] = None  # recursion guard (self-containing by value is impossible in C)
        agg = self.api.aggs[name]
        if agg.problem: return None
        try:
            self.layouts[name] = self.layout_members(agg.kind, agg.members, name)
        except ValueError as e:
            agg.problem = str(e)
            self.layouts[name] = None
        return self.layouts[name]

    def c3_type(self, base, stars, dims, where, record=True):
        """C3 spelling of a C type; records by-value spelled types for the kind checks."""
        cat, final = self.api.resolve(base)
        if stars:
            if base in SCALARS and SCALARS[base][1] == 'ptr' and base not in ('LPVOID', 'PVOID', 'LPCVOID'):
                inner = SCALARS[base][0]
            elif cat == 'scalar' and SCALARS[final][1] == 'ptr':
                inner = 'void*'
            elif cat == 'scalar' or cat == 'builtin' or cat == 'enum':
                inner = self.c3_type(base, 0, [], where, record)
            elif cat == 'agg' and self.layout_agg(final) is not None:
                inner = self.c3_type(base, 0, [], where, record)
            elif base == 'void' or cat in ('iface', 'fnptr', 'unknown', 'agg'):
                inner = 'void'
            else:
                raise SystemExit(f'{where}: pointer to {base}')
            ty = inner + '*' * stars
        elif base == 'void':
            ty = 'void'
        else:
            if cat == 'unknown' or cat == 'iface': raise ValueError(f'{where}: by-value {base} ({cat})')
            if cat == 'agg' and self.layout_agg(final) is None: raise ValueError(f'{where}: by-value {base}: opaque')
            if base in SCALARS: ty = SCALARS[base][0]
            elif base in self.api.typedefs:
                ty = self.c3name(base)
            elif cat == 'fnptr': ty = 'void*'
            else: ty = self.c3name(final)
            if record and cat in ('scalar', 'enum', 'fnptr'): self.kinds.setdefault(base, (ty, cat))
        for d in reversed(dims):
            n = int(d) if d.isdigit() else self.api.consts.get(d)
            ty = f'{ty}[{n}]'
        return ty

    def param(self, text, where):
        if text.strip() == 'void': return None
        base, stars, name, dims, _ = parse_type(text, where)
        if dims: stars, dims = stars + 1, []  # array parameter = pointer
        if not name: raise SystemExit(f'{where}: unnamed parameter {text!r}')
        ty = self.c3_type(base, stars, dims, where)
        return ty, 'self' if name == 'This' else c3_ident(lower_camel(name), where)

    def fn_type(self, ret, params, where, self_first=False):
        rb, rs, _, _, _ = parse_type(ret + ' x', where)
        rty = self.c3_type(rb, rs, [], where)
        args = [p for p in (self.param(t, where) for t in params) if p]
        if self_first: args = [('void*', 'self')] + args
        return f'fn {rty}({", ".join(f"{t} {n}" for t, n in args)})'


def c_param_types(params):
    out = [clean_decl(p) for p in params]
    return ', '.join(out) or 'void'


def generate():
    raw = read_pinned(SDK, HEADERS, 'windows_sdk')
    if set(raw) != set(FAMILY): raise SystemExit('dependencies.json windows_sdk.headers != d3d12.py FAMILY keys')
    api = Api([(rel, raw[rel].decode('utf-8', 'replace').replace(chr(13) + chr(10), chr(10))) for rel in HEADERS])
    gen = Gen(api)
    files = {f: [] for f in ('dxgi', 'd3d12', 'dcomp')}
    c3asserts = {f: [] for f in files}
    cc, cpp = [], []  # C checks (d3d12 + dxgi) / C++ checks (dcomp)
    counts = {'structs': 0, 'enums': 0, 'consts': 0, 'slots': 0, 'sigs': 0, 'guids': 0, 'kinds': 0}

    def chk(fam):
        return cpp if fam == 'dcomp' else cc

    def cs(name):
        return f'{api.tags[name]} {name}' if name in api.tags else name

    # Builtins (dxgi.c3: the base layer).
    for name, fields in BUILTIN_STRUCTS.items():
        agg = Aggregate(name, 'struct', [Field(*parse_type(f'{t} {n}', name)[2:3], *parse_type(f'{t} {n}', name)[:2],
                                               parse_type(f'{t} {n}', name)[3], text=f'{t} {n}') for t, n in fields], 'dxgi')
        agg.members = [Field(parse_type(f'{t} {n}', name)[2], parse_type(f'{t} {n}', name)[0], 0,
                             parse_type(f'{t} {n}', name)[3], text=f'{t} {n}') for t, n in fields]
        api.aggs['__builtin_' + name] = agg
    # Interfaces: allowlist + ancestors.
    wanted, queue = [], list(INTERFACES)
    while queue:
        n = queue.pop(0)
        if n in wanted or n == 'IUnknown': continue
        if n not in api.ifaces: raise SystemExit(f'interface not found: {n}')
        if not api.ifaces[n].iid: raise SystemExit(f'{n}: no IID parsed')
        wanted.append(n)
        queue.append(api.ifaces[n].base)

    def flat(n):
        """Flattened slots: [(slot name, method, ret, params, introducing iface)]."""
        if n == 'IUnknown':
            return [(m, m, r, p, 'IUnknown') for m, r, p in [
                ('QueryInterface', 'HRESULT', ['IUnknown * This', 'REFIID riid', 'void ** ppvObject']),
                ('AddRef', 'ULONG', ['IUnknown * This']), ('Release', 'ULONG', ['IUnknown * This'])]]
        i = api.ifaces[n]
        if i.form == 'cpp':
            return flat(i.base) + [(s, m, r, p, n) for s, m, r, p in i.own]
        base = flat(i.base)
        if [s[1] for s in i.own[:len(base)]] != [s[1] for s in base]:
            raise SystemExit(f'{n}: vtable does not start with {i.base} slots')
        return base + [(s, m, r, p, n) for s, m, r, p in i.own[len(base):]]

    # Type aliases for every simple SDK typedef that maps.
    for name in sorted(api.typedefs):
        target, fam = api.typedefs[name]
        if fam == 'hresult' or name in SCALARS or name in BUILTIN_ALIASES: continue
        cat, final = api.resolve(name)
        if cat in ('iface', 'unknown', 'fnptr'): continue
        if cat == 'agg' and gen.layout_agg(final) is None: continue
        if cat == 'scalar' and SCALARS[final][1] == 'ptr' and final not in ('HANDLE',): continue
        if name in api.aggs or name in api.enums: continue
        tgt = gen.c3_type(target, 0, [], name, record=False)
        files[fam].append(f'alias {gen.c3name(name)} = {tgt};')
        size = gen.value_layout(name, name)[0]
        c3asserts[fam].append(f'$assert {gen.c3name(name)}::size == {size};')
        chk(fam).append(f'_Static_assert(sizeof({name}) == {size}, "{name} size");')
    # Enums: alias + every member.
    for name in api.enum_order:
        members, fam = api.enums[name]
        c3n = gen.c3name(name)
        files[fam].append('')
        files[fam].append(f'alias {c3n} = int;')
        ctype = cs(name)
        chk(fam).append(f'_Static_assert(sizeof({ctype}) == 4, "{name} size");')
        for member, value in members:
            files[fam].append(f'const {c3n} {c3_const(member)} = {value};')
            chk(fam).append(f'_Static_assert((int){member} == {c_int_literal(value)}, "{member}");')
            counts['consts'] += 1
        counts['enums'] += 1
    # #defines + HRESULTs.
    for fam in files: files[fam].append('')
    for name in sorted(api.defines):
        value, fam = api.defines[name]
        if name in api.consts and name not in api.defines: continue
        out = 'dxgi' if fam == 'hresult' else fam
        ty = 'int' if fam == 'hresult' or value < 0 else ('uint' if value <= 0xFFFFFFFF else 'ulong')
        files[out].append(f'const {ty} {c3_const(name)} = {value if ty == "int" else c3_int_literal(value)};')
        test = f'(long long)({name}) == {c_int_literal(value)}' if ty == 'int' else f'(unsigned long long)({name}) == {value}ull'
        (cpp if out == 'dcomp' else cc).append(f'_Static_assert({test}, "{name}");')
        counts['consts'] += 1
    # Structs / unions.
    skipped = []

    def emit_members(fam, cname, members, placed, indent, path, cpath):
        lines = []
        for f, off in placed:
            mname = c3_ident(lower_camel(f.name), cname) if f.name else None
            cfield = f'{cpath}{f.name}' if f.name else None
            if f.kind:
                sub = gen.layout_members(f.kind, f.members, cname)
                head = f'{f.kind} {mname}' if mname else f.kind
                lines.append(f'{indent}{head}')
                lines.append(f'{indent}{{')
                lines += emit_members(fam, cname, f.members, [(g, off + o) for g, o in sub[2]], indent + '\t',
                                      f'{path}{mname}.' if mname else path, f'{cfield}.' if cfield else cpath)
                lines.append(f'{indent}}}')
                if mname:
                    c3asserts[fam].append(f'$assert $reflect({path}{mname}).offset == {off};')
                    chk(fam).append(f'_Static_assert(offsetof({cs(cname)}, {cfield}) == {off}, "{cname}.{cfield}");')
                continue
            ty = gen.c3_type(f.ctype, f.stars, f.dims, f'{cname}.{f.name}')
            lines.append(f'{indent}{ty} {mname};')
            size = gen.field_layout(f, cname)[0]
            c3asserts[fam].append(f'$assert $reflect({path}{mname}).offset == {off};')
            chk(fam).append(f'_Static_assert(offsetof({cs(cname)}, {cfield}) == {off} && '
                            f'sizeof((({cs(cname)} *)0)->{cfield}) == {size}, "{cname}.{cfield}");')
        return lines

    for key in sorted(api.aggs, key=lambda k: (not k.startswith('__builtin_'), k)):
        agg = api.aggs[key]
        name = key.removeprefix('__builtin_')
        if key.startswith('__builtin_'):
            lay = gen.layout_members('struct', agg.members, name)
        else:
            lay = gen.layout_agg(name)
            if lay is None:
                why = ' '.join(agg.problem.split())
                skipped.append(f'{name}: {why[:110] + "..." if len(why) > 110 else why}'); continue
        fam = agg.family
        c3n = gen.c3name(name)
        size, align, placed = lay
        body = emit_members(fam, name, agg.members, placed, '\t', f'{c3n}.', '')
        files[fam] += ['', f'{agg.kind} {c3n}', '{'] + body + ['}']
        c3asserts[fam].append(f'$assert {c3n}::size == {size};')
        chk(fam).append(f'_Static_assert(sizeof({cs(name)}) == {size} && _Alignof({cs(name)}) == {align}, "{name} layout");')
        counts['structs'] += 1
    # Exports (PFN aliases).
    for fname in FUNCTIONS:
        if fname not in api.functions: raise SystemExit(f'function not found: {fname}')
        ret, params, fam, cc_conv = api.functions[fname]
        files[fam].append('')
        files[fam].append(f'alias Pfn{fname} = {gen.fn_type(ret, params, fname)};')
        if fam == 'dcomp':
            cpp.append(f'static_assert(std::is_same<decltype(&{fname}), {ret} ({cc_conv} *)({c_param_types(params)})>::value, "{fname}");')
        else:
            cc.append(f'_Static_assert(_Generic(&{fname}, {ret} ({cc_conv} *)({c_param_types(params)}): 1, default: 0), "{fname}");')
        counts['sigs'] += 1
    # Interfaces.
    iid_checks, cpp_calls, guid_checks = [], [], []
    max_slots = 0
    iun = flat('IUnknown')
    files['dxgi'] += ['', '// IUnknown (every interface starts with these slots).']
    for i, (s, m, r, p, _) in enumerate(iun):
        files['dxgi'].append(f'const usz IUNKNOWN_{s.upper()} = {i};')
        files['dxgi'].append(f'alias FnIUnknown_{s} = {gen.fn_type(r, p, "IUnknown." + m)};')
    for n in wanted:
        i = api.ifaces[n]
        slots = flat(n)
        max_slots = max(max_slots, len(slots))
        fam = i.family
        files[fam] += ['', f'// {n} : {i.base}', f'Guid iid_{n} = {c3_guid(guid_parts(i.iid))};']
        parts = guid_parts(i.iid)
        d4 = ', '.join(f'0x{x:02X}' for x in parts[3:])
        if fam == 'dcomp':
            guid_checks.append(f'    {{ static const unsigned char d4[8] = {{ {d4} }}; '
                              f'failures += check_guid("{n}", __uuidof({n}), 0x{parts[0]:X}ul, 0x{parts[1]:X}, 0x{parts[2]:X}, d4); }}')
        else:
            cc.append(f'/* {n} */')
        for idx, (s, m, r, p, owner) in enumerate(slots):
            if fam != 'dcomp':
                cc.append(f'_Static_assert(offsetof({n}Vtbl, {m}) == {idx} * sizeof(void *), "{n}.{m} slot");')
                counts['slots'] += 1
            else:
                args = []
                for t in p:
                    b, st, pname, dims, ref = parse_type(t, f'{n}.{m}')
                    if pname == 'This': continue
                    args.append(f'lv<{b}{"*" * (st - (1 if ref else 0) + (1 if dims else 0))}>()')
                cpp_calls.append(f'    failures += hit("{n}.{s}", {idx}, [] {{ (({n} *)&fake)->{m}({", ".join(args)}); }});')
                counts['slots'] += 1
            if owner != n: continue
            const = f'{n.upper()}_{s.upper()}'
            files[fam].append(f'const usz {const} = {idx};')
            files[fam].append(f'alias Fn{n}_{s} = {gen.fn_type(r, p, f"{n}.{m}", self_first=(i.form == "cpp"))};')
            if fam == 'dcomp':
                cpp.append(f'static_assert(sizeof(static_cast<{r} (STDMETHODCALLTYPE {n}::*)({c_param_types(p)})>(&{n}::{m})) > 0, "{n}.{s} signature");')
            else:
                cc.append(f'_Static_assert(_Generic((({n}Vtbl *)0)->{m}, {r} (STDMETHODCALLTYPE *)({c_param_types(p)}): 1, '
                          f'default: 0), "{n}.{m} signature");')
            counts['sigs'] += 1
        if fam != 'dcomp':
            iid_checks.append(f'    {{ static const unsigned char d4[8] = {{ {d4} }}; '
                              f'failures += check_guid("{n}", &IID_{n}, 0x{parts[0]:X}ul, 0x{parts[1]:X}, 0x{parts[2]:X}, d4); }}')
        counts['guids'] += 1
    # Other GUIDs (DEFINE_GUID).
    for name in sorted(api.guids):
        parts, fam = api.guids[name]
        files[fam].append(f'Guid guid_{name} = {c3_guid(parts)};')
        d4 = ', '.join(f'0x{x:02X}' for x in parts[3:])
        (iid_checks if fam != 'dcomp' else guid_checks).append(
            f'    {{ static const unsigned char d4[8] = {{ {d4} }}; '
            f'failures += check_guid("{name}", &{name}, 0x{parts[0]:X}ul, 0x{parts[1]:X}, 0x{parts[2]:X}, d4); }}')
        counts['guids'] += 1
    # Type-map kinds: every by-value spelled scalar / enum / typedef: size + signedness on both sides.
    kind_c, kind_cpp = [], []
    for spelled in sorted(gen.kinds):
        ty, cat = gen.kinds[spelled]
        cat2, final = api.resolve(spelled)
        fam = api.typedefs.get(spelled, (None, 'dxgi'))[1] if spelled in api.typedefs else \
            (api.enums[spelled][1] if spelled in api.enums else 'dxgi')
        if cat2 == 'enum':
            kind = 's4'
        elif cat2 == 'fnptr':
            kind = 'ptr'
        else:
            kind = SCALARS[final][1]
        ctype = cs(spelled)
        size = 8 if kind == 'ptr' else int(kind[1:])
        conds = [f'sizeof({ctype}) == {size}']
        c3c = [f'{ty}::size == {size}']
        if kind[0] in 'su':
            conds.append(f'(({ctype})-1 {"<" if kind[0] == "s" else ">"} 0)')
            c3c.append(f'{ty}::min {"<" if kind[0] == "s" else "=="} 0')
        if kind[0] == 'f':
            conds.append(f'(({ctype})0.5 != 0)')
        target = kind_cpp if fam == 'dcomp' else kind_c
        target.append(f'_Static_assert({" && ".join(conds)}, "{spelled} -> {ty}: {kind}");')
        c3asserts[fam if fam in c3asserts else 'dxgi'].append(f'$assert {" && ".join(c3c)} : "{spelled} -> {ty}";')
        counts['kinds'] += 1
    if skipped:
        files['d3d12'] += ['', '// Not emitted (no C3 mapping; pointers to them are void*):'] + [f'//   {s}' for s in sorted(skipped)]

    hdr = lambda fam: [
        f'// GENERATED by tools/bindings/d3d12.py from pinned Windows SDK {SDK_VERSION} headers; do not edit.',
        '// Microsoft SDK declarations (interface layout facts only). Checked by tests/c/layout_d3d12.c +',
        '// tests/c/layout_dcomp.cpp (cl vs the same headers) and by the $asserts at the end of this file.',
        f'module {MODULE} @feat(WIN32);', '']
    outputs = {}
    for fam in ('dxgi', 'd3d12', 'dcomp'):
        if fam == 'dxgi':
            pass
        body = hdr(fam) + files[fam] + ['', '// Layout + type-map pins (same numbers as the cl check).'] + c3asserts[fam]
        text = '\n'.join(body)
        text = re.sub(r'\n{3,}', '\n\n', text).rstrip() + '\n'
        outputs[OUT_DIR / f'{fam}.c3'] = text
    check_fn = [
        'static int check_guid(const char *name, const GUID *sdk, unsigned long d1, unsigned short d2,',
        '                      unsigned short d3, const unsigned char d4[8])',
        '{',
        '    if (sdk->Data1 == d1 && sdk->Data2 == d2 && sdk->Data3 == d3 && memcmp(sdk->Data4, d4, 8) == 0) return 0;',
        '    fprintf(stderr, "GUID mismatch: %s\\n", name);',
        '    return 1;',
        '}', '']
    c_text = ['/* GENERATED by tools/bindings/d3d12.py; do not edit. cl /std:c11 against the pinned SDK headers: every',
              '   generated struct layout, enum / #define value, vtable slot, signature, GUID and type mapping of',
              '   src/backend/d3d12/gen/{d3d12,dxgi}.c3 must match the SDK C declarations. */',
              '#include <initguid.h>', '#include <stddef.h>', '#include <stdio.h>', '#include <string.h>',
              '#include <d3d12.h>', '#include <d3d12sdklayers.h>', '#include <dxgi1_6.h>', '#include <dxgidebug.h>', '']
    c_text += check_fn + cc + kind_c + ['', 'int main(void)', '{', '    int failures = 0;'] + iid_checks + [
        '    if (failures) return 1;',
        f'    puts("layout_d3d12: {len([l for l in cc if "_Static_assert" in l]) + len(kind_c)} static checks, '
        f'{len(iid_checks)} GUIDs match SDK");',
        '    return 0;', '}']
    outputs[OUT_C] = '\n'.join(c_text) + '\n'
    stubs = [f'static unsigned long __stdcall slot_{k}(void *) {{ g_hit = {k}; return 0; }}' for k in range(max_slots)]
    cpp_text = ['// GENERATED by tools/bindings/d3d12.py; do not edit. cl /TP against the pinned SDK headers: dcomp.h is',
                '// C++ only, so vtable order is checked by calling every method through the real SDK interface on a',
                '// fake object whose slot k records k (x64: callee ignores extra args), signatures by member-pointer',
                '// casts, layouts / enums by static_assert. Covers src/backend/d3d12/gen/dcomp.c3.',
                '#include <windows.h>', '#include <dcomp.h>', '#include <stdio.h>', '#include <string.h>',
                '#include <type_traits>', '#define _Static_assert static_assert', '#define _Alignof alignof', '',
                'static int g_hit = -1;'] + stubs + [
                'static void *g_vtbl[] = { ' + ', '.join(f'(void *)slot_{k}' for k in range(max_slots)) + ' };',
                'static struct { void **vtbl; } fake = { g_vtbl };',
                'template <class T> static T &lv() { static std::remove_cv_t<std::remove_reference_t<T>> v{}; return v; }',
                'template <class F> static int hit(const char *name, int want, F call)',
                '{',
                '    g_hit = -1;',
                '    call();',
                '    if (g_hit == want) return 0;',
                '    fprintf(stderr, "slot mismatch: %s: generated %d, SDK dispatch %d\\n", name, want, g_hit);',
                '    return 1;',
                '}',
                ''] + [l.replace('const GUID *sdk', 'const GUID &sdkref').replace(
                    '    if (sdk->', '    const GUID *sdk = &sdkref;\n    if (sdk->') for l in check_fn] + cpp + kind_cpp + [
                '', 'int main()', '{', '    int failures = 0;'] + cpp_calls + guid_checks + [
                '    if (failures) return 1;',
                f'    puts("layout_dcomp: {len(cpp_calls)} slots dispatched, {len(cpp) + len(kind_cpp)} static checks match SDK");',
                '    return 0;', '}']
    outputs[OUT_CPP] = '\n'.join(cpp_text) + '\n'
    return outputs


if __name__ == '__main__':
    run('d3d12', generate)

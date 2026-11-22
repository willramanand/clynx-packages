"""Rhift C ABI cross-check generator (M0 step 0.4; replaces the hand-copied 0.3 layout pins).

include/rhift.h is the hand-written ground truth. This script parses it (comments + its own generated block removed)
and emits:
  - src/rhift/abi_layout.c3 (module rhift): every RHIFT_* #define as a C3 const (status codes as STATUS_*), so the
    C3 side never re-types a number; plus $asserts that the hand-written C3 mirror (src/rhift/abi.c3) has the
    header's size / alignment / member offsets / member types, and compile checks (implicit fn-pointer conversion,
    which C3 only allows between equal signatures) for every function-pointer member, function typedef and export.
  - tests/c/layout_abi.c (cl /std:c11): the same numbers + every #define value against the header as compiled.
  - include/rhift.h itself: the `layout pins` block between the GENERATED markers (RHIFT_STATIC_ASSERTs, C11 +
    C++, every host compile sees), regenerated from the parsed declarations above it.
"""
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_common import ROOT, c3_int_literal, c_int_literal, eval_c_int, run  # noqa: E402

HEADER = ROOT / 'include/rhift.h'
OUT_C3 = ROOT / 'src/rhift/abi_layout.c3'
OUT_C = ROOT / 'tests/c/layout_abi.c'
BEGIN = '/* BEGIN GENERATED layout pins (tools/bindings/abi.py; do not edit): 64-bit targets. */'
END = '/* END GENERATED layout pins */'
NOT_VALUES = {'RHIFT_H', 'RHIFT_IMPORT', 'RHIFT_STATIC_ASSERT', 'RHIFT_ALIGNOF'}  # guard / linkage / C-C++ macros
EXPORTS = {'rhift_get_api': 'get_api'}  # C export -> C3 function (module rhift)
FN_TYPEDEFS = {'RhiftAllocFn': 'pal::AllocFn', 'RhiftFreeFn': 'pal::FreeFn', 'RhiftLogFn': 'LogFn'}  # C fn typedef -> C3 alias
SCALARS = {'uint32_t': ('uint', 4), 'uint64_t': ('ulong', 8), 'int32_t': ('int', 4), 'size_t': ('usz', 8),
           'char': ('char', 1), 'uint8_t': ('char', 1), 'uint16_t': ('ushort', 2), 'float': ('float', 4)}
PTR = 8


def strip_comments(text):
    return re.sub(r'/\*.*?\*/', ' ', text, flags=re.S)


class Header:
    def __init__(self, text):
        if text.count(BEGIN) != 1 or text.count(END) != 1 or text.index(BEGIN) > text.index(END):
            raise SystemExit(f'include/rhift.h: expected one {BEGIN!r} ... {END!r} block')
        self.text = text
        body = strip_comments(text[:text.index(BEGIN)] + text[text.index(END) + len(END):])
        self.aliases = {}   # typedef name -> C base type (scalar typedefs)
        self.opaque = {}    # pointer typedef -> tag
        self.fn_types = {}  # fn typedef -> (ret, [params])
        self.structs = {}   # name -> [(ctype, name) | ('fn', name, ret, params)]
        self.defines = []   # (name, value, is_status)
        self.exports = []   # (name, ret, params)
        status_block = False
        for line in body.split('\n'):
            s = line.strip()
            if re.fullmatch(r'typedef\s+int32_t\s+RhiftStatus\s*;', s):
                status_block = True
                continue
            m = re.match(r'#define\s+(RHIFT_\w+)\b(.*)', s)
            if m:
                name, value = m.group(1), m.group(2).strip()
                if name in NOT_VALUES: continue
                self.defines.append((name, eval_c_int(value, {}), status_block))
                continue
            status_block = False  # status codes = the #define run right after the typedef
        flat = ' '.join(body.split())
        for m in re.finditer(r'typedef\s+(\w+)\s+(\w+)\s*;', flat):
            self.aliases[m.group(2)] = m.group(1)
        for m in re.finditer(r'typedef\s+struct\s+(\w+)\s*\*\s*(\w+)\s*;', flat):
            self.opaque[m.group(2)] = m.group(1)
        for m in re.finditer(r'typedef\s+([\w\s\*]+?)\(\s*\*\s*(\w+)\s*\)\s*\(([^)]*)\)\s*;', flat):
            self.fn_types[m.group(2)] = (m.group(1).strip(), self.params(m.group(3)))
        for m in re.finditer(r'typedef\s+struct\s+(\w+)\s*\{(.*?)\}\s*(\w+)\s*;', flat):
            if m.group(1) != m.group(3): raise SystemExit(f'rhift.h: struct tag {m.group(1)} != typedef {m.group(3)}')
            members = []
            for decl in [d.strip() for d in m.group(2).split(';') if d.strip()]:
                f = re.fullmatch(r'([\w\s\*]+?)\(\s*\*\s*(\w+)\s*\)\s*\((.*)\)', decl)
                if f:
                    members.append(('fn', f.group(2), f.group(1).strip(), self.params(f.group(3))))
                    continue
                v = re.fullmatch(r'([\w\s\*]+?)\s*\b(\w+)(?:\s*\[\s*(\d+)\s*\])?', decl)
                if not v: raise SystemExit(f'rhift.h {m.group(1)}: member not understood: {decl!r}')
                # Fixed array member: its type is spelled `T[N]` from here on.
                ctype = v.group(1).strip() + (f'[{v.group(3)}]' if v.group(3) else '')
                members.append((ctype, v.group(2)))
            self.structs[m.group(1)] = members
        # H.1 D11: every struct body in the header must be one the regex above parsed (else its layout would go
        # unpinned silently): `struct X { ... };` without typedef, `} X, *PX;`, nested / anonymous bodies ...
        bodies = [m.group(2) if m.group(1) == 'struct' else '<union>'
                  for m in re.finditer(r'\b(struct|union)\s*(\w*)\s*\{', flat)]
        unparsed = [name or '<anonymous>' for name in bodies if name not in self.structs]
        if unparsed or len(bodies) != len(self.structs):
            raise SystemExit(f'rhift.h: {len(bodies)} struct bodies, {len(self.structs)} parsed; not understood: '
                             f'{unparsed or "a struct defined twice"}')
        for m in re.finditer(r'RHIFT_IMPORT\s+([\w\s\*]+?)\b(\w+)\s*\(([^)]*)\)\s*;', flat):
            self.exports.append((m.group(2), m.group(1).strip(), self.params(m.group(3))))
        for want in ('RhiftApiV1', 'RhiftInstanceDesc'):
            if want not in self.structs: raise SystemExit(f'rhift.h: struct {want} not parsed')
        if [e[0] for e in self.exports] != list(EXPORTS): raise SystemExit(f'rhift.h exports {self.exports} != {EXPORTS}')

    @staticmethod
    def params(text):
        text = text.strip()
        if text in ('', 'void'): return []
        out = []
        for p in text.split(','):
            m = re.fullmatch(r'\s*([\w\s\*]+?)\s*\b(\w+)\s*', p)
            if not m: raise SystemExit(f'rhift.h: parameter not understood: {p!r}')
            out.append((m.group(1).strip(), m.group(2)))
        return out

    # --- types ------------------------------------------------------------------------------------------------
    def c3_struct(self, name):
        if not name.startswith('Rhift'): raise SystemExit(f'rhift.h: struct {name} lacks the Rhift prefix')
        return name[len('Rhift'):]

    def type(self, ctype, where):
        """C declaration type -> (C3 spelling, size, align, is_fn)."""
        arr = re.fullmatch(r'(.+?)\[(\d+)\]', ctype.strip())
        if arr:
            ty, size, align, fn = self.type(arr.group(1), where)
            if fn or ty.endswith('*'): raise SystemExit(f'{where}: array of {arr.group(1)!r} not supported')
            return f'{ty}[{arr.group(2)}]', size * int(arr.group(2)), align, False
        t = re.sub(r'\bconst\b', ' ', ctype)
        stars = t.count('*')
        base = t.replace('*', ' ').strip()
        if stars:
            if base == 'void': inner = 'void'
            else: inner = self.type(base, where)[0]
            return inner + '*' * stars, PTR, PTR, False
        if base in SCALARS:
            ty, n = SCALARS[base]
            return ty, n, n, False
        if base in self.aliases: return self.type(self.aliases[base], where)
        if base in self.opaque: return self.c3_struct(re.sub(r'T$', '', self.opaque[base])) + '*', PTR, PTR, False
        if base in FN_TYPEDEFS: return FN_TYPEDEFS[base], PTR, PTR, True
        if base in self.fn_types: raise SystemExit(f'{where}: fn typedef {base} has no C3 mapping (FN_TYPEDEFS)')
        if base in self.structs:
            _, size, align = self.layout(base)
            return self.c3_struct(base), size, align, False
        raise SystemExit(f'{where}: type {ctype!r} not understood')

    def layout(self, name):
        members, off, align = [], 0, 1
        for m in self.structs[name]:
            if m[0] == 'fn':
                ty, size, a, fn = None, PTR, PTR, True
            else:
                ty, size, a, fn = self.type(m[0], f'{name}.{m[1]}')
            start = (off + a - 1) // a * a
            members.append((m, ty, start, size, fn))
            off, align = start + size, max(align, a)
        return members, (off + align - 1) // align * align, align

    def c3_fn(self, ret, params, where):
        rty = 'void' if ret == 'void' else self.type(ret, where)[0]
        return f'fn {rty}({", ".join(self.type(t, where)[0] + " " + n for t, n in params)})'


def generate():
    text = HEADER.read_text(encoding='utf-8')
    if '\r' in text: raise SystemExit('include/rhift.h: CRLF line endings (repo stores LF)')
    h = Header(text)
    c3 = ['// GENERATED by tools/bindings/abi.py from include/rhift.h (ground truth); do not edit.',
          '// Header constants as C3 consts + the checks that the hand-written mirror (abi.c3) matches the header.',
          'module rhift;', 'import rhift::pal;', '']
    cc, pins = [], []
    for name, v, status in h.defines:
        c3name = ('STATUS_' if status else '') + name[len('RHIFT_'):]
        ty = 'int' if status else ('ulong' if v > 0xFFFFFFFF else 'uint')
        c3.append(f'const {ty} {c3name} = {c3_int_literal(v) if v >= 0 else v};')
        cc.append(f'_Static_assert({name} == {c_int_literal(v)}, "{name}");')
    c3 += ['', '// Layout + member types (same numbers as tests/c/layout_abi.c and the header pins).']
    sig_aliases, sig_checks = [], []
    for sname in h.structs:
        members, size, align = h.layout(sname)
        x = h.c3_struct(sname)
        c3.append(f'$assert {x}::size == {size} && {x}::alignment == {align} && {x}::members.len == {len(members)} : "{x} layout";')
        pins.append(f'RHIFT_STATIC_ASSERT(sizeof({sname}) == {size} && RHIFT_ALIGNOF({sname}) == {align}, "{sname} layout");')
        sig_checks.append(f'\t{x} {x.lower()}_v;')
        for m, ty, off, msize, fn in members:
            mname = m[1]
            c3.append(f'$assert $reflect({x}.{mname}).offset == {off} : "{x}.{mname} offset";')
            pins.append(f'RHIFT_STATIC_ASSERT(offsetof({sname}, {mname}) == {off} && sizeof((({sname} *)0)->{mname}) == {msize}, '
                        f'"{sname}.{mname}");')
            if m[0] == 'fn':
                alias = f'AbiSig{x}_{mname}'
                sig_aliases.append(f'alias {alias} @private = {h.c3_fn(m[2], m[3], f"{sname}.{mname}")};')
                sig_checks.append(f'\t{alias} {x.lower()}_{mname} = {x.lower()}_v.{mname};')
                cparams = ', '.join(t for t, _ in m[3]) or 'void'
                cc.append(f'_Static_assert(_Generic((({sname} *)0)->{mname}, {m[2]} (*)({cparams}): 1, default: 0), '
                          f'"{sname}.{mname} type");')
            elif fn:
                c_fn = m[0]
                ret, params = h.fn_types[c_fn]
                alias = f'AbiSig{x}_{mname}'
                sig_aliases.append(f'alias {alias} @private = {h.c3_fn(ret, params, c_fn)};')
                sig_checks.append(f'\t{alias} {x.lower()}_{mname} = {x.lower()}_v.{mname};')
                cparams = ', '.join(t for t, _ in params) or 'void'
                cc.append(f'_Static_assert(_Generic((({sname} *)0)->{mname}, {c_fn}: 1, default: 0) && '
                          f'_Generic(({c_fn})0, {ret} (*)({cparams}): 1, default: 0), "{sname}.{mname} type");')
            else:
                c3.append(f'$assert $Typeof(({x}){{}}.{mname})::typeid == {ty}::typeid : "{x}.{mname} type";')
                arr = re.fullmatch(r'(.+?)\[(\d+)\]', m[0])
                if arr:  # an array decays in _Generic: match the pointer-to-array type instead
                    cc.append(f'_Static_assert(_Generic(&(({sname} *)0)->{mname}, {arr.group(1)} (*)[{arr.group(2)}]: 1, '
                              f'default: 0), "{sname}.{mname} type");')
                    continue
                cc.append(f'_Static_assert(_Generic((({sname} *)0)->{mname}, {m[0]}: 1, default: 0), "{sname}.{mname} type");')
    for name, ret, params in h.exports:
        alias = f'AbiSigExport_{name}'
        sig_aliases.append(f'alias {alias} @private = {h.c3_fn(ret, params, name)};')
        sig_checks.append(f'\t{alias} export_{name} = &{EXPORTS[name]};')
        cparams = ', '.join(t for t, _ in params) or 'void'
        cc.append(f'_Static_assert(_Generic(&{name}, {ret} (*)({cparams}): 1, default: 0), "{name} type");')
    c3 += ['', '// Signatures: C3 converts a function pointer implicitly only between equal signatures (parameter names',
           '// ignored), so each assignment below fails to compile if the mirror drifts from the header.'] + sig_aliases
    c3 += ['', 'fn void abi_signature_checks() @private', '{'] + sig_checks + ['}']
    c_out = ['/* GENERATED by tools/bindings/abi.py; do not edit. cl /std:c11: include/rhift.h as compiled has the',
             '   layout + values src/rhift/abi_layout.c3 asserts on the C3 side. */',
             '#include <stdio.h>', '#include "rhift.h"', '']
    c_out += pins + cc + ['', 'int main(void)', '{',
                          f'    puts("layout_abi: {len(pins) + len(cc)} static checks match rhift.h ({len(h.structs)} structs, '
                          f'{len(h.defines)} defines)");', '    return 0;', '}']
    block = [BEGIN, '#if UINTPTR_MAX == 0xFFFFFFFFFFFFFFFFu'] + pins + ['#endif', END]
    new_header = text[:text.index(BEGIN)] + '\n'.join(block) + text[text.index(END) + len(END):]
    return {OUT_C3: '\n'.join(c3) + '\n', OUT_C: '\n'.join(c_out) + '\n', HEADER: new_header}


if __name__ == '__main__':
    run('abi', generate)

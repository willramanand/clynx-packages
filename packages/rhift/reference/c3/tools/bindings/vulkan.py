"""Vulkan binding generator (M0 step 0.4; grown from the 0.1 prototype).

Reads the Vulkan SDK registry + headers pinned (path + sha256) in dependencies.json `vulkan_sdk.headers` and emits:
  - src/backend/vulkan/gen/vulkan.c3 (module rhift::backend::vulkan::gen, every OS): the FEATURES + EXTENSIONS
    selection (union of their `<require>` blocks, `depends` evaluated against the selection; `api` filter keeps
    `vulkan` only, so vulkansc variants are dropped everywhere; `supported="disabled"` extensions refused), with
    every type those blocks and the selected commands reach: structs / unions (complete, registry member order),
    enums + bitmask FlagBits with all selected values, handles, base types, function pointers, API constants,
    API version defines, extension name / spec version constants, a PFN alias per command, and generated loader
    tables (global / instance / device) filled through vkGetInstanceProcAddr / vkGetDeviceProcAddr (no externs:
    the backend loads the loader library itself). C3 `$assert`s pin every struct size / member offset and every
    mapped type's size + signedness.
  - tests/c/layout_vulkan.c (cl /std:c11 vs the pinned SDK headers): the same layouts, enum / constant / define
    values, command + function-pointer signatures (_Generic on the SDK PFN type against the registry spelling),
    type-map kinds and extension name strings.

Platform types (registry `requires` = windows.h / X11/Xlib.h / wayland-client.h) map by PLATFORM; Xlib's Window /
VisualID are C `unsigned long` = 8 bytes on LP64 (the only Xlib target). layout_vulkan.c compiles on both hosts:
real windows.h under _WIN32 (cl gate), Win32 stand-ins elsewhere (gcc, Linux suite 0.2c); real X11/Xlib.h when
RHIFT_REAL_XLIB is defined (Linux suite, libx11-dev present), uint64_t stand-ins otherwise; XCB likewise
(xcb_window_t / xcb_visualid_t = uint32_t; real xcb/xcb.h under RHIFT_REAL_XCB, libxcb1-dev). Each platform type's
size + signedness is asserted only against its real header (stand-ins would make it a tautology).
"""
import os
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_common import DEPS, ROOT, c3_ident, c3_int_literal, c_int_literal, eval_c_int, read_pinned, run, to_i32  # noqa: E402

PIN = DEPS['vulkan_sdk']
SDK_VERSION = PIN['version']
SDK = Path(os.environ.get('VULKAN_SDK') or PIN['root'])  # may relocate; file identity stays pinned by sha256
REGISTRY = 'share/vulkan/registry/vk.xml'
FEATURES = ['VK_VERSION_1_0', 'VK_VERSION_1_1', 'VK_VERSION_1_2', 'VK_VERSION_1_3']
EXTENSIONS = ['VK_KHR_surface', 'VK_KHR_win32_surface', 'VK_KHR_wayland_surface', 'VK_KHR_xlib_surface',
              'VK_KHR_xcb_surface', 'VK_KHR_swapchain', 'VK_KHR_swapchain_mutable_format', 'VK_EXT_debug_utils',
              'VK_KHR_maintenance5', 'VK_EXT_layer_settings', 'VK_EXT_validation_features', 'VK_EXT_device_fault']
MODULE = 'rhift::backend::vulkan::gen'
OUT_C3 = ROOT / 'src/backend/vulkan/gen/vulkan.c3'
OUT_C = ROOT / 'tests/c/layout_vulkan.c'

C_TYPES = {  # C scalar -> (C3 type, kind: s/u/f<N>, x1 = char)
    'char': ('char', 'x1'), 'float': ('float', 'f4'), 'double': ('double', 'f8'),
    'uint8_t': ('char', 'u1'), 'int8_t': ('ichar', 's1'), 'uint16_t': ('ushort', 'u2'), 'int16_t': ('short', 's2'),
    'uint32_t': ('uint', 'u4'), 'int32_t': ('int', 's4'), 'uint64_t': ('ulong', 'u8'), 'int64_t': ('long', 's8'),
    'size_t': ('usz', 'u8'), 'int': ('int', 's4'),
}
PLATFORM = {  # registry platform type -> (C3 by-value type or None = opaque, kind)
    'HINSTANCE': ('void*', 'ptr'), 'HWND': ('void*', 'ptr'), 'HMONITOR': ('void*', 'ptr'), 'HANDLE': ('void*', 'ptr'),
    'DWORD': ('uint', 'u4'), 'LPCWSTR': ('ushort*', 'ptr'), 'SECURITY_ATTRIBUTES': (None, None),
    'Display': (None, None), 'wl_display': (None, None), 'wl_surface': (None, None),
    'Window': ('ulong', 'u8'), 'VisualID': ('ulong', 'u8'),  # XID = unsigned long, LP64
    'xcb_connection_t': (None, None), 'xcb_window_t': ('uint', 'u4'), 'xcb_visualid_t': ('uint', 'u4'),  # uint32_t XIDs
}
PTR = 8
LOADER = 'vkGetInstanceProcAddr'  # resolved from the loader library by the backend, not through a table


def for_vulkan(el):
    api = el.get('api')
    return api is None or 'vulkan' in api.split(',')


def text_of(el):
    """Element text without <comment> children (registry decl text, e.g. 'const <type>X</type>* <name>p</name>')."""
    out = el.text or ''
    for child in el:
        if child.tag != 'comment':
            out += text_of(child)
        out += child.tail or ''
    return ' '.join(out.split())


def eval_depends(expr, enabled):
    """Registry `depends`: names joined by '+' (and) / ',' (or) with parentheses; unknown names are false."""
    toks = re.findall(r'[\w:]+|[+,()]', expr)
    pos = 0

    def atom():
        nonlocal pos
        t = toks[pos]; pos += 1
        if t == '(':
            v = alt()
            pos += 1  # ')'
            return v
        return t in enabled

    def conj():
        nonlocal pos
        v = atom()
        while pos < len(toks) and toks[pos] == '+':
            pos += 1; v = atom() and v
        return v

    def alt():
        nonlocal pos
        v = conj()
        while pos < len(toks) and toks[pos] == ',':
            pos += 1; v = conj() or v
        return v
    v = alt()
    if pos != len(toks): raise SystemExit(f'depends not understood: {expr!r}')
    return v


class Registry:
    def __init__(self, root):
        self.types = {}  # name -> element (vulkan api only), registry order
        for t in root.find('types').findall('type'):
            if not for_vulkan(t): continue
            name = t.get('name') or (t.find('name').text if t.find('name') is not None else None) or \
                (t.find('proto/name').text if t.find('proto/name') is not None else None)
            if name: self.types[name] = t
        self.constants = {}  # API Constants: name -> (C type, value text)
        self.enum_blocks = {}  # enum type -> (block element, [enum elements])
        for enums in root.findall('enums'):
            if enums.get('name') == 'API Constants':
                for e in enums.findall('enum'):
                    if for_vulkan(e): self.constants[e.get('name')] = e
                continue
            self.enum_blocks[enums.get('name')] = (enums, [e for e in enums.findall('enum') if for_vulkan(e)])
        self.commands = {}
        for c in root.find('commands').findall('command'):
            if not for_vulkan(c): continue
            name = c.get('name') or c.find('proto/name').text
            self.commands[name] = c
        self.features = {f.get('name'): f for f in root.findall('feature') if for_vulkan(f)}
        self.extensions = {e.get('name'): e for e in root.find('extensions').findall('extension')}

    def follow(self, name):
        t = self.types.get(name)
        seen = 0
        while t is not None and t.get('alias') and seen < 8:
            name = t.get('alias'); t = self.types.get(name); seen += 1
        return name, t


def ext_value(e, number):
    if e.get('bitpos') is not None: return 1 << int(e.get('bitpos'))
    if e.get('offset') is not None:
        v = 1000000000 + (int(e.get('extnumber') or number) - 1) * 1000 + int(e.get('offset'))
        return -v if e.get('dir') == '-' else v
    if e.get('value') is not None: return e.get('value')
    return None


def command_definition(reg, cmd):
    """The element holding a command's signature: itself, or the command it aliases (H.2c: an alias of a command only a
    later core version selects, VK_KHR_maintenance5 -> 1.4). A missing / non-vulkan target or an alias chain is red,
    never a guessed signature."""
    target = cmd.get('alias')
    if target is None: return cmd
    defined = reg.commands.get(target)
    if defined is None: raise SystemExit(f'vk.xml: command {cmd.get("name")} aliases {target}: not found (api vulkan)')
    if defined.get('alias') or defined.find('proto') is None:
        raise SystemExit(f'vk.xml: command {cmd.get("name")} aliases {target}, itself an alias: chain not supported')
    return defined


def promote_enum_aliases(reg, values):
    """An extension alias of a value only a later core version defines (VK_KHR_maintenance5's *_KHR names for 1.4
    values) has no target in the selection: it takes the value the defining (unselected) block gives the target
    (registry definition, extnumber / offset), so the alias name is emitted and checked vs the SDK as any other.
    `values`: enum type -> [(name, value or ('alias', target))], updated in place. H.2c: a target name defined twice
    with different values is red (first-wins would pick one silently); a target defined nowhere stays an alias, which
    resolve() then refuses."""
    unselected = {}  # enum name -> (element, extension number) over every feature / extension block
    num = lambda v: int(v, 0) if isinstance(v, str) and re.fullmatch(r'-?(0x[0-9A-Fa-f]+|[0-9]+)', v) else v
    for blk in list(reg.features.values()) + list(reg.extensions.values()):
        number = blk.get('number') if blk.tag == 'extension' else None
        for req in blk.findall('require'):
            for el in req.findall('enum'):
                if not el.get('extends') or el.get('alias') or not for_vulkan(el): continue
                name = el.get('name')
                if name in unselected:
                    a, b = num(ext_value(*unselected[name])), num(ext_value(el, number))
                    if a != b: raise SystemExit(f'vk.xml: enum {name} defined with different values ({a} vs {b})')
                    continue
                unselected[name] = (el, number)
    for tname, vals in values.items():
        defined = {n for n, _ in vals}
        for i, (n, v) in enumerate(vals):
            if isinstance(v, tuple) and v[1] not in defined and v[1] in unselected:
                el, number = unselected[v[1]]
                vals[i] = (n, ext_value(el, number))


class Selection:
    """Union of the selected features' + extensions' <require> blocks (api + depends filtered)."""
    def __init__(self, reg):
        self.reg = reg
        blocks = []
        enabled, queue = [], list(FEATURES)
        while queue:  # feature `depends` closure (VK_VERSION_1_x -> internal BASE / COMPUTE / GRAPHICS blocks)
            n = queue.pop(0)
            if n in enabled: continue
            if n not in reg.features: raise SystemExit(f'vk.xml: feature {n} not found (api vulkan)')
            enabled.append(n)
            dep = reg.features[n].get('depends')
            if dep: queue += re.findall(r'\w+', dep)
        self.feature_names = enabled
        for n in EXTENSIONS:
            e = reg.extensions.get(n)
            if e is None: raise SystemExit(f'vk.xml: extension {n} not found')
            sup = (e.get('supported') or '').split(',')
            if 'disabled' in sup or 'vulkan' not in sup: raise SystemExit(f'vk.xml: extension {n} not supported for vulkan')
        enabled_set = set(enabled) | set(EXTENSIONS)
        for n in EXTENSIONS:
            dep = reg.extensions[n].get('depends')
            if dep and not eval_depends(dep, enabled_set): raise SystemExit(f'{n}: depends {dep!r} not selected')
        self.enabled = enabled_set
        for n in [f for f in reg.features if f in enabled_set]:  # registry order
            blocks.append((reg.features[n], None, n))
        for n in EXTENSIONS:
            blocks.append((reg.extensions[n], int(reg.extensions[n].get('number')), n))
        self.types, self.commands, self.ext_enums, self.ext_consts = [], [], [], []
        self.enum_refs = set()  # API constants / enum values named by a require block
        self.command_origin = {}
        for block, number, origin in blocks:
            for req in block.findall('require'):
                if not for_vulkan(req): continue
                if req.get('depends') and not eval_depends(req.get('depends'), enabled_set): continue
                for el in req:
                    if not for_vulkan(el): continue
                    if el.tag == 'type' and el.get('name') not in self.types: self.types.append(el.get('name'))
                    elif el.tag == 'command' and el.get('name') not in self.commands:
                        self.commands.append(el.get('name')); self.command_origin[el.get('name')] = origin
                    elif el.tag == 'enum':
                        if el.get('extends'): self.ext_enums.append((el, number))
                        elif el.get('value') is not None or el.get('alias'):
                            self.ext_consts.append((el, origin))
                        else:
                            self.enum_refs.add(el.get('name'))


class Gen:
    def __init__(self, reg):
        self.reg = reg
        self.emit = []  # selected type names in registry order (filled by close())
        self.wanted = set()
        self.layouts = {}
        self.kinds = {}  # C name -> (C3 type, kind)

    def want(self, name):
        if name in self.wanted or name in C_TYPES or name in PLATFORM or name == 'void': return
        if name not in self.reg.types: raise SystemExit(f'vk.xml: type {name} not found')
        self.wanted.add(name)
        t = self.reg.types[name]
        cat = t.get('category')
        if t.get('alias'): self.want(t.get('alias')); return
        if cat in ('struct', 'union'):
            for m in t.findall('member'):
                if for_vulkan(m): self.want(m.find('type').text)
        elif cat == 'bitmask':
            self.want(t.find('type').text)
            bits = t.get('requires') or t.get('bitvalues')
            if bits: self.want(bits)
        elif cat == 'basetype' and t.find('type') is not None:
            self.want(t.find('type').text)
        elif cat == 'funcpointer':
            self.want(t.find('proto/type').text)
            for p in t.findall('param'): self.want(p.find('type').text)

    def close(self, sel):
        for n in sel.types:
            t = self.reg.types.get(n)
            if t is None or t.get('category') in ('include', 'define') or n in PLATFORM: continue
            if t.get('category') is None and t.get('requires'): continue  # vk_platform / platform header types
            self.want(n)
        for c in sel.commands:
            cmd = self.reg.commands[c]
            if cmd.get('alias') in sel.commands: continue
            cmd = command_definition(self.reg, cmd)  # alias of an unselected (later) command
            self.want(cmd.find('proto/type').text)
            for p in cmd.findall('param'):
                if for_vulkan(p): self.want(p.find('type').text)
        self.emit = [n for n in self.reg.types if n in self.wanted]

    # --- type model -----------------------------------------------------------------------------------------
    def value(self, name, where):
        """(C3 by-value spelling, size, align) of a named type."""
        if name in C_TYPES:
            ty, kind = C_TYPES[name]
            n = int(kind[1:]); return ty, n, n
        if name in PLATFORM:
            ty, kind = PLATFORM[name]
            if ty is None: raise SystemExit(f'{where}: platform type {name} by value')
            n = PTR if kind == 'ptr' else int(kind[1:]); return ty, n, n
        final, t = self.reg.follow(name)
        cat = t.get('category')
        if cat in ('struct', 'union'):
            _, size, align = self.layout(final)
            return name, size, align
        if cat == 'enum':
            bits = self.reg.enum_blocks.get(final, (None,))[0]
            wide = bits is not None and bits.get('bitwidth') == '64'
            return name, 8 if wide else 4, 8 if wide else 4
        if cat in ('bitmask', 'basetype'):
            base = t.find('type')
            if base is None: raise SystemExit(f'{where}: opaque basetype {name} by value')
            _, size, align = self.value(base.text, where)
            return name, size, align
        if cat == 'handle': return name, 8, 8
        if cat == 'funcpointer': return name, PTR, PTR
        raise SystemExit(f'{where}: type {name} ({cat}) by value')

    def decl(self, el, where):
        """<member>/<param> -> (C3 type, name, size, align, dims)."""
        tname = el.find('type').text
        name = el.find('name').text
        stars = (el.find('type').tail or '').count('*')
        tail = el.find('name').tail or ''
        if re.match(r'\s*:', tail): raise SystemExit(f'{where}.{name}: bitfield member')
        dims = []
        for m in re.finditer(r'\[\s*(\w*)\s*\]', text_of(el)[text_of(el).find(name):]):
            d = m.group(1)
            if not d:
                enum = el.find('enum')
                if enum is None: raise SystemExit(f'{where}.{name}: array size missing')
                d = enum.text
            dims.append(int(d) if d.isdigit() else self.const_value(d))
        if stars:
            if tname == 'void' or tname in PLATFORM and PLATFORM[tname][0] is None: inner = 'void'
            elif tname in C_TYPES: inner = C_TYPES[tname][0]
            elif tname in PLATFORM: inner = PLATFORM[tname][0]
            else: inner = tname  # registry type: spelled as itself (no layout needed behind a pointer)
            ty, size, align = inner + '*' * stars, PTR, PTR
        else:
            ty, size, align = self.value(tname, f'{where}.{name}')
        for d in dims: size *= d
        for d in reversed(dims): ty = f'{ty}[{d}]'
        return ty, name, size, align, dims

    def const_value(self, name):
        e = self.reg.constants.get(name)
        if e is None: raise SystemExit(f'API constant {name} not found')
        return eval_c_int(e.get('value'), {})

    def layout(self, name):
        if name in self.layouts: return self.layouts[name]
        t = self.reg.types[name]
        union = t.get('category') == 'union'
        members, off, align = [], 0, 1
        for m in t.findall('member'):
            if not for_vulkan(m): continue
            ty, mname, size, a, _ = self.decl(m, name)
            start = 0 if union else (off + a - 1) // a * a
            members.append((ty, mname, start, size, text_of(m)))
            off = max(off, size) if union else start + size
            align = max(align, a)
        self.layouts[name] = (members, (off + align - 1) // align * align, align)
        return self.layouts[name]

    def fn_type(self, proto_type, proto_tail, params, where):
        rstars = (proto_tail or '').count('*')
        rty = 'void' if proto_type == 'void' and not rstars else (
            ('void' if proto_type == 'void' else self.value(proto_type, where)[0]) + '*' * rstars)
        args = []
        for p in params:
            ty, n, _, _, dims = self.decl(p, where)
            if dims: ty = ty.split('[')[0] + '*'  # array parameter = pointer
            args.append(f'{ty} {c3_ident(n, where)}')
        return f'fn {rty}({", ".join(args)})'


def generate():
    files = PIN['headers']
    raw = read_pinned(SDK, files, 'vulkan_sdk')
    if REGISTRY not in raw: raise SystemExit(f'dependencies.json vulkan_sdk.headers lacks {REGISTRY}')
    reg = Registry(ET.fromstring(raw[REGISTRY]))
    sel = Selection(reg)
    gen = Gen(reg)
    gen.close(sel)
    c3, asserts, cc, runtime = [], [], [], []
    counts = {'structs': 0, 'consts': 0, 'sigs': 0, 'kinds': 0}

    def kind(cname, c3ty, k):
        gen.kinds.setdefault(cname, (c3ty, k))

    # API constants + version defines + extension constants.
    c3.append('// API constants, versions, extension names.')
    for name, e in reg.constants.items():
        if name not in sel.enum_refs: continue
        ctype, text = e.get('type'), e.get('value')
        if ctype == 'float':
            v = text.rstrip('fF')
            c3.append(f'const float {name} = {v};')
            runtime.append(f'    if ({name} != {v}f) {{ fprintf(stderr, "{name}\\n"); failures++; }}')
        else:
            bits = 64 if ctype == 'uint64_t' else 32
            v = eval_c_int(text, {}) & ((1 << bits) - 1)
            c3.append(f'const {"ulong" if bits == 64 else "uint"} {name} = {c3_int_literal(v)};')
            cc.append(f'_Static_assert({name} == {v}{"ull" if bits == 64 else "u"}, "{name}");')
        counts['consts'] += 1
    for name in gen.reg.types:
        t = gen.reg.types[name]
        if t.get('category') != 'define': continue
        body = text_of(t)
        m = re.search(r'#define\s+(VK_API_VERSION_1_[0-3]|VK_HEADER_VERSION)\s+(?:VK_MAKE_API_VERSION\s*\(([^)]*)\)|(\d+))', body)
        if not m or m.group(1) != name: continue
        if m.group(2):
            variant, major, minor, patch = (int(x) for x in m.group(2).split(','))
            v = (variant << 29) | (major << 22) | (minor << 12) | patch
        else:
            v = int(m.group(3))
        c3.append(f'const uint {name} = {c3_int_literal(v)};')
        cc.append(f'_Static_assert({name} == {v}u, "{name}");')
        counts['consts'] += 1
    for e, origin in sel.ext_consts:
        name, v = e.get('name'), e.get('value')
        if e.get('alias'): continue
        if v.startswith('"'):
            c3.append(f'const char* {name} = {v};')
            runtime.append(f'    if (strcmp({name}, {v}) != 0) {{ fprintf(stderr, "{name}\\n"); failures++; }}')
        else:
            iv = eval_c_int(v, {})
            c3.append(f'const uint {name} = {c3_int_literal(iv)};')
            cc.append(f'_Static_assert({name} == {iv}u, "{name}");')
        counts['consts'] += 1

    # Enum values per type: base block + selected extends (registry order; first definition wins; aliases resolved).
    values = {}  # enum type -> [(name, value or ('alias', target))]
    for tname, (block, els) in reg.enum_blocks.items():
        values[tname] = []
        for e in els:
            values[tname].append((e.get('name'), ('alias', e.get('alias')) if e.get('alias') else ext_value(e, None)))
    for e, number in sel.ext_enums:
        tgt = values.setdefault(e.get('extends'), [])
        name = e.get('name')
        if any(n == name for n, _ in tgt): continue
        tgt.append((name, ('alias', e.get('alias')) if e.get('alias') else ext_value(e, number)))

    def resolve(tname, v, depth=0):
        if not isinstance(v, tuple): return v
        target = dict(values[tname]).get(v[1])
        if target is None or depth > 8: raise SystemExit(f'{tname}: enum alias {v[1]} not resolved')
        return resolve(tname, target, depth + 1)

    promote_enum_aliases(reg, values)

    c3.append('')
    c3.append('// Types (registry order).')
    pfn_lines, struct_blocks = [], []
    for name in gen.emit:
        t = reg.types[name]
        cat = t.get('category')
        if t.get('alias'):
            target = t.get('alias')
            c3.append(f'alias {name} = {target};')
            continue
        if cat == 'basetype':
            base = t.find('type')
            if base is None: continue  # opaque platform basetype (pointer use only)
            ty = gen.value(base.text, name)[0]
            c3.append(f'alias {name} = {ty};')
            kind(name, name, None)
        elif cat == 'bitmask':
            c3.append(f'alias {name} = {t.find("type").text};')
            kind(name, name, None)
        elif cat == 'handle':
            dispatchable = t.find('type').text == 'VK_DEFINE_HANDLE'
            c3.append(f'typedef {name} = {"void*" if dispatchable else "ulong"};')
            kind(name, name, 'ptr' if dispatchable else 'x8')
        elif cat == 'enum':
            block = reg.enum_blocks.get(name, (None, []))[0]
            bitmask = block is not None and block.get('type') == 'bitmask'
            wide = block is not None and block.get('bitwidth') == '64'
            base = 'ulong' if wide else ('uint' if bitmask else 'int')
            c3.append('')
            c3.append(f'alias {name} = {base};')
            kind(name, name, None)
            for vname, v in values.get(name, []):
                v = resolve(name, v)
                if isinstance(v, str): v = eval_c_int(v, {})
                cname = vname.upper()
                if wide:
                    v &= (1 << 64) - 1
                    c3.append(f'const {name} {cname} = {c3_int_literal(v)};')
                    runtime.append(f'    if ((uint64_t){vname} != {v}ull) {{ fprintf(stderr, "{vname}\\n"); failures++; }}')
                elif bitmask:
                    v &= 0xFFFFFFFF
                    c3.append(f'const {name} {cname} = {c3_int_literal(v)};')
                    cc.append(f'_Static_assert((unsigned)({vname}) == {v}u, "{vname}");')
                else:
                    v = to_i32(v)
                    c3.append(f'const {name} {cname} = {v};')
                    cc.append(f'_Static_assert((int)({vname}) == {c_int_literal(v)}, "{vname}");')
                counts['consts'] += 1
        elif cat == 'funcpointer':
            proto = t.find('proto')
            params = t.findall('param')
            pfn_lines.append(f'alias {name} = {gen.fn_type(proto.find("type").text, proto.find("type").tail, params, name)};')
            ret = text_of(proto).replace(name, '').strip()
            cparams = ', '.join(text_of(p) for p in params) or 'void'
            cc.append(f'_Static_assert(_Generic(({name})0, {ret} (VKAPI_PTR *)({cparams}): 1, default: 0), "{name}");')
            counts['sigs'] += 1
        elif cat in ('struct', 'union'):
            members, size, align = gen.layout(name)
            body = [f'\t{ty} {c3_ident(m, name)};' for ty, m, _, _, _ in members]
            struct_blocks += ['', f'{cat} {name}', '{'] + body + ['}']
            for ty, m, off, msize, _ in members:
                asserts.append(f'$assert $reflect({name}.{c3_ident(m, name)}).offset == {off};')
                cc.append(f'_Static_assert(offsetof({name}, {m}) == {off} && sizeof((({name} *)0)->{m}) == {msize}, "{name}.{m}");')
            asserts.append(f'$assert {name}::size == {size};')
            cc.append(f'_Static_assert(sizeof({name}) == {size} && _Alignof({name}) == {align}, "{name} layout");')
            counts['structs'] += 1
        elif cat is None:
            continue
        else:
            raise SystemExit(f'{name}: unhandled category {cat}')
    c3 += [''] + pfn_lines + struct_blocks

    # Commands: PFN alias each, then loader tables.
    c3 += ['', '// Commands (PFN_<name>, as vulkan_core.h).']
    levels = {'global': [], 'instance': [], 'device': []}
    for cname in sel.commands:
        cmd = reg.commands[cname]
        if cmd.get('alias') in sel.commands:
            c3.append(f'alias PFN_{cname} = PFN_{cmd.get("alias")};')
            target = reg.commands[cmd.get('alias')]
        else:
            # An alias of a command only a later core version selects (VK_KHR_maintenance5 → 1.4) takes the target's
            # signature under its own name.
            defined = command_definition(reg, cmd)
            dname = defined.get('name') or defined.find('proto/name').text
            cmd = defined
            proto = cmd.find('proto')
            params = [p for p in cmd.findall('param') if for_vulkan(p)]
            c3.append(f'alias PFN_{cname} = {gen.fn_type(proto.find("type").text, proto.find("type").tail, params, cname)};')
            ret = text_of(proto).replace(dname, '').strip()
            cparams = ', '.join(text_of(p) for p in params) or 'void'
            cc.append(f'_Static_assert(_Generic((PFN_{cname})0, {ret} (VKAPI_PTR *)({cparams}): 1, default: 0), "{cname}");')
            counts['sigs'] += 1
            target = cmd
        if cname == LOADER: continue
        first = target.find('param/type').text if target.find('param/type') is not None else None
        if cname == 'vkGetDeviceProcAddr' or first in ('VkInstance', 'VkPhysicalDevice'): level = 'instance'
        elif first in ('VkDevice', 'VkQueue', 'VkCommandBuffer'): level = 'device'
        else: level = 'global'
        levels[level].append(cname)
    for level, getter, owner in (('global', 'PFN_vkGetInstanceProcAddr', None),
                                 ('instance', 'PFN_vkGetInstanceProcAddr', 'VkInstance'),
                                 ('device', 'PFN_vkGetDeviceProcAddr', 'VkDevice')):
        sname = f'Vk{level.capitalize()}Fns'
        c3 += ['', f'// {level.capitalize()}-level commands. load() fills every slot it can and returns the number of '
                   'core (feature) commands that did not resolve; extension slots stay null when absent.',
               f'struct {sname}', '{']
        c3 += [f'\tPFN_{c} {c[2].lower() + c[3:]};' for c in levels[level]]
        c3 += ['}', '']
        args = f'{getter} get' + (f', {owner} owner' if owner else '')
        obj = 'owner' if owner else '(VkInstance)null'
        c3 += [f'fn uint {sname}.load(&self, {args})', '{', '\tuint missing;']
        for c in levels[level]:
            field = c[2].lower() + c[3:]
            c3.append(f'\tself.{field} = (PFN_{c})get({obj}, "{c}");')
            if sel.command_origin[c] in sel.feature_names: c3.append(f'\tif (!self.{field}) missing++;')
        c3 += ['\treturn missing;', '}']

    # Type-map kinds (both sides): every alias / handle / enum, plus the C scalars + platform types used.
    kind_c = []
    for cname in sorted(gen.kinds):
        c3ty, k = gen.kinds[cname]
        if k is None:
            _, size, _ = gen.value(cname, cname)
            final, t = reg.follow(cname)
            base = t.find('type').text if t.get('category') in ('bitmask', 'basetype') else None
            while base and base not in C_TYPES:
                base = reg.types[base].find('type').text
            if base: k = C_TYPES[base][1]
            else:
                block = reg.enum_blocks.get(final, (None,))[0]
                bitmask = block is not None and block.get('type') == 'bitmask'
                k = ('u' if bitmask else 's') + str(size)
        size = PTR if k == 'ptr' else int(k[1:])
        conds, c3c = [f'sizeof({cname}) == {size}'], [f'{c3ty}::size == {size}']
        if k[0] in 'su':
            # C enum types are int (MSVC); a bitmask FlagBits enum is unsigned only in C3 (values are bit sets).
            is_c_enum = reg.follow(cname)[1].get('category') == 'enum'
            if not is_c_enum: conds.append(f'(({cname})-1 {"<" if k[0] == "s" else ">"} 0)')
            c3c.append(f'{c3ty}::min {"<" if k[0] == "s" else "=="} 0')
        if k[0] == 'f': conds.append(f'(({cname})0.5 != 0)')
        kind_c.append(f'_Static_assert({" && ".join(conds)}, "{cname}: {k}");')
        asserts.append(f'$assert {" && ".join(c3c)} : "{cname}";')
        counts['kinds'] += 1

    head = [f'// GENERATED by tools/bindings/vulkan.py from pinned Vulkan SDK {SDK_VERSION} vk.xml; do not edit.',
            '// Khronos registry: Apache-2.0 OR MIT. Selection: ' + ', '.join(FEATURES) + ', ' + ', '.join(EXTENSIONS) + '.',
            '// Checked by tests/c/layout_vulkan.c (cl vs the pinned SDK headers) and by the $asserts at the end.',
            f'module {MODULE};', '']
    text = '\n'.join(head + c3 + ['', '// Layout + type-map pins (same numbers as the cl check).'] + asserts)
    text = re.sub(r'\n{3,}', '\n\n', text).rstrip() + '\n'
    ctext = ['/* GENERATED by tools/bindings/vulkan.py; do not edit. cl /std:c11 against the pinned SDK headers: every',
             '   struct layout, enum / constant value, command + function-pointer signature and type mapping of',
             '   src/backend/vulkan/gen/vulkan.c3 must match vulkan_core.h + the selected platform headers. */',
             '#include <stddef.h>', '#include <stdint.h>', '#include <stdio.h>', '#include <string.h>',
             '#include <vulkan/vulkan_core.h>',
             '#ifdef _WIN32', '#include <windows.h>', '#else',
             '/* Win32 stand-ins for the gcc (Linux) run; checked only against real windows.h under _WIN32. */',
             'typedef void *HINSTANCE, *HWND, *HMONITOR, *HANDLE;', 'typedef uint32_t DWORD;',
             'typedef const unsigned short *LPCWSTR;', 'typedef struct _SECURITY_ATTRIBUTES SECURITY_ATTRIBUTES;',
             '#endif', '#include <vulkan/vulkan_win32.h>',
             '#ifdef RHIFT_REAL_XLIB', '#include <X11/Xlib.h>', '#else',
             '/* Xlib stand-ins (LP64 X11: XID = unsigned long = 8 bytes); real check: RHIFT_REAL_XLIB (Linux suite). */',
             'typedef struct _XDisplay Display;', 'typedef uint64_t Window;', 'typedef uint64_t VisualID;', '#endif',
             '#include <vulkan/vulkan_xlib.h>', 'struct wl_display;', 'struct wl_surface;',
             '#include <vulkan/vulkan_wayland.h>',
             '#ifdef RHIFT_REAL_XCB', '#include <xcb/xcb.h>', '#else',
             '/* XCB stand-ins (xcb_window_t / xcb_visualid_t = uint32_t); real check: RHIFT_REAL_XCB (libxcb1-dev). */',
             'typedef struct xcb_connection_t xcb_connection_t;', 'typedef uint32_t xcb_window_t;',
             'typedef uint32_t xcb_visualid_t;', '#endif', '#include <vulkan/vulkan_xcb.h>', '']
    # Platform type kinds vs the real header only (same rule as kind_c: size, then signedness for integers).
    plat = {'_WIN32': ['HINSTANCE', 'HWND', 'HMONITOR', 'HANDLE', 'DWORD', 'LPCWSTR'], 'RHIFT_REAL_XLIB': ['Window', 'VisualID'],
            'RHIFT_REAL_XCB': ['xcb_window_t', 'xcb_visualid_t']}
    for guard, names in plat.items():
        ctext.append(f'#ifdef {guard}')
        for n in names:
            k = PLATFORM[n][1]
            conds = [f'sizeof({n}) == {PTR if k == "ptr" else int(k[1:])}']
            if k[0] in 'su': conds.append(f'(({n})-1 {"<" if k[0] == "s" else ">"} 0)')
            ctext.append(f'_Static_assert({" && ".join(conds)}, "{n}: {k} (real header)");')
        ctext.append('#endif')
    ctext.append('')
    nstatic = len(cc) + len(kind_c)
    ctext += cc + kind_c + ['', 'int main(void)', '{', '    int failures = 0;'] + runtime + [
        '    if (failures) return 1;',
        '#ifdef RHIFT_REAL_XLIB',
        '    puts("layout_vulkan: Xlib Window / VisualID checked against real X11/Xlib.h");',
        '#endif',
        f'    puts("layout_vulkan: {nstatic} static + {len(runtime)} runtime checks match SDK ({counts["structs"]} '
        f'structs, {counts["sigs"]} signatures)");',
        '    return 0;', '}']
    return {OUT_C3: text, OUT_C: '\n'.join(ctext) + '\n'}


if __name__ == '__main__':
    run('vulkan', generate)

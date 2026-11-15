"""Vulkan binding generator prototype (M0 step 0.1).

Reads the hash-pinned Vulkan SDK registry (vk.xml), selects an allowlist of commands / structs / enum constants
(structs pulled in transitively, members always complete and in registry order), and emits a C3 module plus a C
check program that cl compiles against the SDK's vulkan.h (struct sizes/offsets, enum values). Only `vulkan` API
variants are taken (vulkansc duplicates dropped). Grow into the full feature-scoped generator in 0.4.
"""
import argparse
import hashlib
import json
import os
import re
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SDK_PIN = json.loads((ROOT / 'dependencies.json').read_text(encoding='utf-8'))['vulkan_sdk']
SDK_VERSION = SDK_PIN['version']
# $VULKAN_SDK may relocate the SDK; vk.xml identity stays pinned by REGISTRY_SHA256.
SDK = Path(os.environ.get('VULKAN_SDK') or SDK_PIN['root'])
REGISTRY = SDK / 'share/vulkan/registry/vk.xml'
REGISTRY_SHA256 = '6839cfab5984681a9d589ce3eeb27501df8a0fe902148fee736397925dea5b68'
COMMANDS = [
    'vkEnumerateInstanceVersion', 'vkCreateInstance', 'vkDestroyInstance', 'vkEnumeratePhysicalDevices',
    'vkGetPhysicalDeviceProperties', 'vkGetPhysicalDeviceQueueFamilyProperties', 'vkGetPhysicalDeviceFeatures2',
    'vkCreateDevice', 'vkDestroyDevice', 'vkCreateSemaphore', 'vkDestroySemaphore', 'vkSignalSemaphore',
    'vkWaitSemaphores', 'vkGetSemaphoreCounterValue',
]
STRUCTS = [
    'VkApplicationInfo', 'VkInstanceCreateInfo', 'VkDeviceQueueCreateInfo', 'VkDeviceCreateInfo',
    'VkPhysicalDeviceFeatures2', 'VkPhysicalDeviceVulkan12Features', 'VkPhysicalDeviceVulkan13Features',
    'VkPhysicalDeviceProperties', 'VkQueueFamilyProperties', 'VkSemaphoreCreateInfo', 'VkSemaphoreTypeCreateInfo',
    'VkSemaphoreSignalInfo', 'VkSemaphoreWaitInfo',
]
ENUMS = ['VK_SUCCESS', 'VK_INCOMPLETE', 'VK_TIMEOUT', 'VK_QUEUE_GRAPHICS_BIT', 'VK_SEMAPHORE_TYPE_TIMELINE',
         'VK_PHYSICAL_DEVICE_TYPE_CPU']
OUT_C3 = ROOT / 'probes/feasibility/generated/vulkan.c3'
OUT_C = ROOT / 'probes/feasibility/generated/vulkan_check.c'

C_TYPES = {  # C base type -> (C3 type, size == alignment)
    'void': ('void', 0), 'char': ('char', 1), 'float': ('float', 4), 'double': ('double', 8),
    'uint8_t': ('char', 1), 'int8_t': ('ichar', 1), 'uint16_t': ('ushort', 2), 'int16_t': ('short', 2),
    'uint32_t': ('uint', 4), 'int32_t': ('int', 4), 'uint64_t': ('ulong', 8), 'int64_t': ('long', 8),
    'size_t': ('usz', 8),
}
PTR = 8


def for_vulkan(el):
    api = el.get('api')
    return api is None or 'vulkan' in api.split(',')


class Registry:
    def __init__(self, root):
        self.types, self.enum_values, self.constants, self.commands = {}, {}, {}, {}
        for t in root.find('types').findall('type'):
            name = t.get('name') or (t.find('.//name').text if t.find('.//name') is not None else None)
            if name and for_vulkan(t): self.types[name] = t
        for enums in root.findall('enums'):
            for e in enums.findall('enum'):
                if not for_vulkan(e): continue
                if enums.get('name') == 'API Constants' and e.get('value'):
                    self.constants[e.get('name')] = e.get('value')
                self.add_enum(e, None)
        for block in list(root.iter('feature')) + list(root.iter('extension')):
            number = block.get('number') if block.tag == 'extension' else None
            for req in block.iter('require'):
                for e in req.findall('enum'):
                    if e.get('extends') and for_vulkan(e): self.add_enum(e, number)
        for c in root.find('commands').findall('command'):
            if not for_vulkan(c): continue
            if c.get('alias'): self.commands.setdefault(c.get('name'), ('alias', c.get('alias'))); continue
            name = c.find('proto/name').text
            self.commands[name] = ('cmd', c)
        for e in list(self.enum_values):
            self.resolve(e)

    def add_enum(self, e, ext_number):
        name = e.get('name')
        if e.get('alias'): self.enum_values.setdefault(name, ('alias', e.get('alias'))); return
        if e.get('value') is not None:
            text = e.get('value').strip()
            if re.fullmatch(r'-?(0x[0-9a-fA-F]+|\d+)', text): self.enum_values[name] = int(text, 0)
            return  # Non-integer API constants (floats, ~0U) are handled via self.constants.
        if e.get('bitpos') is not None: self.enum_values[name] = 1 << int(e.get('bitpos')); return
        if e.get('offset') is not None:
            ext = int(e.get('extnumber') or ext_number)
            value = 1000000000 + (ext - 1) * 1000 + int(e.get('offset'))
            self.enum_values[name] = -value if e.get('dir') == '-' else value

    def resolve(self, name, depth=0):
        v = self.enum_values.get(name)
        if isinstance(v, tuple):
            if depth > 8: raise RuntimeError(f'enum alias loop: {name}')
            v = self.resolve(v[1], depth + 1)
            self.enum_values[name] = v
        return v

    def follow_alias(self, name):
        t = self.types.get(name)
        while t is not None and t.get('alias'):
            name = t.get('alias'); t = self.types.get(name)
        return name, t


class Gen:
    def __init__(self, reg):
        self.reg, self.structs, self.aliases, self.consts = reg, [], {}, {}

    def scalar(self, name):
        """C3 spelling + (size, align) of a non-pointer named type; registers aliases / structs it needs."""
        if name in C_TYPES: return C_TYPES[name][0], C_TYPES[name][1], C_TYPES[name][1]
        name, t = self.reg.follow_alias(name)
        if t is None: raise RuntimeError(f'unknown type {name}')
        cat = t.get('category')
        if cat == 'struct':
            if name not in self.structs: self.structs.append(name)
            size, align = self.layout(name)[1:]
            return name, size, align
        if cat == 'union': raise RuntimeError(f'unions not supported in prototype: {name}')
        if cat == 'enum':
            self.aliases[name] = 'alias {} = int;'
            return name, 4, 4
        if cat == 'bitmask':
            base = t.find('type').text  # VkFlags / VkFlags64
            c3, size, _ = self.scalar(base)
            self.aliases[name] = f'alias {{}} = {c3};'
            return name, size, size
        if cat == 'basetype':
            base = t.find('type')
            if base is None: raise RuntimeError(f'opaque basetype {name}')
            c3, size, _ = self.scalar(base.text)
            self.aliases[name] = f'alias {{}} = {c3};'
            return name, size, size
        if cat == 'handle':
            dispatchable = t.find('type').text == 'VK_DEFINE_HANDLE'
            self.aliases[name] = 'typedef {} = void*;' if dispatchable else 'typedef {} = ulong;'
            return name, 8, 8
        if cat == 'funcpointer': return 'void*', PTR, PTR
        raise RuntimeError(f'unsupported type category {cat} for {name}')

    def decl(self, el, where):
        """(c3 type, name, size, align, c_array_len) for a <member>/<param>."""
        tname = el.find('type').text
        name = el.find('name').text
        stars = (el.find('type').tail or '').count('*')
        tail = el.find('name').tail or ''
        if ':' in tail: raise RuntimeError(f'{where}.{name}: bitfields not supported')
        count = None
        if tail.startswith('['):
            enum = el.find('enum')
            if enum is not None:
                count = int(self.reg.constants[enum.text], 0)
                self.consts[enum.text] = count
            else:
                dims = [int(d) for d in re.findall(r'\[(\d+)\]', tail)]
                if len(dims) != 1: raise RuntimeError(f'{where}.{name}: array form not supported: {tail!r}')
                count = dims[0]
        if stars:
            c3 = self.scalar(tname)[0] if tname != 'void' else 'void'
            if c3 == 'void*' and tname != 'void': c3 = 'void'  # funcpointer pointee -> treat as opaque
            ty, size, align = c3 + '*' * stars, PTR, PTR
        else:
            ty, size, align = self.scalar(tname)
        if count: ty, size = f'{ty}[{count}]', size * count
        return ty, name, size, align, count

    def layout(self, name):
        t = self.reg.types[name]
        if not hasattr(self, '_layouts'): self._layouts = {}
        if name in self._layouts: return self._layouts[name]
        members, offset, align = [], 0, 1
        for m in t.findall('member'):
            if not for_vulkan(m): continue
            ty, mname, size, malign, _ = self.decl(m, name)
            offset = (offset + malign - 1) // malign * malign
            members.append((ty, mname, offset, m.get('values')))
            offset += size; align = max(align, malign)
        total = (offset + align - 1) // align * align
        self._layouts[name] = (members, total, align)
        return self._layouts[name]


def generate():
    raw = REGISTRY.read_bytes()
    digest = hashlib.sha256(raw).hexdigest()
    if digest != REGISTRY_SHA256: raise RuntimeError(f'vk.xml identity changed: sha256 {digest}')
    reg = Registry(ET.fromstring(raw))
    gen = Gen(reg)
    fns = []
    for cname in COMMANDS:
        kind, c = reg.commands.get(cname, (None, None))
        if kind != 'cmd': raise RuntimeError(f'command not found (or alias): {cname}')
        ret = gen.scalar(c.find('proto/type').text)[0]
        params = [gen.decl(p, cname) for p in c.findall('param') if for_vulkan(p)]
        args = ', '.join(f'{ty} {pname}' for ty, pname, *_ in params)
        fns.append(f'extern fn {ret} {cname}({args}) @cname("{cname}");')
    for s in STRUCTS:
        if s not in reg.types or reg.types[s].get('category') != 'struct': raise RuntimeError(f'struct not found: {s}')
        gen.scalar(s)
    stypes = {}
    for s in gen.structs:
        for _, _, _, values in gen.layout(s)[0]:
            if values: stypes[values] = reg.resolve(values)
    enums = {}
    for e in ENUMS + sorted(stypes):
        v = reg.resolve(e)
        if v is None: raise RuntimeError(f'enum constant not found: {e}')
        enums[e] = v
    c3 = ['// GENERATED by tools/bindings/vulkan.py from pinned Vulkan SDK ' + SDK_VERSION + ' vk.xml; do not edit.',
          '// Khronos registry: Apache-2.0 OR MIT.',
          'module rhift_probe::vulkan;', '']
    cc = ['/* GENERATED by tools/bindings/vulkan.py; do not edit. Compiled by cl against the SDK vulkan.h:',
          '   every generated struct layout and enum value must match the C declarations. */',
          '#include <stddef.h>', '#include <stdio.h>', '#include <vulkan/vulkan.h>', '']
    for name in sorted(gen.aliases): c3.append(gen.aliases[name].format(name))
    c3.append('')
    for name, value in sorted(gen.consts.items()): c3.append(f'const usz {name} = {value};')
    for name, value in enums.items():
        c3.append(f'const int {name} = {value};')
        cc.append(f'_Static_assert({name} == {value}, "{name}");')
    c3.append(''); cc.append('')
    for s in gen.structs:
        members, total, _ = gen.layout(s)
        c3.append(f'struct {s}')
        c3.append('{')
        c3 += [f'    {ty} {m};' for ty, m, _, _ in members]
        c3.append('}')
        c3.append(f'$assert {s}::size == {total};')
        cc.append(f'_Static_assert(sizeof({s}) == {total}, "{s} size");')
        for _, m, off, _ in members:
            c3.append(f'$assert $reflect({s}.{m}).offset == {off};')
            cc.append(f'_Static_assert(offsetof({s}, {m}) == {off}, "{s}.{m}");')
        c3.append('')
    c3 += fns
    cc += ['', 'int main(void)', '{',
           f'    puts("vulkan_check: {len(gen.structs)} structs, {len(enums)} enums match vulkan.h");',
           '    return 0;', '}']
    return {OUT_C3: '\n'.join(c3) + '\n', OUT_C: '\n'.join(cc) + '\n'}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true', help='fail if committed output differs')
    args = parser.parse_args()
    for path, content in generate().items():
        if args.check:
            if not path.exists() or path.read_bytes() != content.encode('utf-8'):
                raise SystemExit(f'generated file differs: {path.relative_to(ROOT)} (run tools/bindings/vulkan.py)')
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding='utf-8', newline='\n')
    print('vulkan bindings verified' if args.check else 'vulkan bindings generated')


if __name__ == '__main__':
    main()

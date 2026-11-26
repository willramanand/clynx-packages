"""Generate the renderer's transitive C3 ABI from pinned headers using Clang AST.

No package dependencies. Requires VS LLVM on Windows for regeneration only.
Fails on changed header identities or unsupported type/initializer syntax.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
HEADERS = ROOT / '.local/wgpu/include/webgpu'
HASHES = {
    'webgpu.h': '2516cf5a7bec4385bf76ecc550d45015c1e3df77962211f3cef3f57507b2f2c8',
    'wgpu.h': '873faa1c1b63d48e4d866000fc51a163e85d0f7c6c01425c687d3f12d073ff74',
}
FUNCTIONS = '''
wgpuCreateInstance wgpuInstanceCreateSurface wgpuInstanceRequestAdapter
wgpuInstanceProcessEvents wgpuInstanceRelease
wgpuAdapterRequestDevice wgpuAdapterRelease wgpuDeviceGetQueue
wgpuAdapterGetInfo wgpuAdapterInfoFreeMembers wgpuAdapterHasFeature
wgpuDeviceCreateShaderModule wgpuDeviceCreateRenderPipeline wgpuDeviceCreateBuffer
wgpuDeviceCreateCommandEncoder wgpuDevicePoll wgpuDeviceRelease
wgpuQueueWriteBuffer wgpuQueueSubmit wgpuQueueRelease
wgpuSurfaceGetCapabilities wgpuSurfaceCapabilitiesFreeMembers wgpuSurfaceConfigure
wgpuSurfaceUnconfigure wgpuSurfaceGetCurrentTexture wgpuSurfacePresent wgpuSurfaceRelease
wgpuShaderModuleRelease wgpuRenderPipelineRelease wgpuBufferRelease
wgpuBufferMapAsync wgpuBufferGetConstMappedRange wgpuBufferUnmap
wgpuTextureCreateView wgpuTextureRelease wgpuTextureViewRelease
wgpuCommandEncoderBeginRenderPass wgpuCommandEncoderFinish wgpuCommandEncoderRelease
wgpuCommandEncoderCopyTextureToBuffer
wgpuRenderPassEncoderSetPipeline wgpuRenderPassEncoderSetVertexBuffer
wgpuRenderPassEncoderDraw wgpuRenderPassEncoderEnd wgpuRenderPassEncoderRelease
wgpuCommandBufferRelease wgpuDeviceDestroy
wgpuDeviceCreateTexture wgpuQueueWriteTexture
wgpuDeviceCreateBindGroupLayout wgpuDeviceCreatePipelineLayout wgpuDeviceCreateBindGroup
wgpuRenderPassEncoderSetBindGroup wgpuBindGroupRelease wgpuBindGroupLayoutRelease wgpuPipelineLayoutRelease
wgpuDevicePushErrorScope wgpuDevicePopErrorScope
wgpuDeviceGetLimits
'''.split()
INITIALIZERS = '''
WGPU_REQUEST_ADAPTER_OPTIONS_INIT WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT
WGPU_DEVICE_DESCRIPTOR_INIT WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT
WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT WGPU_SURFACE_DESCRIPTOR_INIT
WGPU_SURFACE_CAPABILITIES_INIT WGPU_SURFACE_CONFIGURATION_INIT
WGPU_SHADER_SOURCE_WGSL_INIT WGPU_SHADER_MODULE_DESCRIPTOR_INIT
WGPU_VERTEX_ATTRIBUTE_INIT WGPU_VERTEX_BUFFER_LAYOUT_INIT WGPU_BLEND_STATE_INIT
WGPU_COLOR_TARGET_STATE_INIT WGPU_FRAGMENT_STATE_INIT WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT
WGPU_BUFFER_DESCRIPTOR_INIT WGPU_SURFACE_TEXTURE_INIT WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT
WGPU_RENDER_PASS_DESCRIPTOR_INIT WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT
WGPU_TEXTURE_DESCRIPTOR_INIT WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT
WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT WGPU_BIND_GROUP_ENTRY_INIT WGPU_BIND_GROUP_DESCRIPTOR_INIT
WGPU_TEXEL_COPY_TEXTURE_INFO_INIT WGPU_TEXEL_COPY_BUFFER_LAYOUT_INIT
WGPU_TEXEL_COPY_BUFFER_INFO_INIT WGPU_BUFFER_MAP_CALLBACK_INFO_INIT
WGPU_ADAPTER_INFO_INIT WGPU_POP_ERROR_SCOPE_CALLBACK_INFO_INIT
WGPU_LIMITS_INIT WGPU_NATIVE_LIMITS_INIT
'''.split()
PRIMITIVES = {
    'void': 'void', 'char': 'char', 'int': 'int', 'unsigned int': 'uint',
    'uint8_t': 'char', 'uint16_t': 'ushort', 'uint32_t': 'uint', 'uint64_t': 'ulong',
    'size_t': 'usz', 'float': 'float', 'double': 'double', 'int32_t': 'int',
}
RESERVED = {'module', 'fn', 'macro', 'alias', 'typedef', 'enum', 'struct', 'union', 'var', 'const', 'nextcase'}


def validate_selection(functions, capabilities):
    unsupported = set(functions) & set(capabilities['unimplemented'])
    if unsupported:
        raise RuntimeError('Unimplemented backend exports selected: ' + ', '.join(sorted(unsupported)))


def snake(name):
    name = name.removeprefix('WGPU')
    return re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', re.sub(r'([A-Z]+)([A-Z][a-z])', r'\1_\2', name)).lower()


def ident(name):
    return name + '_' if name in RESERVED else name


def function_return_type(signature):
    # Clang spells pointer returns `void *(args)`, without a space before `(`.
    return signature.split('(', 1)[0].strip()


def split_top(text, delimiter=','):
    result, start, depth = [], 0, 0
    i = 0
    while i < len(text):
        c = text[i]
        if c in '({[': depth += 1
        if c in ')}]': depth -= 1
        if depth == 0 and text.startswith(delimiter, i):
            result.append(text[start:i].strip())
            i += len(delimiter)
            start = i
            continue
        i += 1
    if text[start:].strip(): result.append(text[start:].strip())
    return result


def compiler_ast():
    clangs = sorted(Path('C:/Program Files/Microsoft Visual Studio').glob('*/Community/VC/Tools/Llvm/x64/bin/clang.exe'))
    if not clangs: raise RuntimeError('VS LLVM clang.exe is required to regenerate bindings')
    msvc = sorted(Path('C:/Program Files/Microsoft Visual Studio').glob('*/Community/VC/Tools/MSVC/*/include'))[-1]
    sdk = Path('C:/Program Files (x86)/Windows Kits/10/Include')
    sdk = sorted(p for p in sdk.iterdir() if p.is_dir())[-1]
    command = [str(clangs[-1]), '-x', 'c', '-std=c11', '--target=x86_64-pc-windows-msvc', '-Xclang', '-ast-dump=json', '-fsyntax-only']
    for directory in [msvc, sdk/'ucrt', sdk/'shared', sdk/'um']:
        command += ['-isystem', str(directory)]
    command.append(str(HEADERS/'wgpu.h'))
    output = subprocess.run(command, capture_output=True, text=True, check=True)
    return json.loads(output.stdout)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true', help='compare generated files without writing')
    args = parser.parse_args()
    capabilities = json.loads((ROOT/'tools/bindings/wgpu-capabilities.json').read_text())
    validate_selection(FUNCTIONS, capabilities)
    for name, digest in HASHES.items():
        if hashlib.sha256((HEADERS/name).read_bytes()).hexdigest() != digest:
            raise RuntimeError(f'Pinned header changed: {name}')
    ast = compiler_ast()
    records, enums, aliases, functions, constants = {}, {}, {}, {}, {}
    for node in ast['inner']:
        name = node.get('name', '')
        if name.startswith('WGPU'):
            kind = node['kind']
            if kind == 'RecordDecl' and node.get('completeDefinition'):
                records[name] = [(f['name'], f['type']['qualType']) for f in node['inner'] if f['kind'] == 'FieldDecl']
            elif kind == 'EnumDecl':
                values = []
                for item in node.get('inner', []):
                    if item['kind'] != 'EnumConstantDecl': continue
                    def value(n):
                        if 'value' in n: return n['value']
                        for child in n.get('inner', []):
                            found = value(child)
                            if found is not None: return found
                    values.append((item['name'], int(value(item))))
                enums[name] = values
            elif kind == 'TypedefDecl': aliases[name] = node['type']['qualType']
            elif kind == 'VarDecl':
                literals = []
                def collect(n):
                    if n['kind'] == 'IntegerLiteral': literals.append(int(n['value']))
                    for child in n.get('inner', []): collect(child)
                collect(node)
                if len(literals) == 1: constants[name] = (node['type'].get('desugaredQualType', node['type']['qualType']), literals[0])
        elif name in FUNCTIONS and node['kind'] == 'FunctionDecl': functions[name] = node
    missing = set(FUNCTIONS) - functions.keys()
    if missing: raise RuntimeError(f'Missing functions: {missing}')

    text = '\n'.join((HEADERS/name).read_text() for name in HASHES)
    logical_lines = text.replace('\\\n', ' ')
    macros = dict(re.findall(r'^#define (WGPU_\w+_INIT) (.*)$', logical_lines, re.M))
    init_nodes = {}
    selected = set()
    def select_type(ctype):
        for name in re.findall(r'\bWGPU\w+\b', ctype):
            if name.endswith('Impl') or name in selected: continue
            selected.add(name)
            if name in records:
                for _, typ in records[name]: select_type(typ)
            elif name in enums: pass
            elif name in aliases: select_type(aliases[name])
            else: raise RuntimeError(f'Unknown type: {name}')

    def ctype(typ):
        typ = re.sub(r'\b(const|struct|enum|volatile)\b', '', typ)
        typ = ' '.join(typ.split())
        if match := re.fullmatch(r'(.+?)\s*\[(\d+)\]', typ):
            return ctype(match[1]) + '[' + match[2] + ']'
        pointers = typ.count('*')
        base = typ.replace('*', '').strip()
        if base not in PRIMITIVES and base not in selected: raise RuntimeError(f'Unsupported type: {typ}')
        return PRIMITIVES.get(base, base) + '*' * pointers

    def parse_init(expression):
        match = re.fullmatch(r'_wgpu_MAKE_INIT_STRUCT\((\w+),\s*\{(.*)\}\)', expression.strip())
        if not match: raise RuntimeError(f'Unsupported struct initializer: {expression}')
        typ, fields = match.groups()
        result = []
        for field in split_top(fields, '_wgpu_COMMA'):
            part = re.fullmatch(r'/\*\.(\w+)=\*/(.*)', field.strip())
            if not part: raise RuntimeError(f'Unsupported initializer field: {field}')
            result.append(part.groups())
        return typ, result

    def select_init(name):
        if name in init_nodes: return
        if name not in macros: raise RuntimeError(f'Missing initializer {name}')
        init_nodes[name] = parse_init(macros[name])
        select_type(init_nodes[name][0])
        for nested in re.findall(r'\bWGPU_\w+_INIT\b', macros[name]): select_init(nested)

    for name in INITIALIZERS: select_init(name)
    for node in functions.values():
        select_type(node['type']['qualType'])
    # Include native occlusion status for recoverable surface acquisition.
    select_type('WGPUNativeSurfaceGetCurrentTextureStatus')
    # Native sType tags for chained native structs (WGPUNativeLimits).
    select_type('WGPUNativeSType')

    def callback(typ):
        match = re.fullmatch(r'(.*?)\s*\(\*\)\((.*)\)', typ)
        if not match: raise RuntimeError(f'Unsupported callback: {typ}')
        params = [] if match[2] == 'void' else [ctype(p) for p in split_top(match[2])]
        return 'fn ' + ctype(match[1]) + '(' + ', '.join(params) + ')'

    def init_expr(expression, expected=None):
        expression = expression.strip()
        if expression == '_wgpu_STRUCT_ZERO_INIT':
            if expected not in records: raise RuntimeError(f'Zero initializer requires a known record: {expected}')
            return '(' + expected + '){}'
        if expression.startswith('_wgpu_MAKE_INIT_STRUCT'):
            typ, fields = parse_init(expression)
            return '(' + typ + '){ ' + ', '.join('.' + ident(n) + ' = ' + init_expr(v, dict(records[typ])[n]) for n, v in fields) + ' }'
        if expression in init_nodes: return 'init_' + snake(init_nodes[expression][0]) + '()'
        if expression == 'NULL':
            return '(' + expected + ')null' if expected and re.fullmatch(r'struct WGPU\w+Impl \*', aliases.get(expected, '')) else 'null'
        if match := re.fullmatch(r'_wgpu_ENUM_ZERO_INIT\((\w+)\)', expression): return '(' + match[1] + ')0'
        if match := re.fullmatch(r'\((WGPU\w+)\)(WGPU\w+)', expression):
            if match[1] not in selected: raise RuntimeError(f'Unknown cast type: {expression}')
            return '(' + match[1] + ')' + init_expr(match[2])
        if expression.startswith('WGPU'):
            if expression in {'WGPU_STRLEN'}: return 'usz::max'
            if expression == 'WGPU_LIMIT_U32_UNDEFINED': return 'uint::max'
            if expression == 'WGPU_LIMIT_U64_UNDEFINED': return 'ulong::max'
            if expression in {'WGPU_DEPTH_SLICE_UNDEFINED', 'WGPU_MIP_LEVEL_COUNT_UNDEFINED', 'WGPU_ARRAY_LAYER_COUNT_UNDEFINED', 'WGPU_COPY_STRIDE_UNDEFINED'}: return 'uint::max'
            if expression == 'WGPU_WHOLE_SIZE': return 'ulong::max'
            if expression == 'WGPU_TRUE': return '1'
            if expression == 'WGPU_FALSE': return '0'
            if any(expression == n for values in enums.values() for n, _ in values) or expression in constants:
                return snake(expression).upper()
            raise RuntimeError(f'Unknown constant: {expression}')
        if re.fullmatch(r'0x[0-9a-fA-F]+[uUlL]*', expression): return re.sub(r'[uUlL]+$', '', expression)
        if re.fullmatch(r'[0-9]+(?:\.[0-9]*)?[fFuUlL]*', expression):
            result = re.sub(r'[uUlL]+$', '', expression)
            return result + '0' if result.endswith('.') else result
        raise RuntimeError(f'Unsupported initializer expression: {expression}')

    lines = ['// GENERATED by tools/bindings/wgpu.py; do not edit.',
             '// Declarations derived from WebGPU-Native headers, Copyright 2019-2023',
             '// WebGPU-Native developers; SPDX-License-Identifier: BSD-3-Clause.',
             '// Native extensions: gfx-rs/wgpu-native (MIT OR Apache-2.0).',
             '// Header SHA256: ' + json.dumps(HASHES, sort_keys=True),
             '// Windows x64 ABI. Constness and C ownership annotations are not encoded.',
             'module wgpu::raw @private;', '']
    for name in sorted(selected):
        if name in records:
            lines += ['struct ' + name, '{']
            lines += ['    ' + ctype(typ) + ' ' + ident(field) + ';' for field, typ in records[name]]
            lines += ['}', '']
        elif name in enums:
            lines += ['typedef ' + name + ' = uint;']
            lines += [f'const {name} {snake(n).upper()} = ({name}){v};' for n, v in enums[name]]
            lines.append('')
        else:
            typ = aliases[name]
            if re.fullmatch(r'struct WGPU\w+Impl \*', typ):
                lines.append('typedef ' + name + ' = void*;')
            elif '(*' in typ:
                lines.append('alias ' + name + ' = ' + callback(typ) + ';')
            else: lines.append('alias ' + name + ' = ' + ctype(typ) + ';')
    for name, (typ, val) in sorted(constants.items()):
        # Flag constants reference the typedef name on the VarDecl type.
        original = next(n for n in ast['inner'] if n.get('kind') == 'VarDecl' and n.get('name') == name)
        rawtype = original['type']['qualType'].removeprefix('const ')
        if rawtype in selected:
            lines.append(f'const {rawtype} {snake(name).upper()} = ({rawtype}){val};')
    lines.append('')
    for name, (typ, fields) in sorted(init_nodes.items()):
        lines.append('fn ' + typ + ' init_' + snake(typ) + '() => { ' + ', '.join('.' + ident(n) + ' = ' + init_expr(v, dict(records[typ])[n]) for n, v in fields) + ' };')
    for name in FUNCTIONS:
        node = functions[name]
        ret = ctype(function_return_type(node['type']['qualType']))
        params = [ctype(p['type']['qualType']) + ' ' + ident(p.get('name', 'arg' + str(i))) for i, p in enumerate(n for n in node.get('inner', []) if n['kind'] == 'ParmVarDecl')]
        lines.append(f'extern fn {ret} {name}(' + ', '.join(params) + f') @cname("{name}");')

    # Generate independent C facts and C3 calculations for every selected layout.
    c_facts, c3_facts, labels = [], [], []
    def fact(label, c, c3):
        labels.append(label); c_facts.append(c); c3_facts.append(c3)
    for name in sorted(selected):
        if name.endswith('Callback'): continue
        fact(name + '.size', f'sizeof({name})', f'{name}::size')
        fact(name + '.alignment', f'_Alignof({name})', f'{name}::alignment')
        for field, _ in records.get(name, []):
            fact(name + '.' + field, f'offsetof({name}, {field})', f'$reflect({name}.{ident(field)}).offset')
    for name in sorted(selected & enums.keys()):
        for item, _ in enums[name]: fact(item, item, '(ulong)raw::' + snake(item).upper())
    c = ['// GENERATED: independent C ABI facts, verification only.', '#include <stdint.h>', '#include <stddef.h>', '#include <webgpu/wgpu.h>',
         'static const uint64_t facts[] = {'] + ['    (uint64_t)(' + x + '),' for x in c_facts] + ['};',
         'uint64_t wgpu_c_abi(uint32_t index) { return index < sizeof(facts)/sizeof(facts[0]) ? facts[index] : UINT64_MAX; }']
    abi = ['// GENERATED: C3 computations compared against independent C facts.', 'module wgpu::abi;', 'import wgpu::raw @public, std::io;',
           'extern fn ulong wgpu_c_abi(uint index);', 'extern fn ulong wgpu_c_default(uint index);', 'const ulong[] FACTS = {'] + ['    (ulong)(' + x + '),' for x in c3_facts] + ['};',
           'const String[] LABELS = {'] + [json.dumps(x) + ',' for x in labels] + ['};',
           'fn bool verify()', '{', '    foreach (i, expected : FACTS)', '    {', '        if (wgpu_c_abi((uint)i) != expected)', '        {',
           '            io::eprintfn("ABI mismatch: %s", LABELS[i]);', '            return false;', '        }', '    }',
           '    io::printfn("wgpu C/C3 ABI verified: %d layout and enum facts", FACTS.len);', '    return verify_defaults();', '}']

    default_facts = []
    def leaves(typ, path=''):
        for field, field_type in records[typ]:
            name = path + '.' + field
            if field_type in records: yield from leaves(field_type, name)
            else: yield name, field_type
    c += ['uint64_t wgpu_c_default(uint32_t index) {', '    switch (index) {']
    default_declarations = []
    for i, (macro, (typ, _)) in enumerate(sorted(init_nodes.items())):
        default_declarations.append(f'    {typ} value{i} = raw::init_{snake(typ)}();')
        for path, field_type in leaves(typ):
            is_pointer = '*' in field_type or field_type.endswith('Callback') or re.fullmatch(r'struct WGPU\w+Impl \*', aliases.get(field_type, ''))
            c_value = 'value' + path
            c3_value = 'value' + str(i) + '.'.join(ident(x) for x in path.split('.'))
            if is_pointer:
                c_value = '(' + c_value + ' != NULL)'
                c3_value = '(bool)' + c3_value
            index = len(default_facts)
            c.append(f'    case {index}: {{ {typ} value = {macro}; return (uint64_t)({c_value}); }}')
            default_facts.append((macro + path, c3_value))
    c += ['    default: return UINT64_MAX;', '    }', '}']
    abi += ['fn bool verify_defaults()', '{'] + default_declarations
    for i, (label, expression) in enumerate(default_facts):
        abi += [f'    if (wgpu_c_default({i}) != (ulong)({expression}))', '    {',
                '        io::eprintfn("wgpu default mismatch: %s", ' + json.dumps(label) + ');', '        return false;', '    }']
    abi += [f'    io::printn("wgpu C/C3 descriptor defaults verified: {len(default_facts)} fields");', '    return true;', '}']

    metadata = {'generator': 'Clang AST + strict header INIT translation', 'target': 'x86_64-pc-windows-msvc',
                'headers': HASHES, 'backend_capabilities': capabilities, 'functions': FUNCTIONS, 'types': sorted(selected), 'initializers': sorted(init_nodes), 'abi_facts': len(labels), 'default_fields': len(default_facts)}
    outputs = {
        ROOT/'src/render/wgpu/generated/raw.c3': '\n'.join(lines) + '\n',
        ROOT/'tests/abi/wgpu.c3': '\n'.join(abi) + '\n',
        ROOT/'tests/abi/generated_wgpu.c': '\n'.join(c) + '\n',
        ROOT/'docs/wgpu-bindings.json': json.dumps(metadata, indent=2) + '\n',
    }
    for path, content in outputs.items():
        if args.check:
            if not path.exists() or path.read_text(encoding='utf-8') != content:
                raise RuntimeError(f'Generated file differs: {path.relative_to(ROOT)}')
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding='utf-8', newline='\n')
    print(f'wgpu bindings: {len(FUNCTIONS)} functions, {len(selected)} types, {len(init_nodes)} initializers, {len(labels)} ABI facts')


if __name__ == '__main__':
    try: main()
    except (RuntimeError, subprocess.CalledProcessError) as error:
        print(error, file=sys.stderr)
        sys.exit(1)

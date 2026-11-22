"""Host-code model (RQ-13 S4): reflected struct layouts per target -> one checked host layout + emit inputs.

Sources (all already through the S3 fit, so the parameter list is well formed):
- structs: every constant-buffer / push-constant element struct and every structured-buffer element struct in each
  entry x target reflection, nested structs included. Slang lists all module globals for every entry, so the same
  struct is seen many times; one name = one layout or red.
- vertex inputs: the S3 model `inputs` of vertex entries (located ones only; system values have no slot).
- binding slots: the declared layouts (manifest), never reflection.
- blob table: entry -> output file + sha256 + stage + entry name.

Cross-target rule: a struct's fields (name, type, offset, size) must agree on DXIL and SPIR-V, else a build error
naming struct + field (unless the manifest lists the struct in `host_target_specific`: then one host struct per
target, `<Name>Dxil` / `<Name>Spirv`). Size: a block struct (cbuffer / push element) may differ only in tail padding
(Slang: DXIL cbuffer 136 vs SPIR-V std140 144 for the same fields) -> host size = the larger. Nested structs, array
elements and storage-buffer elements need an exact size (a stride).

Host layout: fields in offset order, explicit `_pad<n>` byte arrays fill every gap and the tail; every host scalar is
4 bytes (float / int32 / uint32), so C / C++ / C3 natural layout equals the reflected offsets. Anything that cannot be
expressed exactly (overlap, array stride != element size, padded matrix rows, half / bool / double) -> red here; the
generated `sizeof` / `offsetof` asserts are the compile-time backstop.
"""
from __future__ import annotations

import re

from . import ShaderError
from . import manifest as mf

MAX_DEPTH = 8
HOST_SCALARS = {'float32': 'float', 'int32': 'int', 'uint32': 'uint'}
MODEL_SCALARS = {'float': 'float', 'int': 'int', 'uint': 'uint'}  # S3 model varying types (half -> red)
TARGET_SUFFIX = {'dxil': 'Dxil', 'spirv': 'Spirv'}
PAD = re.compile(r'_pad[0-9]+')
C_IDENT = re.compile(r'[A-Za-z_][A-Za-z0-9_]{0,63}')
C3_TYPE = re.compile(r'[A-Z][A-Za-z0-9_]{0,63}')
C3_MEMBER = re.compile(r'_*[a-z][A-Za-z0-9_]{0,63}')
# C11 + C++20 keywords and the few macros the header itself relies on; a field named like one would not compile.
RESERVED = frozenset('''alignas alignof and and_eq asm auto bitand bitor bool break case catch char char8_t char16_t
char32_t class co_await co_return co_yield compl concept const const_cast consteval constexpr constinit continue
decltype default delete do double dynamic_cast else enum explicit export extern false float for friend goto if inline
int long mutable namespace new noexcept not not_eq nullptr operator or or_eq private protected public register
reinterpret_cast requires restrict return short signed sizeof static static_assert static_cast struct switch template
this thread_local throw true try typedef typeid typename union unsigned using virtual void volatile wchar_t while xor
xor_eq offsetof NULL assert fn macro module import def distinct fault faultdef alias attrdef bitstruct interface
lengthof nextcase tlocal var any typeid'''.split())


def _fail(message: str):
    raise ShaderError(f'host code: {message}')


def _uniform(sizes, what: str) -> int:
    for item in sizes if isinstance(sizes, list) else []:
        if isinstance(item, dict) and item.get('kind') == 'uniform' and type(item.get('value')) is int:
            return item['value']
    _fail(f'{what}: reflection has no uniform size')


def _scalar(name, what: str) -> str:
    if name not in HOST_SCALARS:
        _fail(f'{what}: scalar {name!r} not supported in host structs yet (float / int / uint only)')
    return HOST_SCALARS[name]


def host_size(ftype: dict, structs: dict) -> int:
    """Bytes the host type occupies (C natural layout, 4-byte scalars)."""
    kind = ftype['kind']
    if kind == 'scalar':
        return 4
    if kind == 'vector':
        return 4 * ftype['count']
    if kind == 'matrix':
        return 4 * ftype['rows'] * ftype['cols']
    if kind == 'array':
        return ftype['count'] * host_size(ftype['element'], structs)
    return structs[ftype['name']]


class _Collector:
    """Struct layouts seen on one target: name -> [(layout, exact_size, where)]."""

    def __init__(self, target: str):
        self.target = target
        self.uses: dict[str, list] = {}

    def struct(self, node, exact: bool, where: str, depth: int = 0) -> str:
        if depth > MAX_DEPTH:
            _fail(f'{where}: struct nesting deeper than {MAX_DEPTH}')
        if not isinstance(node, dict) or node.get('kind') != 'struct':
            _fail(f'{where}: not a struct')
        name = node.get('name')
        if not isinstance(name, str) or not C_IDENT.fullmatch(name):
            _fail(f'{where}: struct name {name!r} is not a plain identifier')
        fields = []
        for field in node.get('fields', []) if isinstance(node.get('fields'), list) else []:
            if not isinstance(field, dict) or not isinstance(field.get('name'), str):
                _fail(f'struct {name}: malformed field')
            fname = field['name']
            fwhere = f'struct {name} field {fname}'
            binding = field.get('binding')
            if not isinstance(binding, dict) or binding.get('kind') != 'uniform' or \
                    type(binding.get('offset')) is not int or type(binding.get('size')) is not int:
                _fail(f'{fwhere} [{self.target}]: no uniform offset / size (resources inside structs not supported)')
            fields.append({'name': fname, 'offset': binding['offset'], 'size': binding['size'],
                           'type': self.field_type(field.get('type'), fwhere, depth)})
        if not fields:
            _fail(f'struct {name}: no fields (an empty struct has no C layout)')
        layout = {'name': name, 'size': _uniform(node.get('sizes'), f'struct {name}'), 'fields': fields}
        self.uses.setdefault(name, []).append((layout, exact, where))
        return name

    def field_type(self, ftype, where: str, depth: int) -> dict:
        if not isinstance(ftype, dict):
            _fail(f'{where}: malformed type')
        kind = ftype.get('kind')
        if kind == 'scalar':
            return {'kind': 'scalar', 'scalar': _scalar(ftype.get('scalarType'), where)}
        element = ftype.get('elementType') if isinstance(ftype.get('elementType'), dict) else {}
        if kind == 'vector':
            count = ftype.get('elementCount')
            if type(count) is not int or not 1 <= count <= 4:
                _fail(f'{where}: vector size {count!r}')
            return {'kind': 'vector', 'scalar': _scalar(element.get('scalarType'), where), 'count': count}
        if kind == 'matrix':
            rows, cols = ftype.get('rowCount'), ftype.get('columnCount')
            if type(rows) is not int or type(cols) is not int or not (1 <= rows <= 4 and 1 <= cols <= 4):
                _fail(f'{where}: matrix {rows!r}x{cols!r}')
            out = {'kind': 'matrix', 'scalar': _scalar(element.get('scalarType'), where), 'rows': rows, 'cols': cols}
            if _uniform(ftype.get('sizes'), where) != 4 * rows * cols:
                _fail(f'{where} [{self.target}]: matrix {rows}x{cols} has padded rows / columns in this packing; '
                      'no exact host type yet (use float4x4 / float4 rows)')
            return out
        if kind == 'array':
            count, stride = ftype.get('elementCount'), ftype.get('uniformStride')
            if type(count) is not int or count < 1 or type(stride) is not int:
                _fail(f'{where}: array count {count!r} / stride {stride!r} (unsized arrays not supported)')
            if element.get('kind') == 'array':
                _fail(f'{where}: nested arrays not supported yet')
            inner = self.field_type(element, where, depth) if element.get('kind') != 'struct' else \
                {'kind': 'struct', 'name': self.struct(element, True, where, depth + 1)}
            return {'kind': 'array', 'count': count, 'stride': stride, 'element': inner}
        if kind == 'struct':
            return {'kind': 'struct', 'name': self.struct(ftype, True, where, depth + 1)}
        _fail(f'{where}: type kind {kind!r} not supported in host structs')


def _collect(target: str, reflection: dict, where: str) -> _Collector:
    collector = _Collector(target)
    for param in reflection.get('parameters', []):
        ptype = param.get('type', {}) if isinstance(param, dict) else {}
        name = param.get('name') if isinstance(param, dict) else None
        here = f'{where}: binding {name}'
        if ptype.get('kind') == 'constantBuffer':
            element = ptype.get('elementType')
            if isinstance(element, dict) and element.get('kind') == 'struct':
                collector.struct(element, False, here)
        elif ptype.get('kind') == 'resource' and ptype.get('baseShape') == 'structuredBuffer':
            element = ptype.get('resultType')
            if isinstance(element, dict) and element.get('kind') == 'struct':
                collector.struct(element, True, here)
    return collector


def _diff_fields(name: str, a: tuple, b: tuple) -> None:
    """a / b = (layout, label). Red naming the first differing field."""
    (la, xa), (lb, xb) = a, b
    for index in range(max(len(la['fields']), len(lb['fields']))):
        if index >= len(la['fields']) or index >= len(lb['fields']):
            extra = (la['fields'] + lb['fields'])[index]['name'] if index >= len(la['fields']) else \
                la['fields'][index]['name']
            _fail(f'struct {name} field {extra}: present on {xb if index >= len(la["fields"]) else xa} only')
        fa, fb = la['fields'][index], lb['fields'][index]
        if fa['name'] != fb['name']:
            _fail(f'struct {name} field {fa["name"]}: named {fb["name"]!r} on {xb} ({xa}: {fa["name"]!r})')
        for key in ('offset', 'size', 'type'):
            if fa[key] != fb[key]:
                _fail(f'struct {name} field {fa["name"]}: {key} {fa[key]!r} [{xa}] != {fb[key]!r} [{xb}]; '
                      f'packing differs between targets (fix the struct or list {name} in host_target_specific)')


def _merge(name: str, uses: list) -> dict:
    """uses = [(layout, exact, label)] -> one layout; host size = max of block tails, exact uses must agree."""
    first = (uses[0][0], uses[0][2])
    for layout, _, label in uses[1:]:
        _diff_fields(name, first, (layout, label))
    exact = {(layout['size'], label) for layout, is_exact, label in uses if is_exact}
    sizes = {layout['size'] for layout, _, _ in uses}
    if exact and len(sizes) > 1:
        labels = ', '.join(f'{size} [{label}]' for size, label in sorted(
            {(layout['size'], label) for layout, _, label in uses}))
        _fail(f'struct {name}: size differs ({labels}) but is used as a stride (nested / array / storage element); '
              f'fix the struct or list {name} in host_target_specific')
    return {**uses[0][0], 'size': max(sizes)}


def _host_fields(layout: dict, sizes: dict) -> list:
    """Reflected fields -> host fields with explicit pads; red when not expressible exactly."""
    out, cursor, pads = [], 0, 0
    name = layout['name']
    if layout['size'] % 4:
        _fail(f'struct {name}: size {layout["size"]} not a multiple of 4')
    for field in layout['fields']:
        where = f'struct {name} field {field["name"]}'
        if PAD.fullmatch(field['name']):
            _fail(f'{where}: name clashes with generated padding')
        ftype = field['type']
        if ftype['kind'] == 'array':
            element = host_size(ftype['element'], sizes)
            if ftype['stride'] != element:
                _fail(f'{where}: array stride {ftype["stride"]} != host element size {element} (per-element '
                      'padding; use float4 / 16-byte elements)')
        size = host_size(ftype, sizes)
        if size != field['size']:
            _fail(f'{where}: reflected size {field["size"]} != host size {size}')
        if field['offset'] < cursor:
            _fail(f'{where}: offset {field["offset"]} overlaps the previous field (ends at {cursor})')
        if field['offset'] % 4:
            _fail(f'{where}: offset {field["offset"]} not 4-byte aligned')
        if field['offset'] > cursor:
            out.append({'name': f'_pad{pads}', 'offset': cursor, 'size': field['offset'] - cursor, 'pad': True})
            pads += 1
        out.append({'name': field['name'], 'offset': field['offset'], 'size': size, 'type': ftype})
        cursor = field['offset'] + size
    if layout['size'] < cursor:
        _fail(f'struct {name}: size {layout["size"]} < end of last field {cursor}')
    if layout['size'] > cursor:
        out.append({'name': f'_pad{pads}', 'offset': cursor, 'size': layout['size'] - cursor, 'pad': True})
    return out


def _deps(ftype: dict) -> list:
    if ftype['kind'] == 'struct':
        return [ftype['name']]
    if ftype['kind'] == 'array':
        return _deps(ftype['element'])
    return []


def _order(structs: dict) -> list:
    """Deterministic dependency order: nested structs before their users, else by name."""
    done, out = set(), []

    def visit(key):
        if key in done:
            return
        done.add(key)
        name, target = key
        for field in structs[key]['fields']:
            for dep in _deps(field['type']):
                visit((dep, target) if (dep, target) in structs else (dep, None))
        out.append(key)

    for key in sorted(structs, key=lambda k: (k[0], k[1] or '')):
        visit(key)
    return out


def structs(raw: dict, entries: list, target_specific: list) -> list:
    """raw = {entry: {target: reflection}} -> ordered host structs [{name, host, target, size, fields}]."""
    per_target: dict[str, dict] = {}
    for entry in entries:
        for target in entry['targets']:
            collector = _collect(target, raw[entry['name']][target], f'entry {entry["name"]} [{target}]')
            for name, uses in collector.uses.items():
                per_target.setdefault(name, {}).setdefault(target, []).extend(
                    (layout, exact, f'{target} {where}') for layout, exact, where in uses)
    unknown = sorted(set(target_specific) - set(per_target))
    if unknown:
        _fail(f'host_target_specific names {unknown}, not a reflected host struct')
    merged: dict[tuple, dict] = {}
    for name in sorted(per_target):
        if name in target_specific:
            for target, uses in sorted(per_target[name].items()):
                merged[(name, target)] = _merge(name, uses)
        else:
            merged[(name, None)] = _merge(name, [use for t in sorted(per_target[name])
                                                 for use in per_target[name][t]])
    for (name, target), layout in merged.items():
        for field in layout['fields']:
            for dep in _deps(field['type']):
                if target is None and dep in target_specific:
                    _fail(f'struct {name} field {field["name"]}: nests target-specific {dep}; list {name} in '
                          'host_target_specific too')
    out = []
    for key in _order(merged):
        name, target = key
        layout = merged[key]
        lookup = {dep: merged[(dep, target)]['size'] if (dep, target) in merged else merged[(dep, None)]['size']
                  for field in layout['fields'] for dep in _deps(field['type'])}
        host = name + (TARGET_SUFFIX[target] if target else '')
        out.append({'name': name, 'host': host, 'target': target, 'size': layout['size'],
                    'fields': _host_fields(layout, lookup)})
    hosts = {s['host'] for s in out}
    for s in out:  # resolve nested struct references to host names
        for field in s['fields']:
            if 'type' in field:
                field['type'] = _resolve(field['type'], s['target'], hosts)
    return out


def _resolve(ftype: dict, target, hosts: set) -> dict:
    if ftype['kind'] == 'struct':
        suffixed = ftype['name'] + (TARGET_SUFFIX[target] if target else '')
        return {'kind': 'struct', 'name': suffixed if suffixed in hosts else ftype['name']}
    if ftype['kind'] == 'array':
        return {**ftype, 'element': _resolve(ftype['element'], target, hosts)}
    return ftype


_VARYING = re.compile(r'(float|int|uint)([1-4]?)')


def vertex_inputs(models: dict, entries: list) -> list:
    """Vertex entries -> [{entry, stride, attributes: [{name, location, semantic, semantic_index, type, offset}]}].
    Layout is the host's choice (reflection has no vertex offsets): one interleaved stream, location order, packed."""
    out = []
    for entry in entries:
        if entry['stage'] != 'vertex':
            continue
        seen = None
        for target in entry['targets']:
            located = [{k: v for k, v in item.items()} for item in models[entry['name']][target]['inputs']
                       if item['location'] is not None]
            located.sort(key=lambda item: item['location'])
            if seen is None:
                seen = (target, located)
                continue
            for a, b in zip(seen[1], located):
                for key in ('name', 'location', 'type', 'semantic', 'semantic_index'):
                    if a[key] != b[key]:
                        _fail(f'entry {entry["name"]} vertex input {a["name"]}: {key} {a[key]!r} [{seen[0]}] != '
                              f'{b[key]!r} [{target}]')
            if len(seen[1]) != len(located):
                _fail(f'entry {entry["name"]}: vertex input count differs between targets')
        attributes, offset = [], 0
        for item in seen[1] if seen else []:
            match = _VARYING.fullmatch(item['type'])
            if not match:
                _fail(f'entry {entry["name"]} vertex input {item["name"]}: type {item["type"]} not supported in '
                      'host vertex structs yet')
            count = int(match.group(2) or 1)
            ftype = {'kind': 'scalar', 'scalar': match.group(1)} if count == 1 else \
                {'kind': 'vector', 'scalar': match.group(1), 'count': count}
            attributes.append({'name': item['name'], 'location': item['location'], 'semantic': item['semantic'],
                               'semantic_index': item['semantic_index'], 'type': ftype, 'offset': offset,
                               'size': 4 * count})
            offset += 4 * count
        if attributes:
            out.append({'entry': entry['name'], 'stride': offset, 'attributes': attributes})
    return out


def check_names(model: dict, languages: list) -> None:
    """Red when a generated identifier would not compile (or collide) in a requested language."""
    c3 = 'c3' in languages
    for s in model['structs']:
        if c3 and (not C3_TYPE.fullmatch(s['host']) or s['host'].upper() == s['host']):
            _fail(f'struct {s["name"]}: C3 type names need an upper-case first letter and a lower-case letter')
        for field in s['fields']:
            _check_member(f'struct {s["name"]} field {field["name"]}', field['name'], c3)
    for vertex in model['vertex']:
        for attribute in vertex['attributes']:
            _check_member(f'entry {vertex["entry"]} vertex input {attribute["name"]}', attribute['name'], c3)
            semantic = attribute['semantic']  # reflection text, emitted as a C / C3 string literal (H.1 D8)
            if semantic and not (isinstance(semantic, str) and C_IDENT.fullmatch(semantic)):
                _fail(f'entry {vertex["entry"]} vertex input {attribute["name"]}: semantic {semantic!r} is not an '
                      'identifier')
    upper = {}
    for s in model['structs']:
        key = s['host'].lower()
        if key in upper:
            _fail(f'struct {s["name"]}: host name {s["host"]} collides with {upper[key]} (case-insensitive)')
        upper[key] = s['host']


def _check_member(where: str, name: str, c3: bool) -> None:
    if not C_IDENT.fullmatch(name) or name in RESERVED:
        _fail(f'{where}: not usable as a C / C++ member name')
    if c3 and not C3_MEMBER.fullmatch(name):
        _fail(f'{where}: C3 member names must start lower-case')


def constant_names(manifest: dict) -> list:
    """Slot constants from declared layouts: [(NAME, value)] (value int or 1-char str), names unique."""
    out = []
    for layout_name, layout in sorted(manifest['layouts'].items()):
        base = layout_name.upper()
        for group in layout['sets']:
            for binding in group['bindings']:
                stem = f'{base}_{binding["name"].upper()}'
                d3d = {'uniform_buffer': 'b', 'texture': 't', 'storage_texture': 'u', 'sampler': 's'}.get(
                    binding['kind']) or ('t' if binding.get('access') == 'read' else 'u')
                out += [(f'{stem}_SET', group['set']), (f'{stem}_BINDING', binding['binding']),
                        (f'{stem}_D3D_SPACE', group['set']), (f'{stem}_D3D_REGISTER', binding['binding']),
                        (f'{stem}_D3D_CLASS', d3d)]
        push = layout['push_constants']
        if push is not None:
            out += [(f'{base}_PUSH_SIZE', push['size']), (f'{base}_PUSH_D3D_SPACE', push['d3d_space']),
                    (f'{base}_PUSH_D3D_REGISTER', push['d3d_register'])]
    return out


def _major(ftype: dict, major: str) -> dict:
    """Tag matrices with their memory order: row_major -> rows outer ([rows][cols]), column_major -> columns outer."""
    if ftype['kind'] == 'matrix':
        return {**ftype, 'major': major}
    if ftype['kind'] == 'array':
        return {**ftype, 'element': _major(ftype['element'], major)}
    return ftype


def _pascal(snake: str) -> str:
    return ''.join(part[:1].upper() + part[1:] for part in snake.split('_') if part)


def vertex_type_names(entry: str) -> tuple[str, str]:
    """(C suffix after `<prefix>_`, C3 type) of an entry's vertex struct."""
    return f'{entry}_vertex', _pascal(entry) + 'Vertex'


def build(manifest: dict, raw: dict, models: dict, outputs: dict) -> dict:
    """Host model (also recorded in the lock). outputs = {manifest-relative blob path: sha256}."""
    model = {
        'prefix': manifest['host_prefix'],
        'languages': list(manifest['host_code']),
        'matrix_layout': manifest['matrix_layout'],
        'target_specific': sorted(manifest['host_target_specific']),
        'structs': structs(raw, manifest['entries'], manifest['host_target_specific']),
        'vertex': vertex_inputs(models, manifest['entries']),
        'constants': constant_names(manifest),
        'blobs': [],
    }
    major = 'row' if manifest['matrix_layout'] == 'row_major' else 'column'
    for s in model['structs']:
        for field in s['fields']:
            if 'type' in field:
                field['type'] = _major(field['type'], major)
    # Every generated name per namespace (constants; types, case-insensitive) must be unique.
    names = [name for name, _ in model['constants']] + ['MATRIX_ROW_MAJOR', 'STATIC_ASSERT', 'SHADERS_H',
                                                         'BLOB_COUNT']
    names += [f'STAGE_{stage.upper()}' for stage in mf.STAGES]
    names += [f'BLOB_{entry["name"].upper()}' for entry in manifest['entries']]
    names += [f'{vertex["entry"].upper()}_VERTEX_STRIDE' for vertex in model['vertex']]
    for vertex in model['vertex']:
        names += [f'{vertex["entry"].upper()}_IN_{a["name"].upper()}_{suffix}' for a in vertex['attributes']
                  for suffix in ('LOCATION', 'OFFSET', 'SEMANTIC', 'SEMANTIC_INDEX')]
    duplicates = sorted({name for name in names if names.count(name) > 1})
    if duplicates:
        _fail(f'generated constant names collide: {duplicates}')
    types = [s['host'].lower() for s in model['structs']] + ['blob']
    for vertex in model['vertex']:
        types += [name.lower() for name in vertex_type_names(vertex['entry'])]
    duplicates = sorted({name for name in types if types.count(name) > 1})
    if duplicates:
        _fail(f'generated type names collide (case-insensitive; `blob` and `<entry>_vertex` are taken): '
              f'{duplicates}')
    for entry in manifest['entries']:
        blob = {'name': entry['name'], 'entry': entry['entry'], 'stage': entry['stage']}
        for target in mf.TARGET_NAMES:
            rel = mf.output_name(manifest, entry, target)
            present = target in entry['targets']
            blob[target] = rel.rsplit('/', 1)[-1] if present else ''
            blob[f'{target}_sha256'] = outputs[rel] if present else ''
        model['blobs'].append(blob)
    check_names(model, model['languages'])
    return model

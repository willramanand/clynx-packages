"""Pinned lexical Rust API inventory and reviewed C3 checklist, not rustdoc.

No code is executed and no Rust dependency is required. Reachability resolves
ordinary module declarations and simple use trees conservatively; macro,
conditional, external and ambiguous routes remain explicit unresolved records.
"""
import argparse
from collections import Counter, defaultdict
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
INDEX = Path('config/upstream-api-sources.json')
PARITY = Path('config/api-parity-map.json')
JSON_OUTPUT = Path('docs/api-inventory.json')
MD_OUTPUT = Path('docs/api-inventory.md')
STATUSES = {'unreviewed', 'missing', 'partial', 'implemented', 'verified', 'adapted', 'out_of_scope'}
RAW_LITERAL = re.compile(r'(?:br|cr|r)(#*)"')
CHAR_LITERAL = re.compile(r"(?:b)?'(?:\\(?:u\{[0-9A-Fa-f_]+\}|x[0-9A-Fa-f]{2}|.)|[^'\\\n])'")
IDENTIFIER = re.compile(r"(?:r#)?[A-Za-z_][A-Za-z_0-9]*|'[A-Za-z_][A-Za-z_0-9]*")
LIMITS = [
    'Lexical declaration inventory/checklist seed, not a complete semantic Rust API audit.',
    'Ordinary module/use-tree reachability only; macros, cfg evaluation, external exports, aliases and type resolution may add or hide API.',
    'Trait declarations include implicitly public members; trait implementation members are retained as skipped, not independent facade declarations.',
    'Private/restricted owners and unresolved owner identities cannot receive reviewed implementation status.',
    'No matching name establishes implementation. Only explicit reviewed mappings supply status, reasons and implementation/evidence references.',
    'Coverage percentage remains null; lexical item totals are not a semantic completeness denominator.',
]


def canonical(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=False, separators=(',', ':')).encode('utf-8')


def git_blob(data):
    return hashlib.sha1(b'blob ' + str(len(data)).encode('ascii') + b'\0' + data).hexdigest()


def normalized(tokens):
    return ' '.join(token['text'] for token in tokens)


def lex(source):
    """Tokenize while excluding nested comments and treating literals as opaque."""
    result = []
    i, line = 0, 1
    while i < len(source):
        start, start_line = i, line
        if source[i].isspace():
            line += source[i] == '\n'
            i += 1
            continue
        if source.startswith('//', i):
            end = source.find('\n', i)
            i = len(source) if end < 0 else end
            continue
        if source.startswith('/*', i):
            depth, i = 1, i + 2
            while i < len(source) and depth:
                if source.startswith('/*', i):
                    depth, i = depth + 1, i + 2
                elif source.startswith('*/', i):
                    depth, i = depth - 1, i + 2
                else:
                    line += source[i] == '\n'
                    i += 1
            if depth:
                raise ValueError(f'Unterminated block comment at line {start_line}')
            continue
        raw = RAW_LITERAL.match(source, i)
        if raw:
            closing = '"' + raw.group(1)
            end = source.find(closing, raw.end())
            if end < 0:
                raise ValueError(f'Unterminated raw string at line {start_line}')
            i = end + len(closing)
            kind = 'literal'
        elif source[i] == '"' or source.startswith(('b"', 'c"'), i):
            i += 1 if source[i] == '"' else 2
            while i < len(source):
                if source[i] == '\\':
                    i += 2
                elif source[i] == '"':
                    i += 1
                    break
                else:
                    i += 1
            else:
                raise ValueError(f'Unterminated string at line {start_line}')
            kind = 'literal'
        else:
            char = CHAR_LITERAL.match(source, i)
            ident = IDENTIFIER.match(source, i)
            if char:
                i = char.end()
                kind = 'literal'
            elif ident:
                i = ident.end()
                kind = 'identifier'
            else:
                pair = source[i:i + 2]
                i += 2 if pair in ('::', '->', '=>', '..', '&&', '||') else 1
                kind = 'punctuation'
        line += source[start:i].count('\n')
        result.append({'text': source[start:i], 'line': start_line, 'kind': kind})
    return result


def pairs(tokens):
    result, stack = {}, []
    closes = {')': '(', ']': '[', '}': '{'}
    for i, token in enumerate(tokens):
        text = token['text']
        if token['kind'] == 'literal':
            continue
        if text in ('(', '[', '{'):
            stack.append((text, i))
        elif text in closes:
            if not stack or stack[-1][0] != closes[text]:
                raise ValueError(f'Unbalanced Rust delimiter at line {token["line"]}')
            _, opening = stack.pop()
            result[opening] = i
    if stack:
        raise ValueError(f'Unclosed Rust delimiter at line {tokens[stack[-1][1]]["line"]}')
    return result


def module_for(path):
    parts = path.split('/')
    if 'src' not in parts:
        return Path(path).stem
    at = parts.index('src')
    crate = parts[at - 1]
    tail = parts[at + 1:]
    stem = Path(tail[-1]).stem
    tail = tail[:-1] + ([] if stem in ('mod', 'lib', crate) else [stem])
    return '::'.join([crate] + tail)


def use_paths(tokens, prefix=()):
    """Expand ordinary nested use trees; return source routes, excluding aliases."""
    words = [t['text'] if isinstance(t, dict) else t for t in tokens]
    output, part, depth = [], [], 0
    groups = []
    for word in words + [',']:
        if word == ',' and depth == 0:
            if part:
                groups.append(part)
            part = []
            continue
        part.append(word)
        depth += (word == '{') - (word == '}')
    for group in groups:
        if '{' in group:
            opening = group.index('{')
            head = tuple(w for w in group[:opening] if w != '::')
            output.extend(use_paths(group[opening + 1:-1], prefix + head))
        else:
            if 'as' in group:
                group = group[:group.index('as')]
            route = tuple(w for w in group if w != '::')
            if route and route[-1] == 'self':
                route = route[:-1]
            output.append(prefix + route)
    return output


class Scanner:
    def __init__(self, path, source):
        self.path, self.tokens = path, lex(source)
        self.pairs = pairs(self.tokens)
        self.items, self.skipped, self.unresolved, self.definitions = [], [], [], []
        self.root = module_for(path)

    def record(self, module, owner, kind, name, visibility, cfg, start, signature, **extra):
        item = {'source': {'path': self.path, 'line': self.tokens[start]['line']},
                'module': module, 'owner': owner or module, 'kind': kind, 'name': name,
                'visibility': visibility, 'cfg_context': list(cfg), 'signature': normalized(signature)}
        item.update(extra)
        self.items.append(item)
        return item

    def unresolved_at(self, category, start, module, detail, cfg):
        self.unresolved.append({'category': category, 'source': {'path': self.path, 'line': self.tokens[start]['line']},
                                'module': module, 'detail': detail, 'cfg_context': list(cfg)})

    def end_header(self, start, end):
        """Locate a declaration's body/terminator, skipping nested signature groups."""
        i, angles = start, 0
        while i < end:
            word = self.tokens[i]['text']
            if self.tokens[i]['kind'] == 'literal':
                i += 1
                continue
            if word in ('(', '['):
                i = self.pairs[i] + 1
                continue
            if word == '<':
                angles += 1
            elif word == '>':
                angles = max(0, angles - 1)
            elif word == '{' and angles:
                i = self.pairs[i] + 1
                continue
            elif word in ('{', ';'):
                return i
            i += 1
        return end

    def impl_owner(self, header):
        words = [t['text'] for t in header]
        at, depth = 1, 0
        if at < len(words) and words[at] == '<':
            depth = 1
            at += 1
            while at < len(words) and depth:
                depth += (words[at] == '<') - (words[at] == '>')
                at += 1
        remaining, depth, split = [], 0, None
        for word in words[at:]:
            if word == 'where' and depth == 0:
                break
            if word == 'for' and depth == 0:
                split = len(remaining)
            remaining.append(word)
            depth += (word == '<') - (word == '>')
        trait = ' '.join(remaining[:split]) if split is not None else None
        target = remaining[split + 1:] if split is not None else remaining
        before_generic = target[:target.index('<')] if '<' in target else target
        identifiers = [w for w in before_generic if re.fullmatch(r'(?:r#)?[A-Za-z_]\w*', w) and w not in ('mut', 'const', 'dyn')]
        return (identifiers[-1] if identifiers else '<unresolved-impl>'), trait

    def fields(self, first, end, module, owner, cfg, variant=False):
        i, ordinal = first, 0
        while i < end:
            if self.tokens[i]['text'] in (',', ';'):
                i += 1
                continue
            start, local_cfg = i, list(cfg)
            while i + 1 < end and self.tokens[i]['text'] == '#' and self.tokens[i + 1]['text'] == '[':
                closing = self.pairs[i + 1]
                attr = normalized(self.tokens[i + 2:closing])
                if attr.startswith(('cfg ', 'cfg_attr ')):
                    local_cfg.append(attr)
                    self.unresolved_at('conditional_reachability', i, module, attr, local_cfg)
                i = closing + 1
            visibility = 'implicit_enum' if variant else 'private'
            if i < end and self.tokens[i]['text'] == 'pub':
                visibility, i = 'pub', i + 1
                if i < end and self.tokens[i]['text'] == '(':
                    closing = self.pairs[i]
                    visibility = 'pub(' + normalized(self.tokens[i + 1:closing]) + ')'
                    i = closing + 1
            field_start = i
            angles = 0
            while i < end:
                word = self.tokens[i]['text']
                if word == ',' and angles == 0:
                    break
                angles = max(0, angles + (word == '<') - (word == '>'))
                if self.tokens[i]['text'] in ('(', '[', '{'):
                    i = self.pairs[i] + 1
                else:
                    i += 1
            signature = self.tokens[field_start:i]
            if signature and visibility != 'private':
                name = signature[0]['text'] if variant or (len(signature) > 1 and signature[1]['text'] == ':') else str(ordinal)
                self.record(module, owner, 'variant' if variant else 'field', name, visibility, local_cfg, start, signature)
            ordinal += 1

    def scope(self, first, end, module=None, owner=None, scope_kind='module', cfg=(), impl_trait=None):
        module = module or self.root
        i = first
        while i < end:
            if self.tokens[i]['text'] in (';', ','):
                i += 1
                continue
            start, attrs, local_cfg = i, [], list(cfg)
            while i + 1 < end and self.tokens[i]['text'] == '#':
                bracket = i + 1 + (self.tokens[i + 1]['text'] == '!')
                if bracket >= end or self.tokens[bracket]['text'] != '[':
                    break
                closing = self.pairs[bracket]
                attr = normalized(self.tokens[bracket + 1:closing])
                attrs.append(attr)
                if attr.startswith(('cfg ', 'cfg_attr ')):
                    local_cfg.append(attr)
                    self.unresolved_at('conditional_reachability', i, module, attr, local_cfg)
                elif attr.startswith(('derive ', 'path ', 'macro_export')):
                    self.unresolved_at('attribute_or_generated_reachability', i, module, attr, local_cfg)
                i = closing + 1
            if i >= end:
                break
            visibility = 'private'
            if self.tokens[i]['text'] == 'pub':
                visibility, i = 'pub', i + 1
                if i < end and self.tokens[i]['text'] == '(':
                    closing = self.pairs[i]
                    visibility = 'pub(' + normalized(self.tokens[i + 1:closing]) + ')'
                    i = closing + 1
            declaration = i
            while i < end and self.tokens[i]['text'] in ('unsafe', 'async', 'default', 'auto'):
                i += 1
            if i + 1 < end and self.tokens[i]['text'] == 'const' and self.tokens[i + 1]['text'] in ('fn', 'unsafe', 'async'):
                i += 1
                while i < end and self.tokens[i]['text'] in ('unsafe', 'async'):
                    i += 1
            extern_abi = False
            if i + 1 < end and self.tokens[i]['text'] == 'extern' and self.tokens[i + 1]['kind'] == 'literal':
                extern_abi = True
                i += 2
            if i >= end:
                break
            keyword = 'extern_block' if extern_abi and self.tokens[i]['text'] == '{' else self.tokens[i]['text']
            closing = self.end_header(i, end)
            if keyword == 'use':
                closing = i + 1
                while closing < end and self.tokens[closing]['text'] != ';':
                    closing = self.pairs[closing] + 1 if self.tokens[closing]['text'] in ('(', '[', '{') else closing + 1
            if closing == end:
                self.unresolved_at('unparsed_declaration', start, module, normalized(self.tokens[start:end])[:240], local_cfg)
                break
            body = self.tokens[closing]['text'] == '{'
            next_item = self.pairs[closing] + 1 if body else closing + 1
            header = self.tokens[declaration:closing]
            if keyword == 'impl':
                target, trait = self.impl_owner(self.tokens[i:closing])
                self.scope(closing + 1, self.pairs[closing], module, target, 'impl', local_cfg, trait)
            elif keyword == 'extern_block' or (keyword == 'extern' and body):
                self.unresolved_at('external_abi_reachability', start, module, normalized(header), local_cfg)
                self.scope(closing + 1, self.pairs[closing], module, None, 'extern', local_cfg)
            elif keyword in ('struct', 'enum', 'union', 'trait', 'mod', 'fn', 'type', 'const', 'static'):
                name_at = i + 1 + (keyword == 'static' and i + 1 < closing and self.tokens[i + 1]['text'] == 'mut')
                if name_at >= closing:
                    self.unresolved_at('unparsed_declaration', start, module, normalized(header)[:240], local_cfg)
                    i = next_item
                    continue
                name = self.tokens[name_at]['text']
                implicit = scope_kind == 'trait'
                public = visibility != 'private' or implicit
                kind = ('method' if owner else 'function') if keyword == 'fn' else keyword
                if keyword in ('type', 'const') and owner:
                    kind = 'associated_' + keyword
                if keyword in ('struct', 'enum', 'union', 'trait'):
                    self.definitions.append({'module': module, 'name': name, 'visibility': visibility, 'kind': keyword, 'cfg_context': local_cfg})
                if public:
                    self.record(module, owner, kind, name, 'implicit_trait' if implicit else visibility, local_cfg, start, header,
                                **({'impl_trait': impl_trait} if impl_trait else {}))
                elif keyword == 'fn' and owner:
                    self.skipped.append({'source': {'path': self.path, 'line': self.tokens[start]['line']}, 'module': module,
                                         'owner': owner, 'name': name, 'reason': 'trait_impl_member_not_independent_api' if impl_trait else 'private_method'})
                if keyword == 'mod' and body:
                    self.scope(closing + 1, self.pairs[closing], module + '::' + name, None, 'module', local_cfg)
                elif keyword == 'trait' and body:
                    self.scope(closing + 1, self.pairs[closing], module, name, 'trait', local_cfg)
                elif keyword in ('struct', 'union', 'enum') and body:
                    self.fields(closing + 1, self.pairs[closing], module, name, local_cfg, keyword == 'enum')
                elif keyword == 'struct' and not body:
                    for at in range(name_at + 1, closing):
                        if self.tokens[at]['text'] == '(':
                            self.fields(at + 1, self.pairs[at], module, name, local_cfg)
                            break
                if keyword == 'mod':
                    self.definitions.append({'module': module, 'name': name, 'visibility': visibility, 'kind': 'mod', 'cfg_context': local_cfg})
            elif keyword == 'use':
                if visibility != 'private':
                    self.record(module, owner, 'reexport', normalized(self.tokens[i + 1:closing]), visibility, local_cfg, start, header,
                                routes=[list(route) for route in use_paths(self.tokens[i + 1:closing])])
            elif keyword == 'extern' and i + 2 < closing and self.tokens[i + 1]['text'] == 'crate':
                name = self.tokens[i + 2]['text']
                if visibility != 'private':
                    self.record(module, owner, 'extern_crate', name, visibility, local_cfg, start, header)
                self.unresolved_at('external_export_reachability', start, module, normalized(header), local_cfg)
            else:
                macro = next((at for at in range(i, closing) if self.tokens[at]['text'] == '!'), None)
                if macro is not None or keyword == 'macro':
                    self.unresolved_at('macro_generated_api', start, module, normalized(header)[:240], local_cfg)
                    if keyword in ('macro_rules', 'macro') and (visibility != 'private' or any(a.startswith('macro_export') for a in attrs)):
                        name_at = i + 2 if keyword == 'macro_rules' else i + 1
                        self.record(module, owner, 'macro', self.tokens[name_at]['text'], 'macro_export' if visibility == 'private' else visibility, local_cfg, start, header)
                elif body:
                    self.unresolved_at('unparsed_scope', start, module, normalized(header)[:240], local_cfg)
            i = next_item
        return self


def qualify(module, route):
    route = list(route)
    if not route:
        return module
    if route[0] == 'crate':
        return '::'.join([module.split('::')[0]] + route[1:])
    if route[0] == 'self':
        return '::'.join([module] + route[1:])
    if route[0] == 'super':
        parts = module.split('::')
        while route and route[0] == 'super':
            parts.pop()
            route.pop(0)
        return '::'.join(parts + route)
    return '::'.join([module] + route)


def resolve_reachability(items, definitions, modules, unresolved):
    roots = {m.split('::')[0] for m in modules}
    reachable_modules, exported_symbols = set(roots), set()
    types = defaultdict(list)
    for definition in definitions:
        types[definition['module'] + '::' + definition['name']].append(definition)
    # Out-of-line files inherit conditions from every declaring module ancestor.
    # Alternatives are recorded, never evaluated against this machine's cfg.
    def conditions(candidates, label):
        alternatives = sorted({tuple(candidate['cfg_context']) for candidate in candidates})
        if not alternatives or () in alternatives:
            return []
        if len(alternatives) == 1:
            return [label + ': ' + value for value in alternatives[0]]
        return [label + ': unevaluated alternatives ' + json.dumps(alternatives, ensure_ascii=False)]
    changed = True
    while changed:
        before = (len(reachable_modules), len(exported_symbols))
        for definition in definitions:
            if definition['kind'] == 'mod' and definition['visibility'] == 'pub' and definition['module'] in reachable_modules:
                reachable_modules.add(definition['module'] + '::' + definition['name'])
        for item in items:
            if item['kind'] != 'reexport' or item['visibility'] != 'pub' or item['module'] not in reachable_modules:
                continue
            for route in item['routes']:
                target = qualify(item['module'], route)
                if target.endswith('::*') and target[:-3] in modules:
                    reachable_modules.add(target[:-3])
                elif target in modules:
                    reachable_modules.add(target)
                elif target.rsplit('::', 1)[0] in modules:
                    exported_symbols.add(target)
        changed = before != (len(reachable_modules), len(exported_symbols))
    for item in items:
        inherited = []
        parts = item['module'].split('::')
        for length in range(2, len(parts) + 1):
            qualified = '::'.join(parts[:length])
            inherited.extend(conditions([definition for definition in types.get(qualified, []) if definition['kind'] == 'mod'], 'module ' + qualified))
        if item['owner'] != item['module']:
            inherited.extend(conditions(types.get(item['module'] + '::' + item['owner'], []), 'owner ' + item['owner']))
        item['cfg_context'] = list(dict.fromkeys(inherited + item['cfg_context']))
        if inherited:
            unresolved.append({'category': 'inherited_conditional_reachability', 'source': item['source'], 'module': item['module'],
                               'detail': '; '.join(inherited), 'cfg_context': item['cfg_context']})
        public = item['visibility'] in ('pub', 'implicit_trait', 'implicit_enum', 'macro_export')
        if not public:
            state, reason = 'inaccessible', 'restricted visibility'
        elif item['owner'] != item['module']:
            owner_name = item['module'] + '::' + item['owner']
            candidates = types.get(owner_name, [])
            if not candidates:
                state, reason = 'unresolved', 'owner type/trait is not resolved in this source module'
            elif not any(d['visibility'] == 'pub' for d in candidates):
                state, reason = 'inaccessible', 'owner type/trait has private or restricted visibility'
            elif any(d['visibility'] != 'pub' for d in candidates):
                state, reason = 'unresolved', 'owner has conditional public/private declarations; branch resolution required'
            elif item['module'] in reachable_modules or owner_name in exported_symbols:
                state, reason = 'lexical_candidate', 'public owner has ordinary module/reexport route; semantic qualification remains'
            else:
                state, reason = 'unresolved', 'public owner lacks a proven ordinary root reexport route'
        elif item['module'] in reachable_modules or item['module'] + '::' + item['name'] in exported_symbols or item['visibility'] == 'macro_export':
            state, reason = 'lexical_candidate', 'ordinary public module/reexport route; semantic qualification remains'
        else:
            state, reason = 'unresolved', 'declaration lacks a proven ordinary root reexport route'
        if item['kind'] in ('extern_crate', 'macro'):
            state, reason = 'unresolved', 'external or macro generated surface requires semantic review'
        item['reachability'] = {'state': state, 'reason': reason}
        item['review_eligible'] = state == 'lexical_candidate'
        if state == 'unresolved':
            unresolved.append({'category': 'item_reachability', 'source': item['source'], 'module': item['module'],
                               'detail': item['owner'] + '::' + item['name'] + ': ' + reason, 'cfg_context': item['cfg_context']})
        if item['kind'] == 'reexport':
            for route in item['routes']:
                target = qualify(item['module'], route)
                if (target[:-3] if target.endswith('::*') else target.rsplit('::', 1)[0]) not in modules:
                    unresolved.append({'category': 'external_or_unresolved_reexport', 'source': item['source'], 'module': item['module'],
                                       'detail': target, 'cfg_context': item['cfg_context']})


def assign_ids(items):
    groups = defaultdict(list)
    for item in items:
        base = '::'.join([item['source']['path'], item['owner'], item['kind'], item['name']])
        groups[base].append(item)
    for base, group in groups.items():
        used = Counter()
        for item in group:
            suffix = ''
            if len(group) > 1:
                key = {'module': item['module'], 'signature': item['signature'], 'cfg': item['cfg_context'], 'impl_trait': item.get('impl_trait')}
                digest = hashlib.sha256(canonical(key)).hexdigest()[:12]
                used[digest] += 1
                suffix = '@' + digest + ('-' + str(used[digest]) if used[digest] > 1 else '')
            item['id'] = base + suffix


def safe_path(root, relative, label):
    if not isinstance(relative, str) or not relative or Path(relative).is_absolute():
        raise ValueError(f'{label} must be a repository-relative path')
    resolved = (root / relative).resolve()
    if not resolved.is_relative_to(root.resolve()):
        raise ValueError(f'{label} escapes repository root: {relative}')
    return resolved


def validate_mappings(root, manifest, items, index):
    if manifest.get('schema') != 1:
        raise ValueError('Unsupported parity-map schema')
    for key in ('repository', 'commit'):
        if manifest.get(key) != index.get(key):
            raise ValueError(f'Parity-map {key} does not match source index')
    by_id, seen = {item['id']: item for item in items}, set()
    for mapping in manifest.get('mappings', []):
        identity = mapping.get('id')
        if identity in seen:
            raise ValueError(f'Duplicate parity mapping: {identity}')
        seen.add(identity)
        if identity not in by_id:
            raise ValueError(f'Unknown/stale parity mapping: {identity}')
        status = mapping.get('status')
        if status not in STATUSES or status == 'unreviewed':
            raise ValueError(f'Reviewed mapping needs a supported non-unreviewed status: {identity}')
        if not by_id[identity]['review_eligible']:
            raise ValueError(f'Cannot review inaccessible/unresolved owner API: {identity}')
        if not isinstance(mapping.get('reason'), str) or not mapping['reason'].strip():
            raise ValueError(f'Reviewed mapping needs a reason: {identity}')
        implementation, evidence = mapping.get('implementation', []), mapping.get('evidence', [])
        if not evidence or (status in ('partial', 'implemented', 'verified', 'adapted') and not implementation):
            raise ValueError(f'Reviewed mapping needs implementation/evidence references: {identity}')
        for reference in implementation + evidence:
            if not isinstance(reference, dict) or not isinstance(reference.get('detail'), str) or not reference['detail'].strip():
                raise ValueError(f'Review reference needs path and detail: {identity}')
            path = safe_path(root, reference.get('path'), 'Review reference')
            if not path.is_file():
                raise ValueError(f'Missing review reference: {reference.get("path")}')
        by_id[identity]['status'] = status
        by_id[identity]['review'] = {key: mapping.get(key, []) for key in ('reason', 'implementation', 'evidence')}
    return items


def inventory(root):
    index_path, parity_path = root / INDEX, root / PARITY
    if not index_path.is_file():
        raise ValueError(f'Missing pinned source index: {INDEX.as_posix()}')
    if not parity_path.is_file():
        raise ValueError(f'Missing reviewed parity map: {PARITY.as_posix()}')
    index = json.loads(index_path.read_text(encoding='utf-8'))
    parity = json.loads(parity_path.read_text(encoding='utf-8'))
    if index.get('schema', index.get('schema_version')) != 1 or (index.get('schema') is not None and index.get('schema_version', 1) != index['schema']) or not isinstance(index.get('sources'), list):
        raise ValueError('Unsupported pinned source-index schema')
    if not index.get('repository') or not re.fullmatch('[0-9a-f]{40}', index.get('commit', '')):
        raise ValueError('Source index needs repository and exact 40-digit Git commit')
    sources, items, skipped, unresolved, definitions, modules, seen = [], [], [], [], [], set(), set()
    for entry in sorted(index['sources'], key=lambda row: row['path']):
        path = entry['path']
        if path in seen:
            raise ValueError(f'Duplicate pinned source path: {path}')
        seen.add(path)
        cached = safe_path(root, entry['cache_path'], 'Pinned cache path')
        if not cached.is_file():
            raise ValueError(f'Missing pinned source cache: {entry["cache_path"]}')
        data = cached.read_bytes()
        if hashlib.sha256(data).hexdigest() != entry.get('sha256'):
            raise ValueError(f'Pinned source SHA256 drift: {path}')
        if git_blob(data) != entry.get('git_blob'):
            raise ValueError(f'Pinned source Git blob drift: {path}')
        sources.append({key: entry[key] for key in ('path', 'git_blob', 'cache_path', 'sha256')})
        if not path.endswith('.rs'):
            skipped.append({'source': {'path': path, 'line': 1}, 'reason': 'non_Rust_source'})
            continue
        try:
            scanner = Scanner(path, data.decode('utf-8'))
            scanner.scope(0, len(scanner.tokens))
        except (ValueError, UnicodeError) as error:
            raise ValueError(f'Cannot inventory pinned source {path}: {error}') from error
        items.extend(scanner.items)
        skipped.extend(scanner.skipped)
        unresolved.extend(scanner.unresolved)
        definitions.extend(scanner.definitions)
        modules.add(scanner.root)
        modules.update(d['module'] + '::' + d['name'] for d in scanner.definitions if d['kind'] == 'mod')
    resolve_reachability(items, definitions, modules, unresolved)
    assign_ids(items)
    for item in items:
        item['status'] = 'unreviewed'
    validate_mappings(root, parity, items, index)
    items.sort(key=lambda row: row['id'])
    skipped.sort(key=lambda row: (row['source']['path'], row['source']['line'], row.get('name', ''), row['reason']))
    unresolved.sort(key=lambda row: (row['source']['path'], row['source']['line'], row['category'], row['detail']))
    states = Counter(item['status'] for item in items)
    return {'schema': 1, 'repository': index['repository'], 'commit': index['commit'], 'coverage_percentage': None,
            'source_index_digest': hashlib.sha256(canonical(index)).hexdigest(), 'parity_map_digest': hashlib.sha256(canonical(parity)).hexdigest(),
            'extraction_limits': LIMITS, 'sources': sources, 'items': items, 'skipped': skipped, 'unresolved': unresolved,
            'unresolved_external_exports': index.get('unresolved_external_exports', []),
            'root_reexports': [item['id'] for item in items if item['kind'] == 'reexport' and item['module'] == item['module'].split('::')[0]],
            'summary': {'lexical_items': len(items), 'review_eligible_candidates': sum(item['review_eligible'] for item in items),
                        'reviewed_items': sum(item['status'] != 'unreviewed' for item in items), 'statuses': dict(sorted(states.items())),
                        'skipped_records': len(skipped), 'unresolved_records': len(unresolved)}}


def markdown(data):
    items = data['items']
    rows = ['# Pinned public API inventory and checklist', '',
            f"Reference: [{data['repository']} at `{data['commit']}`](https://github.com/{data['repository']}/tree/{data['commit']}/crates/gpui/src).", '',
            'This is a lexical inventory and reviewed checklist seed. It is not a complete semantic Rust API audit. Coverage percentage is **unset**.', '',
            'Regenerate with `python tools/audit-public-api.py`; verify without writing with `python tools/audit-public-api.py --check`.', '',
            'The [JSON inventory](api-inventory.json) retains every item, source identity, skipped record and unresolved route. '
            'The [review map](../config/api-parity-map.json) is the only source of implementation status; matching names earn no credit.', '',
            '## Extraction limits', '']
    rows.extend('- ' + limit for limit in data['extraction_limits'])
    rows.extend(['', '## Counts without a completion denominator', '', '| Measure | Count |', '|---|---:|'])
    rows.extend(f'| {key.replace("_", " ")} | {value} |' for key, value in data['summary'].items() if key != 'statuses')
    rows.extend(['', '## Actionable method hotspots', '', 'Prioritize review of the largest unreviewed candidate method groups. Resolve reachability before assigning implementation status.', '',
                 '| Module | Unreviewed candidate methods | All lexical items |', '|---|---:|---:|'])
    totals = Counter(item['module'] for item in items)
    hot = Counter(item['module'] for item in items if item['kind'] == 'method' and item['review_eligible'] and item['status'] == 'unreviewed')
    rows.extend(f'| `{module}` | {count} | {totals[module]} |' for module, count in sorted(hot.items(), key=lambda pair: (-pair[1], pair[0])))
    rows.extend(['', '## Reviewed seed mappings', '', '| Item | State | Mapping and remaining work |', '|---|---|---|'])
    for item in items:
        if 'review' in item:
            links = ', '.join(f"[{ref['path']}](../{ref['path']})" for ref in item['review']['implementation'] + item['review']['evidence'])
            rows.append(f"| `{item['owner']}::{item['name']}` | {item['status']} | {item['review']['reason'].replace('|', '/')} {links} |")
    rows.extend(['', '## Unreviewed candidate methods', '', 'Each method below has an ordinary lexical public route and still needs an explicit contract review. Conditions remain unevaluated.', '',
                 '| Source | Owner and method | Conditions |', '|---|---|---|'])
    for item in sorted(items, key=lambda row: (row['source']['path'], row['source']['line'], row['id'])):
        if item['kind'] == 'method' and item['review_eligible'] and item['status'] == 'unreviewed':
            source = item['source']
            url = f"https://github.com/{data['repository']}/blob/{data['commit']}/{source['path']}#L{source['line']}"
            condition = '; '.join(item['cfg_context']).replace('|', '/') or 'unconditional lexical declaration'
            rows.append(f"| [{source['path']}:{source['line']}]({url}) | `{item['owner']}::{item['name']}` | {condition} |")
    rows.extend(['', '## Unresolved and skipped records', '',
                 'The JSON preserves individual macro/attribute, conditional, external export, owner-resolution and parser-scope records. '
                 'Private/restricted owners are retained but cannot receive reviewed status. Trait implementation members are retained as skipped to avoid counting them as independent facade declarations.', '',
                 '| Unresolved category | Records |', '|---|---:|'])
    rows.extend(f'| {category} | {count} |' for category, count in sorted(Counter(row['category'] for row in data['unresolved']).items()))
    rows.extend(['', 'External exports supplied by the pinned source index remain unresolved; their transitive APIs are outside this lexical source inventory.', ''])
    return '\n'.join(rows)


def update(root=ROOT, check=False):
    root = Path(root)
    data = inventory(root)
    outputs = {JSON_OUTPUT: json.dumps(data, indent=2, ensure_ascii=False) + '\n', MD_OUTPUT: markdown(data)}
    for relative, content in outputs.items():
        path = root / relative
        expected = content.encode('utf-8')
        if check:
            if not path.is_file() or path.read_bytes() != expected:
                raise ValueError(f'API inventory differs: {relative.as_posix()}; regenerate after review')
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(expected)
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='verify pinned cache, review map and generated outputs without writing')
    parser.add_argument('--root', type=Path, default=ROOT)
    args = parser.parse_args()
    try:
        data = update(args.root, args.check)
    except (ValueError, KeyError, TypeError, OSError) as error:
        parser.exit(1, f'API inventory error: {error}\n')
    print(f"API inventory {'checked' if args.check else 'generated'}: {len(data['sources'])} pinned sources, "
          f"{len(data['items'])} lexical items, {data['summary']['reviewed_items']} reviewed mappings; coverage unset")


if __name__ == '__main__':
    main()

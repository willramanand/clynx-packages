"""Bundle vocabulary generator (docs/architecture/framework-bundle.md step 2).

framework/bundle/primitives.json  -> framework/bundle/vocab_gen.c3 (committed, deterministic)
framework/bundle/vocab.lock.json  =  append-only record of every id ever assigned

Checks, all fatal:
  - schema: dense ids in listing order, unique lexical names, cross references, known types/kinds/units;
  - stability: every locked row keeps its id, name, since and signature (no reuse, reorder, rename, removal,
    changed meaning); new rows only append; rows of a frozen minor cannot appear later; each table keeps its
    version (format/isa); locked sets (element attrs/events, style_prop units) only grow, element required
    attrs only shrink;
  - widths: id counts fit their bundle encoding (builtin <= 256, CALL u8; a11y enum values <= 256, u8;
    others <= 65536, u16); since <= 255; units <= 32 (u32 mask);
  - versions: since <= the reader minor in framework/bundle/format.c3 (builtins: ISA minor), non-decreasing by id;
  - engine drift: mirrored tables == kebab-case of the engine enum (role set == src/accessibility/values.c3 Role);
    every "engine" name exists in its engine enum. Engine files are read as text only (framework imports no
    engine module, D22).

Usage: python -I tools/gen-fw-vocab.py [--root DIR] [--check]
  default  validate, append new rows to the lock, write vocab_gen.c3
  --check  validate only; fail when the lock lacks new rows or vocab_gen.c3 is stale (no writes)
"""
import argparse
import json
import re
import sys
from pathlib import Path

PRIMITIVES = 'framework/bundle/primitives.json'
LOCK = 'framework/bundle/vocab.lock.json'
OUTPUT = 'framework/bundle/vocab_gen.c3'
FORMAT_C3 = 'framework/bundle/format.c3'

# Table key -> (C3 Table member, constant prefix). Order = C3 enum order; never reorder (append only).
TABLES = [
    ('element', 'ELEMENT', 'ELEMENT'),
    ('attr', 'ATTR', 'ATTR'),
    ('event', 'EVENT', 'EVENT'),
    ('bindable', 'BINDABLE', 'BIND'),
    ('style_prop', 'STYLE_PROP', 'PROP'),
    ('unit', 'UNIT', 'UNIT'),
    ('state', 'STATE', 'STATE'),
    ('media', 'MEDIA', 'MEDIA'),
    ('role', 'ROLE', 'ROLE'),
    ('a11y_prop', 'A11Y_PROP', 'A11Y'),
    ('builtin', 'BUILTIN', 'BUILTIN'),
]
VALUE_TABLES = ('attr', 'style_prop', 'a11y_prop')  # rows may carry an ordered "values" list (own ids)
VALUE_KINDS = ['bool', 'i64', 'f64', 'string', 'list', 'enum', 'ref', 'asset', 'key', 'tristate', 'role']
PROP_KINDS = ['length', 'number', 'integer', 'color', 'keyword', 'gradient', 'shadow-list', 'track-list', 'grid-line',
              'font-family', 'string', 'material', 'transition']
DEGRADES = ['none', 'instant', 'fallback', 'base']  # U4: transition -> instant, material -> fallback, state shadow -> base

# Id caps from the bundle encoding widths. Default u16 operand; builtins ride CALL's u8 operand; a11y enum values
# (aria-live and friends) are stored as u8.
ID_CAP = 65536
TABLE_CAPS = {'builtin': 256}
VALUE_CAPS = {'a11y_prop': 256}
SINCE_CAP = 255
UNIT_CAP = 32
# Per-row sets locked as data (4th lock field). 'grow': removal is an error; 'shrink': an addition is an error.
LOCK_SETS = {'element': (('attrs', 'grow'), ('events', 'grow'), ('required', 'shrink')),
             'style_prop': (('units', 'grow'),)}

KEBAB = re.compile(r'[a-z][a-z0-9]*(-[a-z0-9]+)*\Z')
IDENT = re.compile(r'[A-Za-z_][A-Za-z0-9_]*\Z')
SNAKE = re.compile(r'[a-z][a-z0-9_]*\Z')
UNIT_NAME = re.compile(r'[a-z]+\Z')
ENGINE_REF = re.compile(r'([A-Za-z]+)\.([A-Z][A-Z0-9_]*)\Z')

LOCK_ABOUT = ('Append-only: every bundle vocabulary id ever assigned, [name, since, signature, sets?] by id, plus '
              'each table version. Written by tools/gen-fw-vocab.py; a hand edit other than an append is a '
              'format-major change.')


class VocabError(Exception):
    pass


def kebab(member: str) -> str:
    return member.lower().replace('_', '-')


def const_name(name: str) -> str:
    return re.sub(r'[^A-Z0-9]+', '_', name.upper()).strip('_')


def c3_string(s: str) -> str:
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def strip_c3_comments(text: str) -> str:
    text = re.sub(r'/\*.*?\*/', ' ', text, flags=re.S)
    text = re.sub(r'<\*.*?\*>', ' ', text, flags=re.S)
    return re.sub(r'//[^\n]*', ' ', text)


def read_c3_const(text: str, name: str) -> int:
    m = re.search(r'\bconst\s+\w+\s+' + name + r'\s*=\s*(\d+)\s*;', strip_c3_comments(text))
    if not m:
        raise VocabError(f'{FORMAT_C3}: constant {name} not found')
    return int(m.group(1))


def parse_engine_enum(text: str, enum: str) -> list[str]:
    m = re.search(r'\benum\s+' + enum + r'\b[^{;]*\{([^}]*)\}', strip_c3_comments(text))
    if not m:
        return []
    members = []
    for part in m.group(1).split(','):
        part = part.split('=')[0].strip()
        if part:
            members.append(part)
    return members


def cap_for(path: str) -> int:
    """Id cap of a lock path ('builtin', 'a11y_prop/live/values', ...)."""
    parts = path.split('/')
    if len(parts) == 1:
        return TABLE_CAPS.get(parts[0], ID_CAP)
    return VALUE_CAPS.get(parts[0], ID_CAP)


def lock_sets(table: str, row: dict) -> dict | None:
    fields = LOCK_SETS.get(table)
    if not fields:
        return None
    return {f: sorted(row.get(f, [])) for f, _ in fields}


def signature(table: str, row: dict) -> str:
    if table in ('attr', 'bindable', 'a11y_prop'):
        return row['type']
    if table == 'event':
        return ','.join(f'{a[0]}:{a[1]}' for a in row['args'])
    if table == 'style_prop':
        return row['kind'] + '/' + row['degrade']
    if table == 'unit':
        return row['css']
    if table == 'media':
        return row['css']
    if table == 'builtin':
        return '(' + ','.join(row['params']) + ')->' + row['result']
    return ''


class Vocab:
    def __init__(self, root: Path):
        self.root = root
        self.errors: list[str] = []
        self.data = self._load_json(PRIMITIVES)
        fmt = (root / FORMAT_C3).read_text(encoding='utf-8')
        self.minor = {'format': read_c3_const(fmt, 'FORMAT_MINOR'), 'isa': read_c3_const(fmt, 'ISA_MINOR')}
        self.tables: dict[str, dict] = {}
        self.versions: dict[str, str] = {}
        self.engine_cache: dict[str, list[str] | None] = {}

    def _load_json(self, rel: str):
        path = self.root / rel
        try:
            return json.loads(path.read_text(encoding='utf-8'))
        except FileNotFoundError:
            raise VocabError(f'{rel}: missing')
        except json.JSONDecodeError as e:
            raise VocabError(f'{rel}: invalid JSON: {e}')

    def err(self, msg: str) -> None:
        self.errors.append(msg)

    # ---- schema ---------------------------------------------------------------------------------------------

    def validate(self) -> None:
        d = self.data
        if d.get('schema') != 'ptah-primitives/1':
            raise VocabError(f'{PRIMITIVES}: schema must be "ptah-primitives/1"')
        tables = d.get('tables')
        want = [t[0] for t in TABLES]
        if not isinstance(tables, dict) or sorted(tables) != sorted(want):
            raise VocabError(f'{PRIMITIVES}: tables must be exactly {want}')
        for key, _, _ in TABLES:
            t = tables[key]
            version = t.get('version')
            if version not in ('format', 'isa'):
                self.err(f'{key}: version must be "format" or "isa"')
                version = 'format'
            self.versions[key] = version
            rows = t.get('rows')
            if not isinstance(rows, list) or not rows:
                raise VocabError(f'{key}: rows must be a non-empty list')
            self.tables[key] = t
            self._check_rows(key, rows, self.minor[version], KEBAB if key not in ('bindable', 'unit', 'builtin')
                             else {'bindable': None, 'unit': UNIT_NAME, 'builtin': SNAKE}[key])
        if self.errors:
            return
        self._check_tables()

    def _check_rows(self, path: str, rows: list, minor: int, lexical, owner_since: int = 0) -> None:
        seen = set()
        last_since = owner_since
        for i, row in enumerate(rows):
            where = f'{path}[{i}]'
            if not isinstance(row, dict):
                self.err(f'{where}: row must be an object')
                continue
            if row.get('id') != i:
                self.err(f'{where}: id {row.get("id")!r} != position {i} (ids are dense, in listing order)')
            name = row.get('name')
            if not isinstance(name, str):
                self.err(f'{where}: name must be a string')
                continue
            if lexical is not None and not lexical.match(name):
                self.err(f'{where}: name {name!r} breaks the lexical rule {lexical.pattern}')
            if name in seen:
                self.err(f'{where}: duplicate name {name!r}')
            seen.add(name)
            since = row.get('since', 0)
            if not isinstance(since, int) or isinstance(since, bool) or since < 0:
                self.err(f'{where}: since must be a non-negative int')
                continue
            if since > SINCE_CAP:
                self.err(f'{where} {name!r}: since {since} > {SINCE_CAP} (u8 minor)')
            if since > minor:
                self.err(f'{where} {name!r}: since {since} > reader minor {minor}')
            if since < last_since:
                self.err(f'{where} {name!r}: since {since} < earlier row since {last_since} (append order)')
            last_since = max(last_since, since)
            if not isinstance(row.get('retired', False), bool):
                self.err(f'{where}: retired must be a bool')
        cap = cap_for(path)
        if len(rows) > cap:
            self.err(f'{path}: {len(rows)} ids > cap {cap} (bundle encoding width)')

    def _names(self, key: str) -> dict[str, int]:
        return {r['name']: r['id'] for r in self.tables[key]['rows']}

    def _check_type(self, where: str, t, optional_ok: bool = False) -> None:
        if not isinstance(t, str):
            self.err(f'{where}: type must be a string')
            return
        base = t[:-1] if optional_ok and t.endswith('?') else t
        if base not in VALUE_KINDS:
            self.err(f'{where}: unknown type {t!r} (known: {", ".join(VALUE_KINDS)})')

    def _check_values(self, key: str, row: dict, need: bool) -> None:
        values = row.get('values')
        where = f'{key}/{row["name"]}'
        if values is None:
            if need:
                self.err(f'{where}: needs a non-empty "values" list')
            return
        if not need and key != 'style_prop':
            self.err(f'{where}: "values" only allowed on enum types')
        if not isinstance(values, list) or not values:
            self.err(f'{where}: values must be a non-empty list')
            return
        self._check_rows(f'{where}/values', values, self.minor[self.versions[key]], KEBAB, row.get('since', 0))

    def _check_tables(self) -> None:
        roles = self._names('role')
        attrs = self._names('attr')
        events = self._names('event')
        elements = self._names('element')
        units = self._names('unit')
        for row in self.tables['element']['rows']:
            where = f'element/{row["name"]}'
            if row.get('role') not in roles:
                self.err(f'{where}: default role {row.get("role")!r} not in role table')
            for field, known in (('attrs', attrs), ('events', events)):
                lst = row.get(field)
                if not isinstance(lst, list) or len(set(lst)) != len(lst):
                    self.err(f'{where}: {field} must be a list without duplicates')
                    continue
                for n in lst:
                    if n not in known:
                        self.err(f'{where}: {field} names unknown {n!r}')
            req = row.get('required', [])
            if not isinstance(req, list) or any(n not in row.get('attrs', []) for n in req):
                self.err(f'{where}: required must list own attrs')
        for row in self.tables['attr']['rows']:
            self._check_type(f'attr/{row["name"]}', row.get('type'))
            self._check_values('attr', row, row.get('type') == 'enum')
        for row in self.tables['event']['rows']:
            where = f'event/{row["name"]}'
            args = row.get('args')
            if not isinstance(args, list):
                self.err(f'{where}: args must be a list')
                continue
            seen = set()
            for a in args:
                if not (isinstance(a, list) and len(a) == 2 and isinstance(a[0], str)):
                    self.err(f'{where}: arg must be [name, type]')
                    continue
                if not IDENT.match(a[0]) or a[0] in seen:
                    self.err(f'{where}: arg name {a[0]!r} not an identifier or duplicate')
                seen.add(a[0])
                self._check_type(f'{where}/{a[0]}', a[1], optional_ok=True)
        for row in self.tables['bindable']['rows']:
            where = f'bindable/{row["name"]}'
            parts = row['name'].split('.')
            if len(parts) != 2 or not all(KEBAB.match(p) for p in parts):
                self.err(f'{where}: name must be <element>.<prop> (kebab)')
            elif parts[0] not in elements:
                self.err(f'{where}: unknown element {parts[0]!r}')
            self._check_type(where, row.get('type'))
        for row in self.tables['style_prop']['rows']:
            where = f'style_prop/{row["name"]}'
            if row.get('kind') not in PROP_KINDS:
                self.err(f'{where}: unknown kind {row.get("kind")!r}')
            if row.get('degrade') not in DEGRADES:
                self.err(f'{where}: degrade must be one of {DEGRADES}')
            u = row.get('units')
            if not isinstance(u, list) or len(set(u)) != len(u) or any(x not in units for x in u):
                self.err(f'{where}: units must be distinct names from the unit table')
            if not isinstance(row.get('engine'), list):
                self.err(f'{where}: engine must be a list of Enum.MEMBER names')
            self._check_values('style_prop', row, row.get('kind') == 'keyword')
        if len(self.tables['unit']['rows']) > UNIT_CAP:
            self.err(f'unit: more than {UNIT_CAP} units do not fit the u32 unit mask')
        for key in ('unit', 'media'):
            for row in self.tables[key]['rows']:
                if not isinstance(row.get('css'), str):
                    self.err(f'{key}/{row["name"]}: css must be a string')
        for row in self.tables['a11y_prop']['rows']:
            self._check_type(f'a11y_prop/{row["name"]}', row.get('type'))
            self._check_values('a11y_prop', row, row.get('type') == 'enum')
        for row in self.tables['builtin']['rows']:
            where = f'builtin/{row["name"]}'
            if not isinstance(row.get('params'), list):
                self.err(f'{where}: params must be a list')
                continue
            for p in row['params']:
                self._check_type(where, p)
            self._check_type(where, row.get('result'))
        self._check_const_names()

    def _check_const_names(self) -> None:
        seen: dict[str, str] = {}
        for key, _, prefix in TABLES:
            for row in self.tables[key]['rows']:
                c = f'{prefix}_{const_name(row["name"])}'
                if c in seen:
                    self.err(f'{key}/{row["name"]}: constant {c} collides with {seen[c]}')
                seen[c] = f'{key}/{row["name"]}'

    # ---- stability ------------------------------------------------------------------------------------------

    def lock_lists(self) -> dict[str, list]:
        """Every id-bearing list as path -> [[name, since, signature], ...] in id order."""
        out = {}
        for key, _, _ in TABLES:
            rows = self.tables[key]['rows']
            out[key] = [[r['name'], r.get('since', 0), signature(key, r)] + ([lock_sets(key, r)] if key in LOCK_SETS
                        else []) for r in rows]
            if key in VALUE_TABLES:
                for r in rows:
                    if 'values' in r:
                        out[f'{key}/{r["name"]}/values'] = [[v['name'], v.get('since', 0), ''] for v in r['values']]
        return out

    def check_lock(self, lock: dict) -> dict[str, list]:
        """Compare against the lock; return the appended lock lists (locked entries keep id, name, since, sig)."""
        current = self.lock_lists()
        locked = lock.get('tables', {})
        frozen = lock.get('frozen', {})
        for key, version in lock.get('versions', {}).items():
            if key in self.versions and self.versions[key] != version:
                self.err(f'{key}: version changed {version!r} -> {self.versions[key]!r} (format major)')
        for path, old in locked.items():
            new = current.get(path)
            if new is None:
                self.err(f'{path}: locked list removed ({len(old)} ids); retire rows instead of deleting')
                continue
            new_names = [n[0] for n in new]
            table = path if '/' not in path else None
            for i, entry in enumerate(old):
                name, since, sig = entry[:3]
                if i >= len(new):
                    self.err(f'{path}: locked id {i} {name!r} removed; retire it instead')
                    continue
                cur = new[i]
                if cur[0] != name:
                    if name in new_names:
                        self.err(f'{path}: id {i} reordered: lock has {name!r}, now {cur[0]!r} '
                                 f'({name!r} moved to id {new_names.index(name)})')
                    elif any(e[0] == cur[0] for e in old):
                        self.err(f'{path}: id {i} reordered: lock has {name!r}, now {cur[0]!r}')
                    else:
                        self.err(f'{path}: id {i} reused: lock has {name!r}, now {cur[0]!r} '
                                 f'(ids are never reused; append {cur[0]!r} with a new id)')
                    continue
                if cur[1] != since:
                    self.err(f'{path}: id {i} {name!r} since changed {since} -> {cur[1]}')
                if cur[2] != sig:
                    self.err(f'{path}: id {i} {name!r} meaning changed {sig!r} -> {cur[2]!r} (format major)')
                if table in LOCK_SETS:
                    self._check_sets(f'{path}: id {i} {name!r}', table, entry[3] if len(entry) > 3 else {}, cur[3])
        merged = {}
        for path, new in current.items():
            old = locked.get(path, [])
            version = self.versions[path.split('/')[0]]
            for i in range(len(old), len(new)):
                if new[i][1] in frozen.get(version, []):
                    self.err(f'{path}: new id {i} {new[i][0]!r} added to frozen {version} minor {new[i][1]}')
            # Locked id/name/since/sig stay as written; the set field follows the current (checked) rows.
            merged[path] = [list(e[:3]) + list(new[i][3:]) for i, e in enumerate(old) if i < len(new)]
            merged[path] += [list(e) for e in old[len(new):]] + [list(e) for e in new[len(old):]]
        for path in locked:
            if path not in merged:
                merged[path] = locked[path]
        return merged

    def _check_sets(self, where: str, table: str, old: dict, cur: dict) -> None:
        for field, rule in LOCK_SETS[table]:
            was, now = set(old.get(field, [])), set(cur[field])
            if rule == 'grow' and was - now:
                self.err(f'{where} {field} lost {sorted(was - now)} (sets only grow; old bundles use them)')
            if rule == 'shrink' and now - was:
                self.err(f'{where} {field} gained {sorted(now - was)} (old bundles omit them)')

    # ---- engine drift ---------------------------------------------------------------------------------------

    def engine_members(self, alias: str) -> list[str] | None:
        if alias in self.engine_cache:
            return self.engine_cache[alias]
        spec = self.data.get('engine_enums', {}).get(alias)
        members = None
        if not isinstance(spec, str) or '#' not in spec:
            self.err(f'engine_enums: no "path#Enum" entry for {alias!r}')
        else:
            rel, enum = spec.split('#', 1)
            path = self.root / rel
            if not path.is_file():
                self.err(f'engine_enums/{alias}: {rel} missing')
            else:
                members = parse_engine_enum(path.read_text(encoding='utf-8'), enum)
                if not members:
                    self.err(f'engine_enums/{alias}: enum {enum} not found in {rel}')
                    members = None
        self.engine_cache[alias] = members
        return members

    def _check_ref(self, where: str, ref) -> None:
        m = ENGINE_REF.match(ref) if isinstance(ref, str) else None
        if not m:
            self.err(f'{where}: engine name {ref!r} must be Enum.MEMBER')
            return
        members = self.engine_members(m.group(1))
        if members is not None and m.group(2) not in members:
            self.err(f'{where}: engine name {ref} not found (engine renamed or removed it?)')

    def _check_mirror(self, where: str, alias: str, rows: list) -> None:
        members = self.engine_members(alias)
        if members is None:
            return
        engine = {kebab(m): m for m in members}
        active = {r['name'] for r in rows if not r.get('retired', False)}
        retired = {r['name'] for r in rows if r.get('retired', False)}
        for name in sorted(set(engine) - active):
            hint = ' (retired here)' if name in retired else ''
            self.err(f'{where}: engine {alias}.{engine[name]} has no vocab row {name!r}{hint} '
                     f'(engine added or renamed it: append a row)')
        for name in sorted(active - set(engine)):
            self.err(f'{where}: vocab {name!r} has no engine {alias} member (engine renamed or removed it: '
                     f'retire the row)')

    def check_drift(self) -> None:
        for key, _, _ in TABLES:
            t = self.tables[key]
            if 'mirror' in t:
                self._check_mirror(key, t['mirror'], t['rows'])
            for row in t['rows']:
                where = f'{key}/{row["name"]}'
                refs = row.get('engine', [])
                for ref in refs if isinstance(refs, list) else [refs]:
                    self._check_ref(where, ref)
                if 'mirror' in row:
                    self._check_mirror(f'{where}/values', row['mirror'], row.get('values', []))
                for v in row.get('values', []) if key in VALUE_TABLES else []:
                    if 'engine' in v:
                        self._check_ref(f'{where}/{v["name"]}', v['engine'])

    # ---- C3 emission ----------------------------------------------------------------------------------------

    def emit(self) -> str:
        out = Emitter()
        out.line('// GENERATED by tools/gen-fw-vocab.py from framework/bundle/primitives.json. Do not edit:')
        out.line('// change primitives.json, then run `python -I tools/gen-fw-vocab.py` (CI: --check).')
        out.line('// Ids are stable bundle numbering (vocab.lock.json); no engine enum value appears here (D22).')
        out.line('module fw::bundle::vocab;')
        out.line()
        out.line('const ushort FORMAT_MINOR_BUILT = %d;' % self.minor['format'])
        out.line('const ushort ISA_MINOR_BUILT = %d;' % self.minor['isa'])
        out.line()
        out.enum('Table', [t[1] for t in TABLES])
        out.enum('ValueKind', [const_name(k) for k in VALUE_KINDS])
        out.enum('PropKind', [const_name(k) for k in PROP_KINDS])
        out.enum('Degrade', [const_name(k) for k in DEGRADES])
        out.line()
        value_names: list[str] = []
        value_since: list[int] = []
        for key, member, prefix in TABLES:
            rows = self.tables[key]['rows']
            out.line(f'// ---- {key} ({self.versions[key]} minor) ----')
            out.const('uint', f'{prefix}_COUNT', len(rows))
            for r in rows:
                out.const('ushort', f'{prefix}_{const_name(r["name"])}', r['id'])
            out.array('String', f'{prefix}_NAMES', [c3_string(r['name']) for r in rows])
            out.array('char', f'{prefix}_SINCE', [str(r.get('since', 0)) for r in rows])
            out.array('bool', f'{prefix}_RETIRED', [str(r.get('retired', False)).lower() for r in rows])
            order = sorted(range(len(rows)), key=lambda i: rows[i]['name'].encode('utf-8'))
            out.array('ushort', f'{prefix}_SORTED', [str(i) for i in order])
            if key in VALUE_TABLES:
                first, count = [], []
                for r in rows:
                    vs = r.get('values', [])
                    first.append(str(len(value_names)))
                    count.append(str(len(vs)))
                    value_names += [v['name'] for v in vs]
                    value_since += [v.get('since', 0) for v in vs]
                out.array('uint', f'{prefix}_VALUE_FIRST', first)
                out.array('ushort', f'{prefix}_VALUE_COUNT', count)
            self._emit_table_extras(out, key, prefix, rows)
            out.line()
        out.line('// ---- nested value lists (attr enums, style keywords, a11y enums): id = index within the owner list')
        out.const('uint', 'VALUE_POOL_COUNT', len(value_names))
        out.array('String', 'VALUE_NAMES', [c3_string(n) for n in value_names])
        out.array('char', 'VALUE_SINCE', [str(s) for s in value_since])
        out.line()
        self._emit_accessors(out)
        return out.text()

    def _emit_table_extras(self, out, key: str, prefix: str, rows: list) -> None:
        def vk(t: str) -> str:
            return 'ValueKind.' + const_name(t.rstrip('?'))
        if key == 'element':
            roles = self._names('role')
            attrs = self._names('attr')
            events = self._names('event')
            out.array('ushort', 'ELEMENT_ROLE', [str(roles[r['role']]) for r in rows])
            for field, table, ids in (('ATTR', 'attrs', attrs), ('EVENT', 'events', events)):
                first, count, flat, req = [], [], [], []
                for r in rows:
                    first.append(str(len(flat)))
                    count.append(str(len(r[table])))
                    flat += [str(ids[n]) for n in r[table]]
                    req += [str(n in r.get('required', [])).lower() for n in r[table]]
                out.array('ushort', f'ELEMENT_{field}_FIRST', first)
                out.array('ushort', f'ELEMENT_{field}_COUNT', count)
                out.array('ushort', f'ELEMENT_{field}S', flat)
                if field == 'ATTR':
                    out.array('bool', 'ELEMENT_ATTR_REQUIRED', req)
        elif key == 'attr':
            out.array('ValueKind', 'ATTR_TYPE', [vk(r['type']) for r in rows])
        elif key == 'event':
            first, count, names, kinds, opt = [], [], [], [], []
            for r in rows:
                first.append(str(len(names)))
                count.append(str(len(r['args'])))
                names += [c3_string(a[0]) for a in r['args']]
                kinds += [vk(a[1]) for a in r['args']]
                opt += [str(a[1].endswith('?')).lower() for a in r['args']]
            out.array('ushort', 'EVENT_ARG_FIRST', first)
            out.array('ushort', 'EVENT_ARG_COUNT', count)
            out.const('uint', 'EVENT_ARG_TOTAL', len(names))
            out.array('String', 'EVENT_ARG_NAMES', names)
            out.array('ValueKind', 'EVENT_ARG_KIND', kinds)
            out.array('bool', 'EVENT_ARG_OPTIONAL', opt)
        elif key == 'bindable':
            elements = self._names('element')
            out.array('ushort', 'BIND_ELEMENT', [str(elements[r['name'].split('.')[0]]) for r in rows])
            out.array('String', 'BIND_PROP', [c3_string(r['name'].split('.')[1]) for r in rows])
            out.array('ValueKind', 'BIND_TYPE', [vk(r['type']) for r in rows])
        elif key == 'style_prop':
            units = self._names('unit')
            out.array('PropKind', 'PROP_KIND', ['PropKind.' + const_name(r['kind']) for r in rows])
            out.array('uint', 'PROP_UNITS', ['0x%x' % sum(1 << units[u] for u in r['units']) for r in rows])
            out.array('Degrade', 'PROP_DEGRADE', ['Degrade.' + const_name(r['degrade']) for r in rows])
        elif key in ('unit', 'media'):
            out.array('String', f'{prefix}_CSS', [c3_string(r['css']) for r in rows])
        elif key == 'a11y_prop':
            out.array('ValueKind', 'A11Y_TYPE', [vk(r['type']) for r in rows])
        elif key == 'builtin':
            first, count, params = [], [], []
            for r in rows:
                first.append(str(len(params)))
                count.append(str(len(r['params'])))
                params += [vk(p) for p in r['params']]
            out.array('ushort', 'BUILTIN_PARAM_FIRST', first)
            out.array('ushort', 'BUILTIN_PARAM_COUNT', count)
            out.array('ValueKind', 'BUILTIN_PARAMS', params)
            out.array('ValueKind', 'BUILTIN_RESULT', [vk(r['result']) for r in rows])

    def _emit_accessors(self, out) -> None:
        out.line('// ---- per-table accessors (callers check id < count(t); vocab.c3 wraps them) ----')

        def switch(sig: str, expr, doc: str, keys=None) -> None:
            out.line(f'<* {doc} *>')
            out.line(f'fn {sig}')
            out.line('{')
            out.line('\tswitch (t)')
            out.line('\t{')
            for key, member, prefix in TABLES:
                if keys is None or key in keys:
                    out.line(f'\t\tcase {member}: return {expr(key, prefix)};')
            if keys is not None:
                out.line('\t\tdefault: return 0;')
            out.line('\t}')
            out.line('}')
            out.line()
        switch('uint count(Table t)', lambda k, p: f'{p}_COUNT', 'Rows in the table (reader vocab size).')
        switch('String row_name(Table t, uint id)', lambda k, p: f'{p}_NAMES[id]', 'Name of row `id`.')
        switch('char row_since(Table t, uint id)', lambda k, p: f'{p}_SINCE[id]', 'Minor that introduced row `id`.')
        switch('bool row_retired(Table t, uint id)', lambda k, p: f'{p}_RETIRED[id]',
               'Retired rows stay valid in bundles; the compiler stops emitting them.')
        switch('ushort sorted_at(Table t, uint k)', lambda k, p: f'{p}_SORTED[k]', 'k-th row id in name byte order.')
        switch('uint value_first(Table t, uint id)', lambda k, p: f'{p}_VALUE_FIRST[id]',
               'First VALUE_NAMES index of row `id` (0 for tables without values).', VALUE_TABLES)
        switch('uint value_count(Table t, uint id)', lambda k, p: f'{p}_VALUE_COUNT[id]',
               'Nested values of row `id` (0 for tables without values).', VALUE_TABLES)
        out.line('<* Minor kind the table\'s `since` refers to: true = ISA minor, false = format minor. *>')
        out.line('fn bool uses_isa_minor(Table t)')
        out.line('{')
        isa = [m for k, m, _ in TABLES if self.versions[k] == 'isa']
        out.line('\treturn ' + (' || '.join(f't == {m}' for m in isa) if isa else 'false') + ';')
        out.line('}')


class Emitter:
    WIDTH = 118

    def __init__(self):
        self.lines: list[str] = []
        self.names: set[str] = set()

    def declare(self, name: str) -> None:
        if name in self.names:
            raise VocabError(f'generated name {name} declared twice (a row constant collides with a table array; '
                             f'rename the row)')
        self.names.add(name)

    def line(self, s: str = '') -> None:
        self.lines.append(s)

    def const(self, typ: str, name: str, value: int) -> None:
        self.declare(name)
        self.lines.append(f'const {typ} {name} = {value};')

    def enum(self, name: str, members: list[str]) -> None:
        self.wrapped(f'enum {name} : char {{ ', members, ' }')

    def array(self, typ: str, name: str, items: list[str]) -> None:
        if not items:
            raise VocabError(f'internal: empty array {name}')
        self.declare(name)
        self.wrapped(f'const {typ}[*] {name} = {{ ', items, ' };')

    def wrapped(self, head: str, items: list[str], tail: str) -> None:
        one = head + ', '.join(items) + tail
        if len(one) <= self.WIDTH:
            self.lines.append(one)
            return
        self.lines.append(head.rstrip())
        cur = '\t'
        for i, it in enumerate(items):
            piece = it + (',' if i + 1 < len(items) else '')
            if len(cur) > 1 and len(cur) + 1 + len(piece) > self.WIDTH:
                self.lines.append(cur.rstrip())
                cur = '\t'
            cur += ('' if cur == '\t' else ' ') + piece
        self.lines.append(cur.rstrip())
        self.lines.append(tail.strip())

    def text(self) -> str:
        return '\n'.join(self.lines) + '\n'


def dump_lock(lock_tables: dict, frozen: dict, versions: dict) -> str:
    out = ['{', f'  "about": {json.dumps(LOCK_ABOUT)},',
           f'  "frozen": {json.dumps({"format": frozen.get("format", []), "isa": frozen.get("isa", [])})},',
           f'  "versions": {json.dumps(versions)},',
           '  "tables": {']
    paths = list(lock_tables)
    for pi, path in enumerate(paths):
        entries = lock_tables[path]
        out.append(f'    {json.dumps(path)}: [')
        for i, e in enumerate(entries):
            out.append('      ' + json.dumps(e) + (',' if i + 1 < len(entries) else ''))
        out.append('    ]' + (',' if pi + 1 < len(paths) else ''))
    out += ['  }', '}']
    return '\n'.join(out) + '\n'


def check_lock_shape(lock) -> None:
    """Reject a malformed lock with a VocabError (never a traceback)."""
    def bad(msg: str):
        raise VocabError(f'{LOCK}: {msg}')
    if not isinstance(lock, dict):
        bad('top level must be an object')
    tables = lock.get('tables')
    if not isinstance(tables, dict):
        bad('"tables" object missing')
    frozen = lock.get('frozen', {})
    if not isinstance(frozen, dict) or any(k not in ('format', 'isa') or not isinstance(m, list)
                                           or any(not isinstance(x, int) or isinstance(x, bool) for x in m)
                                           for k, m in frozen.items()):
        bad('"frozen" must map format/isa to lists of ints')
    versions = lock.get('versions', {})
    if not isinstance(versions, dict) or any(m not in ('format', 'isa') for m in versions.values()):
        bad('"versions" must map table names to "format" or "isa"')
    for path, entries in tables.items():
        if not isinstance(entries, list):
            bad(f'{path}: must be a list of entries')
        for i, e in enumerate(entries):
            ok = (isinstance(e, list) and len(e) in (3, 4) and isinstance(e[0], str)
                  and isinstance(e[1], int) and not isinstance(e[1], bool) and isinstance(e[2], str))
            if ok and len(e) == 4:
                ok = isinstance(e[3], dict) and all(
                    isinstance(x, list) and all(isinstance(n, str) for n in x) for x in e[3].values())
            if not ok:
                bad(f'{path}[{i}]: entry must be [name, since, signature, {{sets}}?], got {e!r}')


def run(root: Path, check: bool) -> tuple[int, list[str]]:
    msgs: list[str] = []
    try:
        v = Vocab(root)
        v.validate()
        lock = {}
        if not v.errors:
            lock_path = root / LOCK
            if lock_path.is_file():
                lock = v._load_json(LOCK)
                check_lock_shape(lock)
            elif check:
                v.err(f'{LOCK}: missing (run the generator once to create it)')
            merged = v.check_lock(lock)
            v.check_drift()
    except VocabError as e:
        return 1, [f'gen-fw-vocab: error: {e}']
    if v.errors:
        return 1, [f'gen-fw-vocab: error: {e}' for e in v.errors]
    versions = dict(lock.get('versions', {}))
    versions.update(v.versions)
    lock_text = dump_lock(merged, lock.get('frozen', {}), versions)
    gen_text = v.emit()
    lock_file = root / LOCK
    out_file = root / OUTPUT
    old_lock = lock_file.read_text(encoding='utf-8') if lock_file.is_file() else None
    old_gen = out_file.read_text(encoding='utf-8') if out_file.is_file() else None
    if check:
        stale = []
        if old_lock != lock_text:
            stale.append(f'{LOCK} lacks new rows (or is not in canonical form)')
        if old_gen != gen_text:
            stale.append(f'{OUTPUT} is stale')
        if stale:
            return 1, [f'gen-fw-vocab: error: {s}; run python -I tools/gen-fw-vocab.py' for s in stale]
        return 0, ['gen-fw-vocab: vocab up to date']
    if old_lock != lock_text:
        lock_file.write_text(lock_text, encoding='utf-8', newline='\n')
        msgs.append(f'gen-fw-vocab: wrote {LOCK}')
    if old_gen != gen_text:
        out_file.write_text(gen_text, encoding='utf-8', newline='\n')
        msgs.append(f'gen-fw-vocab: wrote {OUTPUT}')
    msgs.append('gen-fw-vocab: ok')
    return 0, msgs


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[1])
    ap.add_argument('--check', action='store_true')
    args = ap.parse_args(argv)
    code, msgs = run(args.root.resolve(), args.check)
    for m in msgs:
        print(m, file=sys.stderr if code else sys.stdout)
    return code


if __name__ == '__main__':
    sys.exit(main())

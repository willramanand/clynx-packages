#!/usr/bin/env python3
"""Layer-boundary check: engine / framework / host (docs/architecture/two-track-plan.md §E-L).

Stdlib only; run as `python -I tools/check-layers.py [--root DIR] [--self-test]`.
Output: `path:line Rn message`, sorted; exit 1 on any violation (config errors use id CFG).

C3 facts this relies on (c3c 0.8.5 MANUAL.md): imports are recursive unless `@norecurse`; an import list
may carry per-item attributes (`import a @norecurse, b;`); `import m @public` unlocks `@private`;
`/* */` nests, `<* *>` (doc contract) does not; raw strings use backticks with doubled backtick escape;
a file without a `module` declaration belongs to an implicit module named after its stem.
"""
from __future__ import annotations

import argparse
import bisect
import json
import os
import posixpath
import re
import sys
import time
from pathlib import Path

ALLOWLIST = 'config/engine-public-modules.json'
TARGETS = 'config/targets.json'
FRAMEWORK_TARGETS = 'frameworkTargets'   # R9: framework-only build targets; may list framework paths only
FRAMEWORK_TARGET_NAMES = ('output',)  # R9: frameworkTargets keys whose values are names, not paths
FIXTURES = 'tests/tools/layers'
C3_EXT = ('.c3', '.c3i')
C_EXT = ('.c', '.h', '.cc', '.cpp', '.hpp', '.cxx', '.hxx', '.inl')
OPEN_PREFIXES = ('std', 'stdx')
FRAMEWORK_ROOT = 'fw'
NEVER_PUBLIC_ROOTS = ('testing', 'kit', 'wgpu', 'gpu')
NEVER_PUBLIC_PARTS = ('raw', 'backend')
FOREIGN_NAMES = re.compile(r'^(ptah_|gpui_c3_|wgpu)', re.IGNORECASE)

# Recursion handling for imports (R4). The mutation check flips this to prove the r4 fixture guards it.
RECURSIVE_IMPORTS = True


class Lexed:
    """Source with comments/strings blanked (newlines kept) plus string literals and line lookup."""

    def __init__(self, text: str, clean: str, strings: list[tuple[int, str]]):
        self.clean = clean
        self.strings = strings  # (offset, contents)
        self._nl = [i for i, ch in enumerate(text) if ch == '\n']

    def line(self, offset: int) -> int:
        return bisect.bisect_right(self._nl, offset - 1) + 1


_SPECIAL_C3 = re.compile(r'/[/*]|<\*|["\'`]')
_SPECIAL_C = re.compile(r'/[/*]|["\']')


class LexError(Exception):
    def __init__(self, offset: int, message: str):
        super().__init__(message)
        self.offset = offset


def _decl_start(out: list[str], s: int) -> bool:
    """True when only whitespace (or blanked comments) separate s from SOF, `;`, `{` or `}`."""
    k = s - 1
    while k >= 0 and out[k].isspace():
        k -= 1
    return k < 0 or out[k] in ';{}'


def lex(text: str, nested: bool = True) -> Lexed:
    """Blank comments, strings, raw strings and char literals. `nested` = C3 rules, else C rules.

    Fails closed: an unterminated block comment, doc contract or raw string raises LexError."""
    out = list(text)
    strings: list[tuple[int, str]] = []
    n = len(text)

    def blank(a: int, b: int) -> None:
        for k in range(a, min(b, n)):
            if out[k] != '\n':
                out[k] = ' '

    i = 0
    if text.startswith('﻿'):  # UTF-8 BOM: blank in place so offsets/lines stay aligned
        out[0] = ' '
        i = 1
    if nested and text.startswith('#!', i):
        end = text.find('\n')
        end = n if end < 0 else end
        blank(0, end)
        i = end
    special = _SPECIAL_C3 if nested else _SPECIAL_C
    while True:
        m = special.search(text, i)
        if not m:
            break
        s = m.start()
        tok = m.group()
        if tok == '//':
            end = text.find('\n', s)
            end = n if end < 0 else end
            blank(s, end)
            i = end
        elif tok == '/*':
            if nested:
                depth, j = 1, s + 2
                while depth and j < n:
                    if text.startswith('/*', j):
                        depth += 1
                        j += 2
                    elif text.startswith('*/', j):
                        depth -= 1
                        j += 2
                    else:
                        j += 1
                if depth:
                    raise LexError(s, 'unterminated /* comment')
                end = j
            else:
                end = text.find('*/', s + 2)
                if end < 0:
                    raise LexError(s, 'unterminated /* comment')
                end += 2
            blank(s, end)
            i = end
        elif tok == '<*':
            # Doc contracts open only where a declaration may start; `[<*>]` (inferred vector length)
            # and `a <*p` are operators, not contracts.
            if text.startswith('<*>', s) or not _decl_start(out, s):
                i = s + 2
                continue
            end = text.find('*>', s + 2)
            if end < 0:
                raise LexError(s, 'unterminated <* doc contract')
            end += 2
            blank(s, end)
            i = end
        elif tok == '`':
            j = s + 1
            while j < n:
                if text[j] == '`':
                    if j + 1 < n and text[j + 1] == '`':
                        j += 2
                        continue
                    break
                j += 1
            if j >= n:
                raise LexError(s, 'unterminated raw string')
            strings.append((s, text[s + 1:j].replace('``', '`')))
            blank(s, j + 1)
            i = j + 1
        else:  # " or '
            j = s + 1
            while j < n and text[j] != tok and text[j] != '\n':
                j += 2 if text[j] == '\\' else 1
            if tok == '"':
                strings.append((s, _unescape(text[s + 1:j])))
            blank(s, j + 1)
            i = j + 1
    return Lexed(text, ''.join(out), strings)


def _unescape(raw: str) -> str:
    return re.sub(r'\\(.)', lambda m: {'n': '\n', 't': '\t'}.get(m.group(1), m.group(1)), raw)


_TOKEN = re.compile(r'[@$#]{0,2}[A-Za-z_][A-Za-z0-9_]*|::|\S')


def tokens(lexed: Lexed) -> list[tuple[str, int]]:
    return [(m.group(), m.start()) for m in _TOKEN.finditer(lexed.clean)]


def _word(tok: str) -> bool:
    return tok[0].isalpha() or tok[0] == '_'


def read_path(toks: list[tuple[str, int]], i: int) -> tuple[list[str], int]:
    """Read `a::b::c` starting at i; returns (parts, next index)."""
    parts: list[str] = []
    if i < len(toks) and _word(toks[i][0]):
        parts.append(toks[i][0])
        i += 1
        while i + 1 < len(toks) and toks[i][0] == '::' and toks[i + 1][0][0] not in '{(<':
            parts.append(toks[i + 1][0])
            i += 2
    return parts, i


class C3File:
    def __init__(self, rel: str, text: str):
        self.rel = rel
        self.lexed = lex(text)
        self.toks = tokens(self.lexed)
        self.modules: list[tuple[str, int]] = []           # (module, offset)
        self.imports: list[tuple[str, set[str], int]] = []  # (module, attrs, offset)
        self.paths: list[tuple[list[str], int]] = []       # qualified paths outside decls
        self._parse()

    def _parse(self) -> None:
        toks, i, n = self.toks, 0, len(self.toks)
        while i < n:
            tok, off = toks[i]
            if tok == 'module' and (i == 0 or toks[i - 1][0] in (';', '}')):
                parts, j = read_path(toks, i + 1)
                if parts:
                    self.modules.append(('::'.join(parts), off))
                while j < n and toks[j][0] != ';':
                    j += 1
                i = j + 1
                continue
            if tok == 'import' and (i == 0 or toks[i - 1][0] in (';', '}', '{')):
                j = i + 1
                while j < n and toks[j][0] != ';':
                    parts, j = read_path(toks, j)
                    attrs: set[str] = set()
                    while j < n and toks[j][0].startswith('@'):
                        attrs.add(toks[j][0])
                        j += 1
                    if parts:
                        self.imports.append(('::'.join(parts), attrs, toks[i][1]))
                    if j < n and toks[j][0] == ',':
                        j += 1
                    elif j < n and toks[j][0] != ';':
                        j += 1
                i = j + 1
                continue
            if _word(tok) and i + 1 < n and toks[i + 1][0] == '::' and (i == 0 or toks[i - 1][0] != '::'):
                parts, j = read_path(toks, i)
                if len(parts) >= 2:
                    self.paths.append((parts, off))
                i = j
                continue
            i += 1

    def implicit_module(self) -> str:
        stem = Path(self.rel).stem.lower()
        return re.sub(r'[^a-z0-9_]', '_', stem)

    def line(self, off: int) -> int:
        return self.lexed.line(off)


def layer_of(rel: str) -> str | None:
    if rel.startswith(FIXTURES + '/'):
        return None
    if rel.startswith('framework/') or rel.startswith('tests/framework/'):
        return 'framework'
    top = rel.split('/', 1)[0]
    if top in ('src', 'native', 'tests', 'examples'):
        return 'engine'
    if top in ('bindings', 'apps'):
        return 'host'
    return None


def walk(root: Path):
    for top in ('src', 'native', 'tests', 'examples', 'framework', 'bindings', 'apps'):
        base = root / top
        if not base.is_dir():
            continue
        for dirpath, dirnames, filenames in os.walk(base):
            rel_dir = Path(dirpath).relative_to(root).as_posix()
            if rel_dir == FIXTURES or rel_dir.startswith(FIXTURES + '/'):
                dirnames[:] = []
                continue
            dirnames.sort()
            for name in sorted(filenames):
                yield f'{rel_dir}/{name}'


def is_under(module: str, root: str) -> bool:
    return module == root or module.startswith(root + '::')


class Checker:
    def __init__(self, root: Path):
        self.root = root
        self.out: list[tuple[str, int, str, str]] = []

    def report(self, rel: str, line: int, rule: str, msg: str) -> None:
        self.out.append((rel, line, rule, msg))

    def load_allowlist(self, engine: set[str]) -> set[str]:
        path = self.root / ALLOWLIST
        if not path.is_file():
            self.report(ALLOWLIST, 1, 'CFG', 'allowlist missing')
            return set()
        try:
            text = path.read_text(encoding='utf-8-sig')
            data = json.loads(text)
        except (OSError, ValueError) as e:
            self.report(ALLOWLIST, getattr(e, 'lineno', 1), 'CFG', f'unreadable allowlist: {e}')
            return set()
        lines = text.splitlines()
        cursor = 0

        def entry_line(name: object) -> int:
            # Line of this entry's "module" key; entries match in order so duplicates get their own line.
            nonlocal cursor
            want = re.compile(r'"module"\s*:\s*' + re.escape(json.dumps(name))) if isinstance(name, str) \
                else re.compile(r'\{')
            for k in range(cursor, len(lines)):
                if want.search(lines[k]):
                    cursor = k + 1
                    return k + 1
            return 1
        if not isinstance(data, dict) or data.get('version') != 1 or not isinstance(data.get('modules'), list) \
                or set(data) - {'version', 'modules', 'note'}:
            self.report(ALLOWLIST, 1, 'CFG', 'expected {"version":1,"modules":[...]} (optional "note")')
            return set()
        allowed: set[str] = set()
        for entry in data['modules']:
            name = entry.get('module') if isinstance(entry, dict) else None
            line = entry_line(name)
            if not isinstance(name, str) or set(entry) - {'module', 'note'}:
                self.report(ALLOWLIST, line, 'CFG', f'bad entry {entry!r}: need {{"module":..,"note":..}}')
                continue
            parts = name.split('::')
            if any(is_under(name, r) for r in NEVER_PUBLIC_ROOTS) or is_under(name, 'platform::windows') \
                    or any(p in NEVER_PUBLIC_PARTS for p in parts):
                self.report(ALLOWLIST, line, 'CFG', f'{name} may never be public')
            elif name not in engine:
                self.report(ALLOWLIST, line, 'CFG', f'{name} is not an engine module under src/')
            elif name in allowed:
                self.report(ALLOWLIST, line, 'CFG', f'{name} listed twice')
            else:
                allowed.add(name)
        return allowed

    def lex_error(self, rel: str, text: str, e: LexError) -> None:
        # Fail closed: a file the lexer cannot read fully is a violation, never silently skipped.
        self.report(rel, text.count('\n', 0, e.offset) + 1, 'LEX', f'{e}; file not checked')

    def run(self) -> list[str]:
        files: dict[str, list] = {'engine': [], 'framework': [], 'host': []}
        engine_modules: set[str] = set()
        for rel in walk(self.root):
            layer = layer_of(rel)
            if layer is None:
                continue
            if rel.endswith(C3_EXT):
                text = (self.root / rel).read_text(encoding='utf-8', errors='replace')
                try:
                    f = C3File(rel, text)
                except LexError as e:
                    self.lex_error(rel, text, e)
                    continue
                files[layer].append(f)
                if rel.startswith('src/'):
                    engine_modules.update(m for m, _ in f.modules)
            elif layer == 'host' and rel.endswith(C_EXT):
                files['host'].append(rel)
        engine_roots = {m.split('::', 1)[0] for m in engine_modules}
        allowed = self.load_allowlist(engine_modules)

        for f in files['engine']:
            self.check_engine(f)
        for f in files['framework']:
            self.check_framework(f, engine_modules, engine_roots, allowed)
        for f in files['host']:
            if isinstance(f, C3File):
                self.check_host_c3(f, engine_roots)
            else:
                self.check_host_c(f)
        self.check_targets()
        return [f'{p}:{ln} {r} {m}' for p, ln, r, m in sorted(set(self.out))]

    # R2
    def check_engine(self, f: C3File) -> None:
        for mod, off in f.modules:
            if is_under(mod, FRAMEWORK_ROOT):
                self.report(f.rel, f.line(off), 'R2', f'engine declares framework module {mod}')
        for mod, _, off in f.imports:
            if is_under(mod, FRAMEWORK_ROOT):
                self.report(f.rel, f.line(off), 'R2', f'engine imports framework module {mod}')
        for parts, off in f.paths:
            if parts[0] == FRAMEWORK_ROOT:
                self.report(f.rel, f.line(off), 'R2', f'engine references {"::".join(parts)}')

    # R1 R3 R4 R5 R6 R7
    def check_framework(self, f: C3File, engine: set[str], roots: set[str], allowed: set[str]) -> None:
        if not f.modules:
            self.report(f.rel, 1, 'R1', f'no module declaration (implicit module {f.implicit_module()}); '
                                        f'declare under {FRAMEWORK_ROOT}::')
        for mod, off in f.modules:
            if not is_under(mod, FRAMEWORK_ROOT):
                self.report(f.rel, f.line(off), 'R1', f'framework declares {mod} outside {FRAMEWORK_ROOT}::')
        for mod, attrs, off in f.imports:
            root = mod.split('::', 1)[0]
            if root not in roots or root in OPEN_PREFIXES or root == FRAMEWORK_ROOT:
                continue
            line = f.line(off)
            if '@public' in attrs:
                self.report(f.rel, line, 'R3', f'@public import of engine module {mod}')
            effective = set()
            if RECURSIVE_IMPORTS and '@norecurse' not in attrs:
                effective = {m for m in engine if m.startswith(mod + '::')}
            if mod in engine or not effective:
                effective.add(mod)  # unknown engine-rooted module: never public
            for m in sorted(effective):
                if m not in allowed:
                    via = '' if m == mod else f' (recursive via import {mod})'
                    self.report(f.rel, line, 'R4', f'engine module {m} not in {ALLOWLIST}{via}')
        for parts, off in f.paths:
            if parts[0] in OPEN_PREFIXES or parts[0] == FRAMEWORK_ROOT or parts[0] not in roots:
                continue
            prefix = None
            for k in range(len(parts) - 1, 0, -1):
                cand = '::'.join(parts[:k])
                if cand in engine:
                    prefix = cand
                    break
            if prefix is not None and prefix not in allowed:
                self.report(f.rel, f.line(off), 'R5', f'{"::".join(parts)} uses non-public engine module {prefix}')
        self.check_foreign_names(f)
        self.check_compile_time_paths(f)

    def check_foreign_names(self, f: C3File) -> None:
        toks = f.toks
        strings = dict(f.lexed.strings)
        for i, (tok, off) in enumerate(toks):
            if tok == 'extern':
                j = i + 1
                while j < len(toks) and toks[j][0] not in ('(', ';', '{'):
                    j += 1
                if j < len(toks) and toks[j][0] == '(' and _word(toks[j - 1][0]) \
                        and FOREIGN_NAMES.match(toks[j - 1][0]):
                    self.report(f.rel, f.line(off), 'R6', f'extern declaration of engine/wgpu symbol {toks[j - 1][0]}')
            elif tok in ('@cname', '@extern', '@export') and i + 1 < len(toks) and toks[i + 1][0] == '(':
                name = strings.get(_string_at(f, toks[i + 1][1]))
                if name is not None and FOREIGN_NAMES.match(name):
                    self.report(f.rel, f.line(off), 'R6', f'{tok}("{name}") names an engine/wgpu symbol')

    def check_compile_time_paths(self, f: C3File) -> None:
        strings = dict(f.lexed.strings)
        for i, (tok, off) in enumerate(f.toks):
            if tok == '$exec':
                # Runs arbitrary commands with arbitrary args at compile time: banned outright in framework.
                self.report(f.rel, f.line(off), 'R7', '$exec is not allowed in framework code')
                continue
            if tok not in ('$include', '$embed'):
                continue
            line = f.line(off)
            start = _string_at(f, f.toks[i + 1][1]) if i + 1 < len(f.toks) and f.toks[i + 1][0] == '(' else None
            if start is None:
                self.report(f.rel, line, 'R7', f'{tok} needs a literal path inside framework/')
                continue
            if not _stays_in_framework(f.rel, strings[start]):
                self.report(f.rel, line, 'R7', f'{tok}("{strings[start]}") reaches outside framework/')

    # R8
    def check_host_c3(self, f: C3File, roots: set[str]) -> None:
        for mod, _, off in f.imports:
            root = mod.split('::', 1)[0]
            if root in roots or root == FRAMEWORK_ROOT:
                self.report(f.rel, f.line(off), 'R8', f'host imports engine/framework module {mod}')
        for mod, off in f.modules:
            root = mod.split('::', 1)[0]
            if root in roots or root == FRAMEWORK_ROOT:
                self.report(f.rel, f.line(off), 'R8', f'host declares {mod} inside an engine/framework root')
        for parts, off in f.paths:
            if parts[0] in roots or parts[0] == FRAMEWORK_ROOT:
                self.report(f.rel, f.line(off), 'R8', f'host references {"::".join(parts)}')

    def check_host_c(self, rel: str) -> None:
        text = (self.root / rel).read_text(encoding='utf-8', errors='replace')
        try:
            lexed = lex(text, nested=False)
        except LexError as e:
            self.lex_error(rel, text, e)
            return
        strings = dict(lexed.strings)
        for m in re.finditer(r'^[ \t]*#[ \t]*include', lexed.clean, re.MULTILINE):
            pos = m.end()
            while pos < len(text) and text[pos] in ' \t':  # skip in raw text: the quote is blank in clean
                pos += 1
            if pos < len(text) and text[pos] == '"' and pos in strings:  # quoted: blanked in clean
                name = strings[pos]
            else:
                angle = re.match(r'<([^>\n]*)>', lexed.clean[pos:])
                if not angle:
                    continue
                name = angle.group(1).strip()
            norm = name.replace('\\', '/')
            first = norm.split('/', 1)[0]
            # Build systems may add engine/framework dirs to the include path: resolve against each.
            bases = (self.root / Path(rel).parent, self.root / 'src', self.root / 'native', self.root / 'framework')
            hits = [b / norm for b in bases if (b / norm).is_file()]
            bad = '..' in norm.split('/') or first in ('src', 'native', 'framework', 'tests', 'third_party') \
                or any(not _inside(h, self.root / 'include/ptah') for h in hits)
            if bad:
                self.report(rel, lexed.line(m.start()), 'R8', f'host includes {name}; only include/ptah/*.h')

    # R9
    def check_targets(self) -> None:
        path = self.root / TARGETS
        if not path.is_file():
            return
        text = path.read_text(encoding='utf-8')
        try:
            data = json.loads(text)
        except ValueError as e:
            self.report(TARGETS, 1, 'CFG', f'unreadable targets: {e}')
            return
        lines = text.splitlines()

        def strings(node):
            if isinstance(node, dict):
                for v in node.values():
                    yield from strings(v)
            elif isinstance(node, list):
                for v in node:
                    yield from strings(v)
            elif isinstance(node, str):
                yield node

        def report(node: str, msg: str) -> None:
            line = next((k + 1 for k, l in enumerate(lines) if json.dumps(node) in l), 1)
            self.report(TARGETS, line, 'R9', f'{msg}: {node}')

        def split(node: str) -> tuple[str, list[str]]:
            norm = node.replace('\\', '/')
            return norm, [p for p in norm.split('/') if p not in ('', '.')]

        def common(norm: str, parts: list[str]) -> str | None:
            if parts[:3] == ['tests', 'tools', 'layers']:
                return 'lists layer-check fixture path'
            if norm.strip() in ('.', './') or parts == ['tests']:
                return 'lists a directory containing framework code'
            if any(c in norm for c in '*?['):
                return 'uses a glob (may match framework code)'
            return None

        # `frameworkTargets` builds framework code only: it may list framework paths, never engine paths.
        framework = data.pop(FRAMEWORK_TARGETS, None) if isinstance(data, dict) else None
        for node in strings(data):
            norm, parts = split(node)
            if parts[:1] == ['framework'] or parts[:2] == ['tests', 'framework']:
                report(node, 'engine target lists framework path')
            elif why := common(norm, parts):
                report(node, f'engine target {why}')
        # Every string is a path except FRAMEWORK_TARGET_NAMES values (build output names).
        def framework_paths(node):
            if isinstance(node, dict):
                for k, v in node.items():
                    if k not in FRAMEWORK_TARGET_NAMES:
                        yield from framework_paths(v)
            elif isinstance(node, list):
                for v in node:
                    yield from framework_paths(v)
            elif isinstance(node, str):
                yield node

        for node in framework_paths(framework):
            norm, parts = split(node)
            inside = parts[:1] == ['framework'] or parts[:2] == ['tests', 'framework']
            if why := common(norm, parts):
                report(node, f'framework target {why}')
            elif not inside or '..' in parts or norm.startswith('/') or ':' in norm:
                report(node, 'framework target lists a path outside framework/ and tests/framework/')


def _string_at(f: C3File, paren_off: int) -> int | None:
    """Offset of a string literal immediately after the `(` at paren_off, else None."""
    clean = f.lexed.clean
    for off, _ in f.lexed.strings:
        if off > paren_off and not clean[paren_off + 1:off].strip():
            return off
        if off > paren_off:
            return None
    return None


FRAMEWORK_DIRS = ('framework', 'tests/framework')


def _in_framework_dir(rel: str) -> bool:
    return any(rel == d or rel.startswith(d + '/') for d in FRAMEWORK_DIRS)


def _stays_in_framework(file_rel: str, p: str) -> bool:
    """Allow test: the path must land inside a framework dir resolved against the file's directory
    AND against the repo root (the compiler's base directory is not specified in MANUAL.md)."""
    norm = p.replace('\\', '/')
    if not norm or norm.startswith('/') or re.match(r'^[A-Za-z]:', norm):
        return False
    from_file = posixpath.normpath(posixpath.join(posixpath.dirname(file_rel), norm))
    from_root = posixpath.normpath(norm)
    return all(not r.startswith('..') and _in_framework_dir(r) for r in (from_file, from_root))


def _inside(path: Path, base: Path) -> bool:
    try:
        path.resolve().relative_to(base.resolve())
        return True
    except ValueError:
        return False


def self_test(script_root: Path) -> int:
    base = script_root / FIXTURES
    failures = 0
    for fixture in sorted(p for p in base.iterdir() if p.is_dir()):
        lines = Checker(fixture).run()
        got = {ln.split(' ', 2)[1] for ln in lines}
        want = set() if fixture.name == 'ok' else {fixture.name.upper()}
        ok = got == want
        failures += not ok
        print(f'{"PASS" if ok else "FAIL"} {fixture.name}: want {sorted(want)} got {sorted(got)}')
        if not ok:
            for ln in lines:
                print('  ' + ln)
    print(f'self-test: {failures} failure(s)')
    return 1 if failures else 0


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split('\n', 1)[0])
    script_root = Path(__file__).resolve().parent.parent
    ap.add_argument('--root', type=Path, default=script_root)
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('--time', action='store_true', help='print scan time to stderr')
    args = ap.parse_args(argv)
    if args.self_test:
        return self_test(script_root)
    t0 = time.perf_counter()
    lines = Checker(args.root.resolve()).run()
    for ln in lines:
        print(ln)
    if args.time:
        print(f'check-layers: {time.perf_counter() - t0:.2f}s', file=sys.stderr)
    return 1 if lines else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

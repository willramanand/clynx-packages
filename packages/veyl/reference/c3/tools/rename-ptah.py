#!/usr/bin/env python3
"""E-R rename gpui_c3 -> ptah.

Spec: docs/architecture/two-track-plan.md "E-R rename" + C11; docs/architecture/single-dll.md KD9.
stdlib only. Run with `python -I rename.py --root <repo> [--apply | --check]`.

  (default)  dry run: per-rule counts, per-file hits, planned path renames, simulated residual.
  --apply    rewrite files in place. Only matched spans change: CRLF / LF / mixed endings and a
             UTF-8 BOM are byte-preserved. Re-sorts renamed Cargo.lock roots (cargo --locked
             compares lock text), adds the PROVENANCE former-name note, then `git mv` path renames.
  --check    residual grep (two-track-plan E-R check + KD9 prefixes); exit 1 on any hit outside
             the kept list.
"""
import argparse
import fnmatch
import os
import re
import subprocess
import sys
from pathlib import Path

# Open call: the counter example executable `gpui-c3.exe`. Default `ptah-counter` keeps the
# basename (.pdb/.lib/.exp) apart from the planned `ptah.dll` (C13, single-dll.md). Overrule: 'ptah'.
COUNTER_EXE = 'ptah-counter'

# ---------------------------------------------------------------- kept list (C11)
SKIP_DIRS = {'.git', '.local', 'build'}
KEEP_PATHS = (
    'third_party/stdx/*',                   # C11: vendored stdx
    'native/accessibility/vendor/*',        # C11: accesskit `gpui-c3 local patch` markers, test modules
    'docs/reviews/*',                       # C11: historical reviews
    'docs/validation*.md',                  # C11: historical validation records / ledger history
    'docs/*-results.json',                  # historical evidence (recorded old build output paths)
    'docs/architecture/two-track-plan.md',  # E-R spec itself + old-name audit
    'docs/architecture/single-dll.md',      # KD9 + review notes naming the old prefixes
    'tools/fixtures/fonts.py',              # generator of the binary test fonts (name table text)
    'docs/reference/*',                     # byte-exact hashed snapshots (-text)
    'tools/rename-ptah.py',                 # this script names the old prefixes
)
KEEP_LINES = (  # (path glob, line regex): history lines inside otherwise renamed files
    ('SPEC.md', r'^B\d+\|'),
    ('ROADMAP.md', r'E-R rename gpui_c3'),
    ('AGENTS.md', r'renamed from gpui-c3'),
    ('README.md', r'Formerly `gpui-c3`'),
    ('docs/architecture/framework-abi.md', r'was `ui_`'),
    ('docs/architecture/engine-abi.md', r'`gpui_c3_ui\.dll` \u2192 `ptah\.dll`'),
)
BINARY_FONT_FAMILIES = ('TestFont', 'BearingFont', 'ColorFont', 'FeatureFont', 'LigatureFont',
                        'MetricFont', 'OnlyA', 'OnlyB')  # name IDs 1/16 of tests/data/fonts/*.ttf
VENDOR_TEST_MODULES = r'gpui_c3_(?:foreign_range|consumer_guard|bounded_wide)_tests'


def keep_tokens(rename_synthetic_fonts):
    if rename_synthetic_fonts:
        fonts = r'GPUI-C3-(?:%s)(?![A-Za-z0-9])' % '|'.join(BINARY_FONT_FAMILIES)
    else:  # default: whole test-font namespace (C11 lists synthetic -SystemProbe too)
        fonts = r'GPUI-C3-[A-Za-z0-9][A-Za-z0-9-]*'
    return re.compile('|'.join((VENDOR_TEST_MODULES, fonts, r'GPUIC3[A-Za-z0-9]+')))


# ---------------------------------------------------------------- ordered rules
def rules(rename_synthetic_fonts):
    r = [
        # id, regex, replacement, path globs (None = every non-kept file)
        ('fixture-abs-path', r'C:/repos/gpui-c3/(?=tests/data/)', '',
         ('tests/platform/windows/dpi_density.c3',)),
        ('doc-repo-root', r'--root C:/repos/gpui-c3(?![\w-])', '--root .', ('docs/api-source-cache.md',)),
        ('fake-exe-path', r'C:/gpui-c3/', 'C:/ptah/', ('tests/support/desktop_services.c3',)),
        ('layers-foreign-dedupe', r'ptah_\|gpui_c3_\|', 'ptah_|', ('tools/check-layers.py',)),
        ('exe-prototype', r'gpui-c3-prototype', 'ptah-prototype', None),
        ('exe-checks', r'gpui-c3-checks', 'ptah-checks', None),
        ('exe-counter', r'gpui-c3(?=\.exe\b|"|\s\[)', COUNTER_EXE, None),
        ('cargo-package', r'gpui-c3-(image|layout|path|svg|text)\b', r'ptah-\1', None),
        ('crate-dll-lib', r'gpui_c3_(image|layout|path|svg|text|accessibility)\b', r'ptah_\1', None),
        ('exports', r'gpui_c3_(?=[a-z])', 'ptah_', None),
        ('env-include-guard', r'GPUI_C3_(?=[A-Z])', 'PTAH_', None),
        ('win32-names', r'GpuiC3(?=[A-Z.])', 'Ptah', None),
        ('uia-property', r'GPUI\.C3\.', 'Ptah.', None),
        ('title', r'GPUI C3', 'Ptah', None),
        ('provider-title', r'GPUI-C3(?= )', 'Ptah', None),
        ('kd9-path', r'\bgpui_path_', 'ptah_path_', None),
        ('kd9-text', r'\bgpui_text_', 'ptah_text_', None),
        ('kd9-taffy-probe', r'\bgpui_taffy_probe_', 'ptah_layout_probe_', None),
        ('kd9-a11y', r'\bgc_a11y_', 'ptah_accessibility_', None),
        ('kd9-d3d12', r'\bgpui_windows_d3d12_instance\b', 'ptah_windows_d3d12_instance', None),
        ('lower-name', r'\bgpui-c3\b', 'ptah', None),
    ]
    if rename_synthetic_fonts:
        r.append(('synthetic-font', r'GPUI-C3-(?=[A-Za-z])', 'Ptah-', None))
    return [(i, re.compile(p), s, g) for i, p, s, g in r]


CHECK = re.compile(r'gpui[-_. ]?c3|GpuiC3|gpui_(?:path|text|taffy_probe)_|gc_a11y_|gpui_windows_d3d12',
                   re.IGNORECASE)
NUL = chr(0)
MASK = re.compile(NUL + r'(\d+)' + NUL)


def matches(path, globs):
    return any(fnmatch.fnmatchcase(path, g) for g in globs)


def kept_path(path):
    return matches(path, KEEP_PATHS)


def line_kept(path, line):
    return any(fnmatch.fnmatchcase(path, g) and re.search(p, line) for g, p in KEEP_LINES)


def list_files(root):
    if (root / '.git').exists():
        out = subprocess.run(['git', '-C', str(root), 'ls-files', '-z'], check=True,
                             capture_output=True).stdout.decode('utf-8')
        return sorted(p for p in out.split(NUL) if p and p.split('/')[0] not in SKIP_DIRS)
    files = []
    for dirpath, dirs, names in os.walk(root):
        rel = Path(dirpath).relative_to(root).as_posix()
        dirs[:] = [d for d in dirs if not (rel == '.' and d in SKIP_DIRS)
                   and not Path(dirpath, d).is_junction() and not Path(dirpath, d).is_symlink()]
        for n in names:
            files.append(n if rel == '.' else f'{rel}/{n}')
    return sorted(files)


def read_text(root, path):
    """Return (text, None) or (None, reason). Text keeps BOM + every line ending verbatim."""
    full = root / path
    if not full.is_file():
        return None, 'missing'
    data = full.read_bytes()
    if bytes(1) in data[:8000]:
        return None, 'binary'
    try:
        return data.decode('utf-8'), None
    except UnicodeDecodeError:
        return None, 'non-utf8'


def mask(line, tokens):
    saved = []

    def put(m):
        saved.append(m.group(0))
        return NUL + str(len(saved) - 1) + NUL
    return tokens.sub(put, line), saved


def unmask(line, saved):
    return MASK.sub(lambda m: saved[int(m.group(1))], line)


def rewrite(path, text, rule_list, tokens, counts):
    out = []
    for line in text.splitlines(keepends=True):
        if line_kept(path, line):
            out.append(line)
            continue
        body, saved = mask(line, tokens)
        for rid, rx, sub, globs in rule_list:
            if globs and not matches(path, globs):
                continue
            body, n = rx.subn(sub, body)
            if n:
                counts.setdefault(rid, {}).setdefault(path, 0)
                counts[rid][path] += n
        out.append(unmask(body, saved))
    return ''.join(out)


def residual(path, text, tokens):
    hits = []
    for no, line in enumerate(text.splitlines(), 1):
        if line_kept(path, line):
            continue
        body, _ = mask(line, tokens)
        if CHECK.search(body):
            hits.append((no, line.strip()[:160]))
    return hits


# ---------------------------------------------------------------- special actions
def resort_cargo_lock(text):
    """Stable-sort [[package]] blocks by name (cargo orders PackageId by name, bytewise)."""
    nl = '\r\n' if '\r\n' in text else '\n'
    marker = '[[package]]' + nl
    first = text.find(marker)
    if first < 0:
        return text
    head, rest = text[:first], text[first:]
    blocks = [marker + b.rstrip('\r\n') + nl for b in rest.split(marker) if b != '']

    def name(b):
        m = re.search(r'^name = "([^"]+)"', b, re.MULTILINE)
        return m.group(1) if m else ''
    return head + nl.join(sorted(blocks, key=name))


PROVENANCE = 'native/accessibility/vendor/accesskit_windows-0.34.0/PROVENANCE.md'
PROVENANCE_AFTER = re.compile(r'^source\. `git diff d1f8c23')
PROVENANCE_NOTE = ('`gpui-c3` is the former name of this project (now Ptah); the patch markers and the '
                   '`gpui_c3_*_tests` module names keep it (two-track-plan.md C11).')


def provenance_note(text):
    if 'former name of this project' in text:
        return text
    out, done = [], False
    for line in text.splitlines(keepends=True):
        out.append(line)
        if not done and PROVENANCE_AFTER.match(line):
            out.append(PROVENANCE_NOTE + ('\r\n' if line.endswith('\r\n') else '\n'))
            done = True
    if not done:
        raise SystemExit(f'PROVENANCE anchor not found in {PROVENANCE}')
    return ''.join(out)


def path_rename(path, rule_list, tokens):
    if kept_path(path):
        return None
    body, saved = mask(path, tokens)
    for _rid, rx, sub, globs in rule_list:
        if globs is None:
            body = rx.sub(sub, body)
    new = unmask(body, saved)
    return new if new != path else None


# ---------------------------------------------------------------- modes
def run(root, apply, rename_synthetic_fonts):
    rule_list, tokens = rules(rename_synthetic_fonts), keep_tokens(rename_synthetic_fonts)
    counts, skipped, changed, sim_residual, writes, resorted = {}, {}, [], {}, {}, []
    for path in list_files(root):
        if kept_path(path):
            continue
        text, why = read_text(root, path)
        if text is None:
            skipped[why] = skipped.get(why, 0) + 1
            continue
        new = rewrite(path, text, rule_list, tokens, counts)
        if new != text and path.endswith('Cargo.lock'):
            if resort_cargo_lock(text) != text:
                raise SystemExit(f'{path}: lock not in cargo order before rename; refusing to re-sort')
            sorted_new = resort_cargo_lock(new)
            if sorted_new != new:
                resorted.append(path)
            new = sorted_new
        if new != text:
            changed.append(path)
            writes[path] = new
        res = residual(path, new, tokens)
        if res:
            sim_residual[path] = res
    ptext, _ = read_text(root, PROVENANCE)
    if ptext is not None:
        pnew = provenance_note(ptext)
        if pnew != ptext:
            writes[PROVENANCE] = pnew
            changed.append(PROVENANCE)
    renames = []
    for p in list_files(root):
        n = path_rename(p, rule_list, tokens)
        if n:
            renames.append((p, n))
    report(rule_list, counts, changed, skipped, writes, resorted, renames, sim_residual)
    if not apply:
        print('dry run; pass --apply to write')
        return 1 if sim_residual else 0
    for path, new in writes.items():
        (root / path).write_bytes(new.encode('utf-8'))
    git = (root / '.git').exists()
    for old, new in renames:
        (root / new).parent.mkdir(parents=True, exist_ok=True)
        if git:
            subprocess.run(['git', '-C', str(root), 'mv', old, new], check=True)
        else:
            os.replace(root / old, root / new)
    print(f'applied: {len(writes)} files written, {len(renames)} paths moved')
    return 1 if sim_residual else 0


def report(rule_list, counts, changed, skipped, writes, resorted, renames, sim_residual):
    print('== rules (hits / files)')
    total = 0
    for rid, _rx, _s, _g in rule_list:
        per = counts.get(rid, {})
        total += sum(per.values())
        print('  %-24s %5d / %3d' % (rid, sum(per.values()), len(per)))
    print('  %-24s %5d; files changed %d; skipped %s' % ('TOTAL', total, len(changed), skipped))
    print('== per-file hits')
    files = {}
    for rid, per in counts.items():
        for p, n in per.items():
            files.setdefault(p, []).append('%s x%d' % (rid, n))
    for p in sorted(files):
        print('  %s: %s' % (p, ', '.join(files[p])))
    if PROVENANCE in writes:
        print('  %s: provenance-note x1' % PROVENANCE)
    for p in resorted:
        print('  %s: cargo-lock-resort x1' % p)
    print('== path renames (%d)' % len(renames))
    for old, new in renames:
        print('  git mv %s %s' % (old, new))
    print('== residual after rewrite (outside kept list): %d' % sum(len(v) for v in sim_residual.values()))
    for p, hits in sorted(sim_residual.items()):
        for no, line in hits:
            print('  %s:%d: %s' % (p, no, line))


def check(root, rename_synthetic_fonts):
    tokens = keep_tokens(rename_synthetic_fonts)
    kept, bad = {}, []
    for path in list_files(root):
        if CHECK.search(mask(path, tokens)[0]) and not kept_path(path):
            bad.append((path, 0, '<path name>'))
        text, _why = read_text(root, path)
        if text is None:
            continue
        for no, line in enumerate(text.splitlines(), 1):
            if not CHECK.search(line):
                continue
            if kept_path(path):
                cat = 'kept-path'
            elif line_kept(path, line):
                cat = 'kept-line'
            elif not CHECK.search(mask(line, tokens)[0]):
                cat = 'kept-token'
            else:
                bad.append((path, no, line.strip()[:160]))
                continue
            kept.setdefault(cat, {}).setdefault(path, 0)
            kept[cat][path] += 1
    print('== kept hits (category: lines / files)')
    for cat, per in sorted(kept.items()):
        print('  %-10s %5d / %3d' % (cat, sum(per.values()), len(per)))
        for p, n in sorted(per.items()):
            print('      %s %d' % (p, n))
    print('== residual outside kept list: %d' % len(bad))
    for p, no, line in bad:
        print('  %s:%d: %s' % (p, no, line))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--root', required=True, type=Path)
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument('--apply', action='store_true')
    mode.add_argument('--check', action='store_true')
    ap.add_argument('--rename-synthetic-fonts', action='store_true',
                    help='also rename non-binary GPUI-C3-* font names (default keeps the namespace)')
    a = ap.parse_args()
    root = a.root.resolve()
    if not (root / 'SPEC.md').is_file():
        raise SystemExit('not a Ptah root: %s' % root)
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    if a.check:
        return check(root, a.rename_synthetic_fonts)
    return run(root, a.apply, a.rename_synthetic_fonts)


if __name__ == '__main__':
    sys.exit(main())

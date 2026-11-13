"""Count ROADMAP.md boxes per track and gate; --check fails on a stale header line.

Grammar (docs/architecture/two-track-plan.md, section Progress):
- A box is `[ ]` or `[x]` followed by a one-token ID. Several boxes may share one
  `- ` line (the Qualification section does this).
- Only boxes under `## Engine track`, `## Framework track` and `## Qualification`
  count. Other `## ` sections (Backlog, Sign-off, ...) are ignored.
- Under the engine track a `### ` heading ending in `(G-F)`, `(G-W)` or `(non-gate)`
  tags its boxes. A box with ID `G-F` / `G-W` under an untagged heading is tagged by
  its ID. Untagged boxes count for Engine only.
- Any bracket pair that looks like a box but is not exactly `[ ]` / `[x]`, a box
  without an ID, a duplicate ID, or a missing counted section is an error.
- The header is the single line `Progress (...): <summary>.`; --check compares it with
  the computed summary. No percentages, no weights.
"""
import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SECTIONS = (('Engine track', 'engine'), ('Framework track', 'framework'), ('Qualification', 'qual'))
TAGS = ('G-F', 'G-W', 'non-gate')
CANDIDATE = re.compile(r'\[([ xX_-]{0,2})\]')
ID = re.compile(r'\s+([A-Za-z0-9][A-Za-z0-9._+/-]*)')
TAG = re.compile(r'\((G-F|G-W|non-gate)\)\s*$')
HEADER = re.compile(r'^Progress \([^)]*\): (.+)\.$')
ORDER = ('Engine', 'G-F', 'G-W', 'Framework', 'Qual')


class RoadmapError(ValueError):
    pass


def parse(text):
    """Return {label: [done, total]} for Engine, G-F, G-W, Framework and Qual."""
    counts = {label: [0, 0] for label in ORDER}
    seen_ids = {}
    seen_sections = set()
    section = None
    tag = None
    for number, line in enumerate(text.splitlines(), 1):
        if line.startswith('## '):
            section = None
            tag = None
            title = line[3:].strip()
            for prefix, key in SECTIONS:
                if title.startswith(prefix):
                    section = key
                    seen_sections.add(key)
            continue
        if section is None:
            continue
        if line.startswith('### '):
            match = TAG.search(line.strip())
            tag = match.group(1) if match else None
            continue
        if line.startswith('- [') and not re.match(r'- \[[ x]\] ', line):
            raise RoadmapError(f'line {number}: malformed box at line start: {line[:40]!r}')
        for match in CANDIDATE.finditer(line):
            if match.group(1) not in (' ', 'x'):
                raise RoadmapError(f'line {number}: malformed box {match.group(0)!r}')
            ident = ID.match(line, match.end())
            if not ident:
                raise RoadmapError(f'line {number}: box without ID')
            name = ident.group(1)
            if name in seen_ids:
                raise RoadmapError(f'line {number}: duplicate ID {name} (first at line {seen_ids[name]})')
            seen_ids[name] = number
            done = match.group(1) == 'x'
            targets = []
            if section == 'engine':
                targets.append('Engine')
                gate = tag or (name if name in ('G-F', 'G-W') else None)
                if gate in ('G-F', 'G-W'):
                    targets.append(gate)
            elif section == 'framework':
                targets.append('Framework')
            else:
                targets.append('Qual')
            for label in targets:
                counts[label][1] += 1
                counts[label][0] += done
    missing = [prefix for prefix, key in SECTIONS if key not in seen_sections]
    if missing:
        raise RoadmapError('missing section: ' + ', '.join(missing))
    return counts


def summary(counts):
    return ' · '.join(f'{label} {counts[label][0]}/{counts[label][1]}' for label in ORDER)


def header_summary(text):
    found = [m.group(1) for m in (HEADER.match(line) for line in text.splitlines()) if m]
    if len(found) != 1:
        raise RoadmapError(f'expected exactly one `Progress (...): ...` header line, found {len(found)}')
    return found[0]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--check', action='store_true', help='fail if the ROADMAP header line is stale')
    parser.add_argument('path', nargs='?', default=str(ROOT / 'ROADMAP.md'))
    args = parser.parse_args(argv)
    sys.stdout.reconfigure(encoding='utf-8')
    sys.stderr.reconfigure(encoding='utf-8')
    try:
        text = Path(args.path).read_text(encoding='utf-8')
        computed = summary(parse(text))
        print(computed)
        if args.check:
            header = header_summary(text)
            if header != computed:
                raise RoadmapError(f'stale header: file says `{header}`, boxes say `{computed}`')
    except (RoadmapError, OSError) as error:
        print(f'roadmap-progress: {error}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())

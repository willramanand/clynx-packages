"""Generate pinned Unicode 17 extended-grapheme properties and conformance cases.

Normal generation/checking is offline. --fetch explicitly obtains development
inputs; the application uses only committed C3 tables and never fetches data.
"""
import argparse
import hashlib
import json
from pathlib import Path
import urllib.request

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT/'.local/unicode/17.0.0'
BASE = 'https://www.unicode.org/Public/17.0.0/ucd/'
SOURCES = {
    'GraphemeBreakProperty.txt': (BASE+'auxiliary/GraphemeBreakProperty.txt', 'd6b51d1d2ae5c33b451b7ed994b48f1f4dc62b2272a5831e7fd418514a6bae89'),
    'emoji-data.txt': (BASE+'emoji/emoji-data.txt', '2cb2bb9455cda83e8481541ecf5b6dfda66a3bb89efa3fa7c5297eccf607b72b'),
    'DerivedCoreProperties.txt': (BASE+'DerivedCoreProperties.txt', '24c7fed1195c482faaefd5c1e7eb821c5ee1fb6de07ecdbaa64b56a99da22c08'),
    'UnicodeData.txt': (BASE+'UnicodeData.txt', '2e1efc1dcb59c575eedf5ccae60f95229f706ee6d031835247d843c11d96470c'),
    'PropList.txt': (BASE+'PropList.txt', '130dcddcaadaf071008bdfce1e7743e04fdfbc910886f017d9f9ac931d8c64dd'),
    'GraphemeBreakTest.txt': (BASE+'auxiliary/GraphemeBreakTest.txt', 'e2d134d2c52919bace503ebb6a551c1855fe1a1faec18478c78fff254a1793ec'),
    'LICENSE.txt': ('https://www.unicode.org/license.txt', 'e7a93b009565cfce55919a381437ac4db883e9da2126fa28b91d12732bc53d96'),
}
PROPERTIES = {'CR':'CR', 'LF':'LF', 'Control':'CONTROL', 'Extend':'EXTEND', 'ZWJ':'ZWJ',
              'Regional_Indicator':'RI', 'Prepend':'PREPEND', 'SpacingMark':'SPACING_MARK',
              'L':'L', 'V':'V', 'T':'T', 'LV':'LV', 'LVT':'LVT'}


def records(name):
    for line in (DATA/name).read_text(encoding='utf-8').splitlines():
        body = line.partition('#')[0].strip()
        if not body:
            continue
        fields = [part.strip() for part in body.split(';')]
        interval = fields[0].split('..')
        yield int(interval[0], 16), int(interval[-1], 16), fields[1:]


def merge(rows):
    result = []
    for first, last, value in sorted(rows):
        if first > last or last > 0x10ffff:
            raise RuntimeError('Invalid Unicode interval')
        if result and first <= result[-1][1]:
            raise RuntimeError('Overlapping Unicode property intervals')
        if result and first == result[-1][1] + 1 and value == result[-1][2]:
            result[-1] = (result[-1][0], last, value)
        else:
            result.append((first, last, value))
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--fetch', action='store_true')
    args = parser.parse_args()
    if args.fetch:
        DATA.mkdir(parents=True, exist_ok=True)
    for name, (url, expected) in SOURCES.items():
        path = DATA/name
        if args.fetch and not path.exists():
            with urllib.request.urlopen(url, timeout=30) as response:
                raw = response.read()
            if hashlib.sha256(raw).hexdigest() != expected:
                raise RuntimeError(f'Fetched Unicode identity mismatch: {name}')
            path.write_bytes(raw)
        if not path.exists():
            raise RuntimeError('Unicode development input missing; run python tools/bindings/unicode.py --fetch')
        if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
            raise RuntimeError(f'Unicode identity mismatch: {name}')
    gcb = merge((a, b, PROPERTIES[p[0]]) for a, b, p in records('GraphemeBreakProperty.txt'))
    pictographic = merge((a, b, 'EP') for a, b, p in records('emoji-data.txt') if p[0] == 'Extended_Pictographic')
    indic = merge((a, b, p[1].upper()) for a, b, p in records('DerivedCoreProperties.txt') if p[0] == 'InCB')
    alphanumeric = set()
    for first, last, properties in records('DerivedCoreProperties.txt'):
        if properties[0] == 'Alphabetic':
            alphanumeric.update(range(first, last + 1))
    for line in (DATA/'UnicodeData.txt').read_text(encoding='utf-8').splitlines():
        fields = line.split(';')
        if fields[2] in ('Nd', 'Nl', 'No'):
            alphanumeric.add(int(fields[0], 16))
    alnum = merge((cp, cp, 'ALNUM') for cp in alphanumeric)
    whitespace = merge((a, b, 'SPACE') for a, b, p in records('PropList.txt') if p[0] == 'White_Space')
    notice = ['// GENERATED from Unicode 17.0.0 data; do not edit.',
              '// Copyright 2025 Unicode, Inc. License: third_party/unicode/LICENSE.txt.',
              '// Unicode data license notice also covers the derived tables/fixtures.']
    lines = notice + ['module text::grapheme::data @private;',
        'enum Property : uint { OTHER, CR, LF, CONTROL, EXTEND, ZWJ, RI, PREPEND, SPACING_MARK, L, V, T, LV, LVT }',
        'enum Indic : uint { NONE, CONSONANT, EXTEND, LINKER }',
        'struct Range { uint first, last; Property value; }',
        'struct IndicRange { uint first, last; Indic value; }',
        'struct Interval { uint first, last; }', 'const Range[] GCB = {']
    lines += [f'    {{0x{a:x}, 0x{b:x}, Property.{v}}},' for a, b, v in gcb] + ['};', 'const IndicRange[] INCB = {']
    lines += [f'    {{0x{a:x}, 0x{b:x}, Indic.{v}}},' for a, b, v in indic] + ['};', 'const Interval[] EP = {']
    lines += [f'    {{0x{a:x}, 0x{b:x}}},' for a, b, _ in pictographic] + ['};']
    identifiers = notice + ['module text::unicode::data @private;', 'struct Interval { uint first, last; }', 'const Interval[] ALNUM = {']
    identifiers += [f'    {{0x{a:x}, 0x{b:x}}},' for a, b, _ in alnum] + ['};', 'const Interval[] SPACE = {']
    identifiers += [f'    {{0x{a:x}, 0x{b:x}}},' for a, b, _ in whitespace] + ['};']
    scalars, boundaries, cases = [], [], []
    for line in (DATA/'GraphemeBreakTest.txt').read_text(encoding='utf-8').splitlines():
        body = line.partition('#')[0].strip()
        if not body:
            continue
        values, stops, offset = [], [], 0
        for token in body.split():
            if token == '÷':
                stops.append(offset)
            elif token != '×':
                value = int(token, 16)
                offset += len(chr(value).encode('utf-8'))
                values.append(value)
        if offset > 2048:
            raise RuntimeError('Conformance case exceeds bounded API capacity')
        cases.append((len(scalars), len(values), len(boundaries), len(stops)))
        scalars.extend(values); boundaries.extend(stops)
    fixture = notice + ['module grapheme_fixtures;', 'struct Case { uint start, count, boundary_start, boundary_count; }', 'const uint[] SCALARS = {']
    for i in range(0, len(scalars), 16): fixture.append('    '+', '.join(f'0x{x:x}' for x in scalars[i:i+16])+',')
    fixture += ['};', 'const uint[] BOUNDARIES = {']
    for i in range(0, len(boundaries), 24): fixture.append('    '+', '.join(map(str, boundaries[i:i+24]))+',')
    fixture += ['};', 'const Case[] CASES = {'] + ['    {'+', '.join(map(str, row))+'},' for row in cases] + ['};']
    metadata = {'unicode_version':'17.0.0', 'uax29_revision':47,
                'sources':{name:{'url':url,'sha256':sha} for name,(url,sha) in SOURCES.items()},
                'gcb_ranges':len(gcb), 'indic_ranges':len(indic), 'pictographic_ranges':len(pictographic), 'conformance_cases':len(cases),
                'alphanumeric_ranges':len(alnum), 'whitespace_ranges':len(whitespace)}
    outputs = {
        ROOT/'src/text/generated/grapheme_properties.c3':'\n'.join(lines)+'\n',
        ROOT/'src/text/generated/identifier_properties.c3':'\n'.join(identifiers)+'\n',
        ROOT/'tests/data/grapheme17.c3':'\n'.join(fixture)+'\n',
        ROOT/'docs/unicode-data.json':json.dumps(metadata,indent=2)+'\n',
        ROOT/'third_party/unicode/LICENSE.txt':(DATA/'LICENSE.txt').read_text(encoding='utf-8'),
    }
    for path, content in outputs.items():
        if args.check:
            if not path.exists() or path.read_text(encoding='utf-8') != content:
                raise RuntimeError(f'Unicode generated output differs: {path}')
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding='utf-8', newline='\n')
    print(f'Unicode 17 tables: {len(gcb)} grapheme / {len(indic)} Indic / {len(pictographic)} pictographic ranges; {len(cases)} conformance cases')


if __name__ == '__main__':
    main()

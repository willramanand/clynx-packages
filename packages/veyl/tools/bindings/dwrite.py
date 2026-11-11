"""Select COM method slots from the pinned Windows SDK interface declarations."""
import argparse
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
HEADER = Path(r'C:\Program Files (x86)\Windows Kits\10\Include\10.0.26100.0\um\dwrite.h')
HASH = 'e991bb9037949bb1c03bdf34eee04a8dd8c0578d2504d41913a711ce77c697de'
SELECTED = {
    'IDWriteFactory': ['GetSystemFontCollection', 'CreateTextFormat', 'CreateTextLayout', 'CreateGlyphRunAnalysis'],
    'IDWriteFontCollection': ['FindFamilyName'],
    'IDWriteTextFormat': ['SetWordWrapping', 'GetFontWeight', 'GetFontStyle', 'GetFontStretch'],
    'IDWriteTextLayout': ['SetMaxWidth', 'SetMaxHeight', 'Draw', 'GetMetrics', 'GetOverhangMetrics', 'HitTestPoint', 'HitTestTextPosition', 'HitTestTextRange'],
    'IDWriteGlyphRunAnalysis': ['GetAlphaTextureBounds', 'CreateAlphaTexture'],
}


def interfaces(source):
    result = {'IUnknown': {'base': None, 'methods': ['QueryInterface', 'AddRef', 'Release']}}
    pattern = r'interface DWRITE_DECLARE_INTERFACE\("([^"]+)"\) (\w+) : public (\w+)\s*\{(.*?)\n\};'
    for guid, name, base, body in re.findall(pattern, source, re.S):
        methods = [a or b for a, b in re.findall(r'STDMETHOD(?:_\([^,]+,\s*(\w+)\)|\((\w+)\))', body)]
        result[name] = {'guid': guid, 'base': base, 'methods': methods}
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    raw = HEADER.read_bytes()
    if hashlib.sha256(raw).hexdigest() != HASH:
        raise RuntimeError('DirectWrite SDK header identity changed')
    api = interfaces(raw.decode())
    def methods(name):
        item = api[name]
        return (methods(item['base']) if item['base'] else []) + item['methods']
    lines = ['// GENERATED from Windows SDK dwrite.h; method order, no implementation.',
             '// Microsoft SDK declarations; see docs/third-party-notices.md.',
             'module platform::windows::dwrite::slots @private;']
    chosen = {}
    for name, selected in SELECTED.items():
        ordered = methods(name)
        chosen[name] = {'guid': api[name]['guid'], 'slots': {method: ordered.index(method) for method in selected}}
        for method in selected:
            lines.append(f'const {name.upper()}_{method.upper()} = {ordered.index(method)};')
    outputs = {
        ROOT/'src/platform/windows/generated/dwrite_slots.c3': '\n'.join(lines) + '\n',
        ROOT/'docs/dwrite-bindings.json': json.dumps({'sdk': '10.0.26100.0', 'header_sha256': HASH, 'interfaces': chosen}, indent=2) + '\n',
    }
    for path, content in outputs.items():
        if args.check:
            if not path.exists() or path.read_text(encoding='utf-8') != content:
                raise RuntimeError(f'Generated DirectWrite file differs: {path.name}')
        else:
            path.write_text(content, encoding='utf-8', newline='\n')
    print('DirectWrite SDK method slots verified' if args.check else 'DirectWrite SDK method slots generated')


if __name__ == '__main__':
    main()

"""Select COM method slots from the pinned Windows SDK interface declarations."""
import argparse
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
HEADER = Path(r'C:\Program Files (x86)\Windows Kits\10\Include\10.0.26100.0\um\dwrite.h')
HASH = 'e991bb9037949bb1c03bdf34eee04a8dd8c0578d2504d41913a711ce77c697de'
EXTRA_HEADERS = {
    'dwrite_1.h': '72107ea7b01125dcb095eeeec1abe18a05838c8bd0f7e525acf2dcdf28d17bf8',
    'dwrite_2.h': '64d2ff91eebce0ba23cbb7f8eaf3d3df5babcabbee408deb98ce419c3bc49353',
    'dwrite_3.h': '1a033492b5bb70e9cc273a948cb76a5ac310d2b205fda58136d13776501c7ad6',
}
SELECTED = {
    'IDWriteFactory': ['GetSystemFontCollection', 'CreateTextFormat', 'CreateTextLayout', 'CreateGlyphRunAnalysis', 'RegisterFontFileLoader', 'UnregisterFontFileLoader', 'CreateTypography'],
    'IDWriteTypography': ['AddFontFeature', 'GetFontFeatureCount', 'GetFontFeature'],
    'IDWriteFontCollection': ['FindFamilyName', 'GetFontFamilyCount', 'GetFontFamily'],
    'IDWriteFontCollection1': ['GetFontSet'],
    'IDWriteFontFamily': ['GetFamilyNames', 'GetFirstMatchingFont'],
    'IDWriteFont': ['CreateFontFace'],
    'IDWriteFontFace': ['GetGlyphIndices', 'GetDesignGlyphMetrics', 'GetGlyphCount'],
    'IDWriteFontFace1': ['GetMetrics', 'GetUnicodeRanges'],
    'IDWriteFontFace2': ['IsColorFont'],
    'IDWriteFontFace3': ['GetFamilyNames', 'GetWeight', 'GetStyle', 'GetStretch', 'GetRecommendedRenderingMode'],
    'IDWriteFontFace4': ['GetGlyphImageFormats'],
    'IDWriteLocalizedStrings': ['GetCount', 'FindLocaleName', 'GetStringLength', 'GetString'],
    'IDWriteFactory2': ['GetSystemFontFallback', 'CreateFontFallbackBuilder'],
    'IDWriteFontFallbackBuilder': ['AddMapping', 'AddMappings', 'CreateFontFallback'],
    'IDWriteTextLayout2': ['GetFontFallback'],
    'IDWriteTextFormat1': ['SetFontFallback', 'GetFontFallback'],
    'IDWriteFactory3': ['CreateFontCollectionFromFontSet', 'CreateGlyphRunAnalysis'],
    'IDWriteFactory4': ['TranslateColorGlyphRun'],
    'IDWriteColorGlyphRunEnumerator': ['MoveNext'],
    'IDWriteColorGlyphRunEnumerator1': ['GetCurrentRun'],
    'IDWriteFactory5': ['CreateFontSetBuilder', 'CreateInMemoryFontFileLoader'],
    'IDWriteInMemoryFontFileLoader': ['CreateInMemoryFontFileReference'],
    'IDWriteFontSetBuilder': ['CreateFontSet', 'AddFontSet'],
    'IDWriteFontSetBuilder1': ['AddFontFile'],
    'IDWriteTextLayout1': ['SetCharacterSpacing', 'GetCharacterSpacing'],
    'IDWriteTextFormat': ['SetLineSpacing', 'GetLineSpacing', 'SetWordWrapping', 'GetFontWeight', 'GetFontStyle', 'GetFontStretch'],
    'IDWriteTextLayout': ['SetMaxWidth', 'SetMaxHeight', 'Draw', 'GetMetrics', 'GetOverhangMetrics', 'HitTestPoint', 'HitTestTextPosition', 'HitTestTextRange', 'SetTypography', 'GetTypography', 'SetFontCollection', 'SetFontFamilyName', 'SetFontWeight', 'SetFontStyle', 'SetFontStretch', 'GetFontCollection', 'GetFontFamilyNameLength', 'GetFontFamilyName', 'GetFontWeight', 'GetFontStyle', 'GetFontStretch', 'SetDrawingEffect', 'SetFontSize', 'GetLineMetrics', 'GetDrawingEffect', 'GetClusterMetrics'],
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
    for name, expected in EXTRA_HEADERS.items():
        extra = HEADER.with_name(name).read_bytes()
        if hashlib.sha256(extra).hexdigest() != expected:
            raise RuntimeError(f'DirectWrite SDK header identity changed: {name}')
        api.update(interfaces(extra.decode()))
    def methods(name):
        item = api[name]
        return (methods(item['base']) if item['base'] else []) + item['methods']
    lines = ['// GENERATED from Windows SDK dwrite.h; method order, no implementation.',
             '// Microsoft SDK declarations; see docs/third-party-notices.md.',
             'module platform::windows::dwrite::slots @private;']
    chosen = {}
    def slot(name, ordered, method):
        if name == 'IDWriteFontFace4' and method == 'GetGlyphImageFormats':
            # MSVC reverses the two same-interface virtual overloads. The
            # last SDK declaration is the per-glyph HRESULT method, but its
            # ABI slot precedes the font-wide mask method. Independent fake
            # SDK virtual dispatch in tests/abi/dwrite.cpp verifies both slots.
            declared = api[name]['methods']
            if declared[:2] != [method, method] or declared.count(method) != 2:
                raise RuntimeError('Face4 image-format overload declarations changed')
            return len(methods(api[name]['base']))
        # Inherited overloads append slots; select the most-derived declaration.
        return len(ordered) - 1 - ordered[::-1].index(method)
    for name, selected in SELECTED.items():
        ordered = methods(name)
        chosen[name] = {'guid': api[name]['guid'], 'slots': {method: slot(name, ordered, method) for method in selected}}
        for method in selected:
            lines.append(f'const {name.upper()}_{method.upper()} = {slot(name, ordered, method)};')
    outputs = {
        ROOT/'src/platform/windows/generated/dwrite_slots.c3': '\n'.join(lines) + '\n',
        ROOT/'docs/dwrite-bindings.json': json.dumps({'sdk': '10.0.26100.0', 'header_sha256': HASH, 'extra_headers': EXTRA_HEADERS, 'interfaces': chosen}, indent=2) + '\n',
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

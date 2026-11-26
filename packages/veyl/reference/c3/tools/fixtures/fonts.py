"""Original deterministic TrueType rectangle fixtures; Python standard library only.

Format reference: https://learn.microsoft.com/en-us/typography/opentype/spec/otff
No third-party glyph outlines, font software or font names are incorporated.
"""
import argparse
from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parents[2]


def pack(fmt, *values):
    return struct.pack('>'+fmt, *values)


def checksum(value):
    padded = value+b'\0'*(-len(value) % 4)
    return sum(struct.unpack('>'+str(len(padded)//4)+'I', padded)) & 0xffffffff


def rectangle(width, left=50):
    return (pack('hhhhhHH', 1, left, 0, width-50, 700, 3, 0)+b'\x01'*4+
            pack('hhhhhhhh', left, 0, width-50-left, 0, 0, 700, 0, -700)+b'\0\0')


def color_rectangle(left, bottom, right, top):
    return (pack('hhhhhHH', 1, left, bottom, right, top, 3, 0)+b'\x01'*4+
            pack('8h', left, 0, right-left, 0, bottom, top-bottom, 0, bottom-top)+b'\0\0')


def color_tables():
    # Original COLR v0: A and AB ligature each use three ordered outline layers.
    # Final layer asks for the current foreground via palette index 0xffff.
    colr = (pack('HHIIH', 0, 2, 14, 26, 6)+pack('6H', 2, 0, 3, 4, 3, 3)+
            pack('12H', 5, 0, 6, 1, 7, 0xffff, 8, 0, 9, 1, 10, 0xffff))
    # CPAL v0 stores unpremultiplied sRGB BGRA; two palettes include alpha.
    palettes = bytes([220, 40, 80, 255, 80, 210, 20, 128,
                      30, 180, 200, 192, 190, 60, 160, 255])
    cpal = pack('4HI2H', 0, 2, 2, 4, 16, 0, 2)+palettes
    return colr, cpal


def substitutions():
    # OpenType GSUB 1.0: DFLT/latn default languages expose calt and ss01.
    # Two SingleSubst format-2 lookups map A/B to the unencoded wide glyph.
    script = pack('HH', 4, 0)+pack('HHHHH', 0, 0xffff, 2, 0, 1)
    scripts = pack('H', 2)+b'DFLT'+pack('H', 14)+b'latn'+pack('H', 14)+script
    features = (pack('H', 2)+b'calt'+pack('H', 14)+b'ss01'+pack('H', 20)+
                pack('HHH', 0, 1, 0)+pack('HHH', 0, 1, 1))
    lookups = []
    for glyph in (2, 3):
        single = pack('HHHH', 2, 8, 1, 4)+pack('HHH', 1, 1, glyph)
        lookups.append(pack('HHHH', 1, 0, 1, 8)+single)
    lookup_list = pack('HHH', 2, 6, 6+len(lookups[0]))+b''.join(lookups)
    return pack('IHHH', 0x10000, 10, 10+len(scripts), 10+len(scripts)+len(features))+scripts+features+lookup_list


def ligature_substitutions():
    script = pack('HH', 4, 0)+pack('HHHH', 0, 0xffff, 1, 0)
    scripts = pack('H', 2)+b'DFLT'+pack('H', 14)+b'latn'+pack('H', 14)+script
    features = pack('H', 1)+b'liga'+pack('H', 8)+pack('HHH', 0, 1, 0)
    sub = pack('4H', 1, 18, 1, 8)+pack('HH', 1, 4)+pack('HHH', 4, 2, 3)+pack('HHH', 1, 1, 2)
    lookups = pack('HH', 1, 4)+pack('4H', 4, 0, 1, 8)+sub
    return pack('IHHH', 0x10000, 10, 10+len(scripts), 10+len(scripts)+len(features))+scripts+features+lookups


def font(width, *, features=False, ligatures=False, bearings=False, colors=False, coverage="AB", metrics=False, bold=False):
    if bold:
        assert coverage == 'AB' and not (features or ligatures or bearings or colors or metrics)
    family = 'GPUI-C3-ColorFont' if colors else 'GPUI-C3-BearingFont' if bearings else 'GPUI-C3-LigatureFont' if ligatures else 'GPUI-C3-FeatureFont' if features else 'GPUI-C3-TestFont'
    if coverage != 'AB':
        assert coverage in ('A', 'B') and not (features or ligatures or bearings or colors)
        family = 'GPUI-C3-Only'+coverage
    if metrics:
        assert coverage == 'AB' and not (features or ligatures or bearings or colors)
        family = 'GPUI-C3-MetricFont'
    glyphs = [rectangle(600), b'', rectangle(width), rectangle(width)]
    advances = [(600, 50), (300, 0), (width, 50), (width, 50)]
    if bearings:
        glyphs[3] = rectangle(width, -200)
        advances[3] = (width, -200)
    if features or ligatures:
        glyphs.append(rectangle(900))
        advances.append((900, 50))
    if metrics:
        glyphs += [rectangle(500), rectangle(1000)]
        advances += [(500, 50), (1000, 50)]
    if colors:
        assert ligatures and not features and not bearings
        for bounds, advance in [((0, 0, 350, 700), 600), ((250, 0, 600, 500), 600),
                                ((150, 200, 450, 600), 600), ((0, 0, 550, 700), 900),
                                ((450, 0, 900, 500), 900), ((300, 200, 700, 600), 900)]:
            glyphs.append(color_rectangle(*bounds))
            advances.append((advance, bounds[0]))
    maximum = max(advance for advance, _ in advances)
    offsets, offset = [], 0
    for glyph in glyphs:
        offsets.append(offset//2)
        offset += len(glyph)
    offsets.append(offset//2)
    head = pack('IIIIHHQQhhhhHHhhh', 0x10000, 0x10000, 0, 0x5f0f3cf5,
                3, 1000, 0, 0, 0 if colors else -200 if bearings else 50,
                0, maximum if colors else maximum-50, 700, 1 if bold else 0, 8, 2, 0, 0)
    hhea = bytearray(36)
    struct.pack_into('>IhhhHhhh', hhea, 0, 0x10000, 800, -200, 0, maximum, -200 if bearings else 0, 0, maximum if colors else maximum-50)
    struct.pack_into('>hh', hhea, 18, 1, 0)
    struct.pack_into('>H', hhea, 34, len(glyphs))
    os2 = bytearray(78)
    struct.pack_into('>HhHHH', os2, 0, 0, width, 700 if bold else 400, 5, 0)
    struct.pack_into('>hhhhhhhhhhh', os2, 10, 650, 600, 0, 75, 650, 600, 0, 350, 50, 250, 0)
    struct.pack_into('>I', os2, 42, 1)
    os2[58:62] = b'GPC3'
    struct.pack_into('>HHHhhhHH', os2, 62, 32 if bold else 64, 32, 66, 800, -200, 0, 800, 200)
    if metrics:
        os2.extend(b'\0'*18)
        struct.pack_into('>H', os2, 0, 2)
        struct.pack_into('>hhHHH', os2, 86, 500, 700, 0, 32, 1)
    names = {1: family, 2: 'Regular', 3: f'GPUI-C3-Test-{width}',
             4: family+' Regular', 5: 'Version 1.0', 6: 'GPUIC3TestFont',
             16: family, 17: 'Regular'}
    if bold:
        names.update({2: 'Bold', 3: 'GPUI-C3-Bold-'+str(width), 4: family+' Bold',
                      6: 'GPUIC3TestFontBold', 17: 'Bold'})
    if features:
        names[3] = 'GPUI-C3-Features-600'
        names[6] = 'GPUIC3FeatureFont'
    if ligatures:
        names[3] = 'GPUI-C3-Ligatures-600'
        names[6] = 'GPUIC3LigatureFont'
    if bearings:
        names[3] = 'GPUI-C3-Bearings-600'
        names[6] = 'GPUIC3BearingFont'
    if colors:
        names[3] = 'GPUI-C3-Colors-600'
        names[6] = 'GPUIC3ColorFont'
    if metrics:
        names[3] = 'GPUI-C3-Metrics-600'
        names[6] = 'GPUIC3MetricFont'
    if coverage != 'AB':
        names[3] = family+'-'+str(width)
        names[6] = family.replace('-', '')+str(width)
    records, strings = b'', b''
    for name_id, name in sorted(names.items()):
        encoded = name.encode('utf-16-be')
        records += pack('HHHHHH', 3, 1, 0x409, name_id, len(encoded), len(strings))
        strings += encoded
    name = pack('HHH', 0, len(names), 6+len(records))+records+strings
    cmap4 = (pack('7H', 4, 48, 0, 8, 8, 2, 0)+pack('4H', 32, 65, 66, 65535)+
             pack('H', 0)+pack('4H', 32, 65, 66, 65535)+
             pack('4h', -31, -63 if 'A' in coverage else -65, -63 if 'B' in coverage else -66, 1)+pack('4H', 0, 0, 0, 0))
    if metrics:
        pairs = [(32, 1), (48, 4), (65, 2), (66, 3), (109, 5), (65535, 0)]
        n = len(pairs); power = 1 << (n.bit_length()-1)
        codes = [code for code, _ in pairs]
        deltas = [(glyph-code) % 65536 for code, glyph in pairs]
        cmap4 = (pack('7H', 4, 16+8*n, 0, n*2, power*2, power.bit_length()-1, n*2-power*2)+
                 pack(str(n)+'H', *codes)+pack('H', 0)+pack(str(n)+'H', *codes)+
                 pack(str(n)+'H', *deltas)+pack(str(n)+'H', *([0]*n)))
    tables = {'head': head, 'hhea': bytes(hhea),
              'maxp': pack('IH13H', 0x10000, len(glyphs), 4, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0),
              'OS/2': bytes(os2), 'name': name,
              'cmap': pack('HHHHI', 0, 1, 3, 1, 12)+cmap4,
              'glyf': b''.join(glyphs), 'loca': pack(str(len(offsets))+'H', *offsets),
              'hmtx': b''.join(pack('Hh', advance, bearing) for advance, bearing in advances),
              'post': pack('IIhhIIIII', 0x30000, 0, -100, 50, 0, 0, 0, 0, 0)}
    if features:
        tables['GSUB'] = substitutions()
    if ligatures:
        tables['GSUB'] = ligature_substitutions()
    if colors:
        tables['COLR'], tables['CPAL'] = color_tables()
    count = len(tables)
    result = bytearray(pack('IHHHH', 0x10000, count, 128, 3, count*16-128))
    body, records = bytearray(), bytearray()
    head_offset = 0
    for tag, table in sorted(tables.items()):
        offset = 12+16*count+len(body)
        if tag == 'head':
            head_offset = offset
        records += tag.encode('ascii')+pack('III', checksum(table), offset, len(table))
        body += table+b'\0'*(-len(table) % 4)
    result += records+body
    struct.pack_into('>I', result, head_offset+8, (0xb1b0afba-checksum(result)) & 0xffffffff)
    assert checksum(result) == 0xb1b0afba
    return bytes(result)


def outputs():
    result = {ROOT/'tests/data/fonts'/f'original-{width}.ttf': font(width) for width in (600, 900)}
    result[ROOT/'tests/data/fonts/original-features.ttf'] = font(600, features=True)
    result[ROOT/'tests/data/fonts/original-ligature.ttf'] = font(600, ligatures=True)
    result[ROOT/'tests/data/fonts/original-bearing.ttf'] = font(600, bearings=True)
    result[ROOT/'tests/data/fonts/original-color.ttf'] = font(600, ligatures=True, colors=True)
    result[ROOT/'tests/data/fonts/original-metrics.ttf'] = font(600, metrics=True)
    result[ROOT/'tests/data/fonts/original-bold.ttf'] = font(900, bold=True)
    result[ROOT/'tests/data/fonts/original-only-a.ttf'] = font(600, coverage='A')
    result[ROOT/'tests/data/fonts/original-only-b.ttf'] = font(900, coverage='B')
    result[ROOT/'tests/data/fonts/original-only-b-narrow.ttf'] = font(600, coverage='B')
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    for path, data in outputs().items():
        if args.check:
            if not path.is_file() or path.read_bytes() != data:
                raise RuntimeError(f'Original font fixture drift: {path.name}')
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
    print('Original font fixtures verified: same-family, calt/ss01, ligatures, negative bearings, two-palette COLR and sparse fallback coverage')


if __name__ == '__main__':
    main()

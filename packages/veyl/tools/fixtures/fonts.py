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


def rectangle(width):
    return (pack('hhhhhHH', 1, 50, 0, width-50, 700, 3, 0)+b'\x01'*4+
            pack('hhhhhhhh', 50, 0, width-100, 0, 0, 700, 0, -700)+b'\0\0')


def font(width):
    family = 'GPUI-C3-TestFont'
    glyphs = [rectangle(600), b'', rectangle(width), rectangle(width)]
    offsets, offset = [], 0
    for glyph in glyphs:
        offsets.append(offset//2)
        offset += len(glyph)
    offsets.append(offset//2)
    head = pack('IIIIHHQQhhhhHHhhh', 0x10000, 0x10000, 0, 0x5f0f3cf5,
                3, 1000, 0, 0, 50, 0, width-50, 700, 0, 8, 2, 0, 0)
    hhea = bytearray(36)
    struct.pack_into('>IhhhHhhh', hhea, 0, 0x10000, 800, -200, 0, width, 0, 0, width-50)
    struct.pack_into('>hh', hhea, 18, 1, 0)
    struct.pack_into('>H', hhea, 34, 4)
    os2 = bytearray(78)
    struct.pack_into('>HhHHH', os2, 0, 0, width, 400, 5, 0)
    struct.pack_into('>hhhhhhhhhhh', os2, 10, 650, 600, 0, 75, 650, 600, 0, 350, 50, 250, 0)
    struct.pack_into('>I', os2, 42, 1)
    os2[58:62] = b'GPC3'
    struct.pack_into('>HHHhhhHH', os2, 62, 64, 32, 66, 800, -200, 0, 800, 200)
    names = {1: family, 2: 'Regular', 3: f'GPUI-C3-Test-{width}',
             4: family+' Regular', 5: 'Version 1.0', 6: 'GPUIC3TestFont',
             16: family, 17: 'Regular'}
    records, strings = b'', b''
    for name_id, name in sorted(names.items()):
        encoded = name.encode('utf-16-be')
        records += pack('HHHHHH', 3, 1, 0x409, name_id, len(encoded), len(strings))
        strings += encoded
    name = pack('HHH', 0, len(names), 6+len(records))+records+strings
    cmap4 = (pack('7H', 4, 48, 0, 8, 8, 2, 0)+pack('4H', 32, 65, 66, 65535)+
             pack('H', 0)+pack('4H', 32, 65, 66, 65535)+
             pack('4h', -31, -63, -63, 1)+pack('4H', 0, 0, 0, 0))
    tables = {'head': head, 'hhea': bytes(hhea),
              'maxp': pack('IH13H', 0x10000, 4, 4, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0),
              'OS/2': bytes(os2), 'name': name,
              'cmap': pack('HHHHI', 0, 1, 3, 1, 12)+cmap4,
              'glyf': b''.join(glyphs), 'loca': pack('5H', *offsets),
              'hmtx': b''.join(pack('Hh', advance, bearing) for advance, bearing in
                               [(600, 50), (300, 0), (width, 50), (width, 50)]),
              'post': pack('IIhhIIIII', 0x30000, 0, -100, 50, 0, 0, 0, 0, 0)}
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
    return {ROOT/'tests/data/fonts'/f'original-{width}.ttf': font(width) for width in (600, 900)}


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
    print('Original font fixtures verified: two same-family fonts, independent metrics')


if __name__ == '__main__':
    main()

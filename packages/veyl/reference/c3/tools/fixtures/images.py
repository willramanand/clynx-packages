"""Original tiny PNG fixtures, independent of WIC and the C3 implementation.

PNG Third Edition, 2025-06-24. Python zlib supplies only compression/checksums.
white.jpg is an original solid-white 8x8 fixture made with Windows GDI+.
"""
import argparse
import hashlib
from pathlib import Path
import struct
import zlib

ROOT = Path(__file__).resolve().parents[2]
PASSES = [(0, 0, 8, 8), (4, 0, 8, 8), (0, 4, 4, 8), (2, 0, 4, 4),
          (0, 2, 2, 4), (1, 0, 2, 2), (0, 1, 1, 2)]


def chunk(name, payload):
    body = name.encode('ascii') + payload
    return struct.pack('>I', len(payload)) + body + struct.pack('>I', zlib.crc32(body))


def paeth(a, b, c):
    p = a + b - c
    choices = [(abs(p-a), a), (abs(p-b), b), (abs(p-c), c)]
    return min(enumerate(choices), key=lambda item: (item[1][0], item[0]))[1][1]


def png(color, depth, interlace, width=9, height=7, serial=0):
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[color]
    entries = min(1 << depth, 16)
    palette = [((i*17) % 256, (i*53+7) % 256, (i*89+13) % 256) for i in range(entries)]
    alpha = [0 if i == 0 else 128 if i == 1 else 255 for i in range(entries)]
    samples = []
    expected = bytearray()
    for y in range(height):
        line = []
        for x in range(width):
            if color == 3:
                index = (x + y*3) % entries
                values = [index]
                rgba = (*palette[index], alpha[index])
            else:
                rgb = [(x*31 + y*47 + c*59 + 17) % 256 for c in range(3)]
                gray = (x*3 + y*5 + 17) % (1 << min(depth, 8))
                a = (x*43 + y*61) % 256
                if color in (0, 4):
                    base = [gray]
                    shown = gray * 255 // ((1 << depth)-1) if depth < 8 else gray
                    rgba = (shown, shown, shown, a if color == 4 else 255)
                else:
                    base = rgb
                    rgba = (*rgb, a if color == 6 else 255)
                if color in (4, 6):
                    base = base + [a]
                values = [v*257 if depth == 16 else v for v in base]
            line.append(values)
            expected.extend(rgba)
        samples.append(line)

    def pack(values):
        if depth == 16:
            return b''.join(struct.pack('>H', v) for v in values)
        if depth == 8:
            return bytes(values)
        result = bytearray()
        acc = bits = 0
        for value in values:
            acc = (acc << depth) | value
            bits += depth
            if bits == 8:
                result.append(acc)
                acc = bits = 0
        if bits:
            result.append(acc << (8-bits))
        return bytes(result)

    raw = bytearray()
    row_number = serial
    for x0, y0, sx, sy in (PASSES if interlace else [(0, 0, 1, 1)]):
        xs, ys = list(range(x0, width, sx)), list(range(y0, height, sy))
        if not xs or not ys:
            continue
        previous = bytes((len(xs)*channels*depth + 7)//8)
        bpp = max(1, (channels*depth+7)//8)
        for y in ys:
            row = pack([v for x in xs for v in samples[y][x]])
            mode = row_number % 5
            raw.append(mode)
            for i, value in enumerate(row):
                a = row[i-bpp] if i >= bpp else 0
                b = previous[i]
                c = previous[i-bpp] if i >= bpp else 0
                predictor = [0, a, b, (a+b)//2, paeth(a, b, c)][mode]
                raw.append((value-predictor) & 255)
            previous = row
            row_number += 1
    if serial % 3 == 0:
        compressed = zlib.compress(raw, level=0)
    elif serial % 3 == 1:
        compressor = zlib.compressobj(strategy=zlib.Z_FIXED)
        compressed = compressor.compress(raw) + compressor.flush()
    else:
        compressed = zlib.compress(raw)
    output = bytearray(b'\x89PNG\r\n\x1a\n')
    output += chunk('IHDR', struct.pack('>IIBBBBB', width, height, depth, color, 0, 0, interlace))
    output += chunk('sRGB', b'\x00')
    output += chunk('gAMA', struct.pack('>I', 45455))
    if color == 3:
        output += chunk('PLTE', bytes(v for rgb in palette for v in rgb))
        output += chunk('tRNS', bytes(alpha))
    # Split inside zlib header, include an empty IDAT, and split the checksum.
    for part in [compressed[:1], compressed[1:3], b'', compressed[3:-2], compressed[-2:]]:
        output += chunk('IDAT', part)
    output += chunk('IEND', b'')
    return bytes(output), bytes(expected)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    # Original sample for the application: same checker/circle used in T34/T35,
    # now stored as an embedded PNG to exercise the native decoder end to end.
    demo_pixels = bytearray()
    for y in range(32):
        demo_pixels.append(0)
        for x in range(32):
            warm = (x//8 + y//8) % 2 == 0
            rgb = (243, 202, 101) if warm else (65, 155, 173)
            alpha = (255 if y < 16 else 128) if (x-16)**2 + (y-16)**2 < 225 else 0
            demo_pixels.extend((*rgb, alpha))
    demo = b'\x89PNG\r\n\x1a\n' + chunk('IHDR', struct.pack('>IIBBBBB', 32, 32, 8, 6, 0, 0, 0))
    demo += chunk('sRGB', b'\x00') + chunk('IDAT', zlib.compress(demo_pixels)) + chunk('IEND', b'')
    demo_path = ROOT/'examples/counter/assets/checker.png'
    if args.check:
        if not demo_path.exists() or demo_path.read_bytes() != demo:
            raise RuntimeError('Original demo PNG differs')
    else:
        demo_path.parent.mkdir(parents=True, exist_ok=True)
        demo_path.write_bytes(demo)
    fixtures = []
    for color, depths in [(0, [1, 2, 4, 8, 16]), (2, [8, 16]), (3, [1, 2, 4, 8]), (4, [8, 16]), (6, [8, 16])]:
        for depth in depths:
            for interlace in [0, 1]:
                encoded, pixels = png(color, depth, interlace, serial=len(fixtures))
                fixtures.append((f'png-c{color}-d{depth}-i{interlace}', 9, 7, encoded, pixels))
    for width, height in [(1, 1), (1, 9), (9, 1)]:
        encoded, pixels = png(6, 8, 1, width, height, len(fixtures))
        fixtures.append((f'png-small-{width}x{height}', width, height, encoded, pixels))
    jpeg = (ROOT/'tests/data/images/white.jpg').read_bytes()
    fixtures.append(('jpeg-white', 8, 8, jpeg, bytes([255])*8*8*4))
    # Original little-endian TIFF/EXIF ColorSpace=1 (sRGB), injected into our JPEG.
    exif = b'Exif\x00\x00II' + struct.pack('<HI', 42, 8)
    exif += struct.pack('<H', 1) + struct.pack('<HHII', 0x8769, 4, 1, 26) + struct.pack('<I', 0)
    exif += struct.pack('<H', 1) + struct.pack('<HHI', 0xa001, 3, 1) + b'\x01\x00\x00\x00' + struct.pack('<I', 0)
    with_exif = jpeg[:2] + b'\xff\xe1' + struct.pack('>H', len(exif)+2) + exif + jpeg[2:]
    fixtures.append(('jpeg-exif-srgb', 8, 8, with_exif, bytes([255])*8*8*4))
    lines = ['// GENERATED original fixtures: tools/fixtures/images.py; no third-party pixels.',
             '// PNG Third Edition 2025-06-24; compression/checksums from Python zlib.',
             f'// Original GDI+ JPEG SHA256: {hashlib.sha256(jpeg).hexdigest()}',
             'module image_fixtures;',
             'struct Case { String name; uint width, height; char[] encoded, pixels; }']
    for i, (_, _, _, encoded, pixels) in enumerate(fixtures):
        for label, data in [('ENCODED', encoded), ('PIXELS', pixels)]:
            lines.append(f'const char[] {label}_{i} = {{')
            for offset in range(0, len(data), 20):
                lines.append('    ' + ', '.join(str(v) for v in data[offset:offset+20]) + ',')
            lines.append('};')
    lines.append('const Case[] CASES = {')
    for i, (name, width, height, _, _) in enumerate(fixtures):
        lines.append(f'    {{"{name}", {width}, {height}, ENCODED_{i}, PIXELS_{i}}},')
    lines += ['};', '']
    content = '\n'.join(lines)
    path = ROOT/'tests/data/images.c3'
    if args.check:
        if not path.exists() or path.read_text(encoding='utf-8') != content:
            raise RuntimeError('Generated image fixtures differ')
    else:
        path.write_text(content, encoding='utf-8', newline='\n')
    print(f'Original image fixtures {"verified" if args.check else "generated"}: {len(fixtures)} PNG/JPEG cases')


if __name__ == '__main__':
    main()

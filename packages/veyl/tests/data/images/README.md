# Original image fixtures

`white.jpg` is an original 8x8 solid-white image generated with Windows GDI+.
`tools/fixtures/images.py` emits the committed C3 JPEG data, injects original EXIF
sRGB metadata into a second sample, and generates PNG packets directly from known
pixel patterns. Python zlib supplies compression and checksums.

PNG cases cover legal color/depth combinations, Adam7/noninterlaced passes, all
row filters, palette transparency, split/empty IDAT and small dimensions. Expected
pixels come from original patterns, not WIC or a C3 encoder round-trip. The tool
also emits the original application checker PNG. `--check` detects drift.
No third-party pixel data are used.

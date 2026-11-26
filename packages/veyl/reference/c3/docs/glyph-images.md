# Retained physical-glyph image diagnostics

`TextLine.shaped_glyph_image_info(font, glyph, pixels_per_em=14)` checks the line,
weak physical-font identity, glyph range and positive size through 1,000,000.
It returns a copied `GlyphImageInfo` with three independent observations:

- `advertised`: nine format flags (`truetype`, `cff`, `colr`, `svg`, `png`,
  `jpeg`, `tiff`, `bgra`, `colr_paint_tree`) for this glyph and pixel size.
- `missing`: whether the glyph ID is zero, preserving the existing convention.
- `color_translation`: whether the pinned singleton color-translation probe
  succeeds with COLR/SVG/PNG/JPEG/BGRA formats and palette zero.

Advertised formats and physical-face `color_font` metadata do not substitute for
the translation probe. Neither observation classifies semantic emoji. A zero
format result can coexist with successful translation, and a color font may also
contain monochrome glyphs. Size-sensitive bitmap formats are queried at the
requested size.

The query reuses the original captured physical face and retains no new public
owner. All temporary native interface/enumerator references are released before
return. Missing required native interfaces report `GLYPH_IMAGE_UNAVAILABLE`;
other native or malformed results report `TEXT_FAILED`. Failures preserve the
original capture and permit retry. No native pointers or image bytes escape.

This adds diagnostics, not glyph image rasterization, color-text presentation or
the missing-grapheme reporting channel. Existing shaped-line/source lifetime and
main-thread checks apply. Broad font, language, DPI and platform qualification
remain separate.

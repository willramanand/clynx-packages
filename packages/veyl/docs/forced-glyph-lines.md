# Forced-width retained lines

`line_force_width(width)` creates a checked `LineForceWidth` option for retained
TextSystem/LineCache single-line layout. It participates in cache identity.
The overlay follows pinned GPUI stored-glyph iteration and snap rules; it retains
original shaping, glyph IDs, fonts, y positions and the original line width.

`TextLine.snapshot()` and `copy_original_shaped_glyphs()` expose original geometry.
`positioned_snapshot()`, `positioned_bounds()` and `copy_shaped_glyphs()` expose the
projected geometry. Positioned bounds describe advances, not glyph ink. The C3
cluster projection uses the first stored glyph displacement while preserving
native intra-cluster carets and advances. This projection is an explicit C3
adaptation. Descending RTL glyphs use the same source rule; no additional RTL cell
normalization is claimed.

`Scene.prepare_line_glyphs(line, output, x, y, scale, mode, palette)` stages actual
glyph sprites into caller storage, using logical top coordinates plus baseline.
`Scene.glyph_line(instances, foreground, opacity)` appends an atomic paint batch.
The retained line caches up to 64 immutable raster packets by actual font face,
glyph, em, scale, phase, palette and mode. Integer origin and foreground color do
not enter that raster identity. Caller output, atlas admission and line cache
publication are checked before commit. Instances survive source line/font/cache
closure until the destination atlas resets.

Forced wrapping and the older native DrawAtlas line-preparation path reject this
option explicitly. Wrapped cache entries remain unforced. This API does not add
fractional native shaping, complete WindowTextSystem services or other-platform
text execution.

See [T152 evidence](validation-history.md#validation-t152).

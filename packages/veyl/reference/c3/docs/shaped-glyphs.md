# Retained shaped glyphs

`TextLine` exposes copied run and glyph values from its original native layout.
The first query captures that layout's `Draw` callbacks; later queries reuse the
complete retained capture. Capture does not reopen fonts or reshape the string.
Failed native callbacks, failed `Draw`, malformed data or capacity exhaustion
discard staged physical-face references and leave the original line usable for
a later attempt.

| Method | Result |
| --- | --- |
| `shaped_counts()` | `ShapedCounts { fonts, runs, glyphs }` |
| `copy_shaped_runs(start, output)` | Number of copied `ShapedRun` values |
| `copy_shaped_glyphs(start, output)` | Number of copied `ShapedGlyph` values |
| `shaped_font(font)` | Physical `LineFontInfo`, including design-unit metrics |
| `copy_shaped_font_family(font, output)` | UTF8 byte length of the copied physical family |
| `shaped_glyph_metrics(font, glyph, pixels)` | Physical glyph measurements scaled to pixels |

Counts are bounded by `SHAPED_FONT_LIMIT` (64), `SHAPED_RUN_LIMIT` (256) and
`SHAPED_GLYPH_LIMIT` (8192). A chunk copies the smaller of the output length and
the entries remaining from `start`. An end-position or empty chunk copies zero;
an out-of-range start rejects before writing. Selected entries are validated
before caller output changes. Family output requires space for the complete
UTF8 name (at most 511 bytes); a short buffer returns `TEXT_FULL` unchanged.

Each `ShapedRun` contains a physical `ShapedFontId`, `first`/`count` into the
copied glyph sequence, its actual native em size, RTL direction and per-face
`color_font` capability. Each `ShapedGlyph` contains a physical glyph ID, its
visual font origin and the leading UTF8 byte of its original source cluster.
Ligatures can cover multiple source bytes; multiple glyphs can share a source
index. Glyph order and positions follow the native runs. They need not be
monotonic in visual x or source index. Position y is relative to the original
line's baseline, including the native ascender offset. RTL origins account for
the physical glyph's design advance as well as the native pen and offsets.

`LineFontInfo` describes the actual physical face used by the original layout,
including custom fallback faces: design-unit `FontMetrics`, glyph count, weight,
slant, stretch and color-font capability. Scale design metrics explicitly with
`FontMetrics.at_size`; glyph measurements accept the requested pixel size.
`color_font` does not classify individual glyphs as emoji or identify a glyph's
color image format.

`ShapedFontId` is a weak view scoped to the issuing line's slot and generation.
Use it only with that line or an explicit clone of the same owner. Another line,
a reused slot or a forged face index returns `STALE_SHAPED_FONT`; an invalid
owner can reject first. The view does not retain the line. Font-system clear and
caller file/policy release preserve an independently owned line and its physical
views. The final line release retires the retained capture and source pins.

Copied values have no implicit ownership behavior. Use explicit
`TextLine.clone()`, `take()`, `release()` and checked weak upgrades. Lifetime
checks remain enabled in optimized builds. These conventions do not imply
compiler-enforced moves, memory safety, shared-thread ownership or OS isolation.

The focused native regression module is
[`tests/platform/windows/shaped_glyphs.c3`](../tests/platform/windows/shaped_glyphs.c3).
Broader script/platform qualification, per-glyph color image classification,
glyph raster APIs, force-width behavior and window integration remain deferred.

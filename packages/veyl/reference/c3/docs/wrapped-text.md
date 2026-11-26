# Wrapped monochrome text raster

`Atlas.prepare_wrapped(utf8, size, width, font = {}, options = {}, max_lines = 0,
alignment = TextAlignment.START)`
returns a copied `WrappedRun { run, plan }`. `prepare_wrapped_runs` substitutes a
FontRun slice for the font argument. Matching `measure_wrapped` and
`measure_wrapped_runs` return the same logical dimensions/plan without allocating
atlas pixels or cache entries. All requests keep the usual checked font source
and thread admission, including cache hits.

The result's `run` goes through the existing `Scene.shaped_run` API for one-color
paint and ordinary clipping. Its atlas coordinates remain valid only until that
atlas is reset; copying the value does not retain pixels or a font owner. The plan
uses the visual row semantics in [wrap planning](wrap-planning.md). A separate
unchanged `ShapedLine` is needed to interpret its cluster ordinals outside the
renderer; the returned plan contains no source strings or native handles.

```c3
text::WrappedRun wrapped = scene.atlas.prepare_wrapped(
    "AB AB", 20, 35, selected_font, text::line_options(28)!!
)!!;
scene.shaped_run(wrapped.run, 12, 10, ui::rgb(0xffffff))!!;
```

The renderer keeps one native unwrapped layout. Each row selects complete source
clusters using a private UTF16 mask; native glyph-description cluster maps select
original glyph IDs, advances and offsets. Contiguous selected glyphs retain their
original advance-prefix origin, with the native RTL sign. Rows translate that
geometry instead of reshaping substrings. The callback validates counts/maps,
finite metrics and offsets, and the complete UTF16 coverage of each selected
cluster. Native descriptions never escape the draw callback.

The private adapter measures the actual ink bounds of every transformed row.
This preserves negative bearings at a new row start, as well as vertical ink
beyond an authored short line box. Whole-line overhang alone cannot establish
those new bounds. The temporary bitmap is sized from the union of row ink and
logical boxes; all rows finish before atlas pixels, cache, strings or placement
change. Failed rows and capacity admission leave existing atlas data unchanged.

Logical width is `min(original_width, width)`. Logical height is the configured
native line height times row count. Ink can extend outside that width or height;
the Scene's clipping policy decides visibility. This includes an oversized first
cluster. An explicit clamp stops adding boundaries while preserving the remaining
original text in the final row, which can overflow. It does not insert an ellipsis.

Bounds remain 2048 UTF8 bytes, 16 font spans, 64 planned rows and a 2048×1024 atlas.
The wrapped cache holds eight entries, keyed by source bytes, size, width, explicit
line limit, copied font/run identities and height/tracking. Native glyph runs over
8192 glyphs reject before pointer traversal. A logically valid request can still
return `TEXT_FULL` when its ink bitmap, string storage or cache exceeds capacity.
Empty wrapped text retains one native-height row without publishing pixels.

This increment handles one-color single physical lines, including mixed fonts and
features. [Responsive mono/font-run labels](responsive-text.md) now use this operation.
[Aligned rich wrapped text](rich-wrapping.md) adds row backgrounds/decorations.
LF paragraphs use the separate paragraph APIs described below. Wrapped editing
geometry and start/end/middle/custom-affix truncation remain subsequent work. Private fake RTL-prefix tests do
not establish actual language/bidi qualification. See [T113 evidence](validation-history.md#validation-t113).

[LF paragraphs](paragraphs.md) now combine these physical-line operations into
hard/empty/trailing lines with global source spans, aligned staged masks and
fractional native phase. Static shaped labels detect LF automatically. Truncation,
wrapped editing and the documented broad qualifications remain open.

# Retained font metrics and glyph queries

`text::TextSystem` owns a bounded retained primary-face query cache. Keep it at a
stable main-thread address, call `init`, and explicitly `clear` or `close`:

```c3
text::TextSystem system; system.init()!;
defer system.close()!!;
text::FontId font=system.font_id(selector)!;
float em=system.em_advance(font,20)!;
text::GlyphId glyph=system.glyph_for_char(font,(input::Scalar)'A')!;
text::GlyphMeasurements metrics=system.glyph_metrics(glyph,15.5f)!;
```

FontId and GlyphId are copied values, with no native pointer or implicit owner.
Service identity, epoch, font index, glyph range, main thread and anchor checks
remain enabled in optimized builds. Clearing expires previous IDs; closing also
releases storage while preserving the guarded service tombstone. Copying an
initialized TextSystem does not move or clone its address-stable ownership.
These conventions do not promise compiler-enforced moves, memory safety,
thread-safe shared ownership, Arc semantics or OS sandboxing.

`font_id` strictly admits a family/weight/slant/stretch/features/source/fallback
selector. It explicitly pins the primary FontFile and fallback policy and opens
one private native face. Exact repeated admission reuses its FontId. Failed face
or metric construction releases staged resources without admitting an ID.
`get_font_for_id` returns an ordinary copied Font selector for existing Atlas,
static/rich/editor/paragraph APIs. The service's own pins keep its sources alive;
copying that selector does not add an owner. Parent FontRegistry storage must
outlive escaped uses and the service's pins. Parent close fails while pins exist.

The service caches copied design FontMetrics, scalar-to-glyph mappings, design
glyph measurements and isolated shaped widths. It admits up to 64 font identities;
each query cache holds 64 entries with bounded replacement. Query-cache eviction
does not expire glyph IDs, which identify the retained face and native glyph
index. Clear/close releases native faces before policy and file pins. No native
query failure is cached as a successful result. No atlas is allocated or mutated
by these query methods.

`font_metrics` returns copied design units. `font_measurements`, `bounding_box`,
`ascent`, signed `descent`, `line_gap`, `cap_height`, `x_height`,
`underline_position`, `underline_thickness`, `baseline_offset` and
`underline_y_offset` expose the selected source formulas. `units_per_em` reads
the cached unit count. Metric sizes accept positive finite fractional pixels up
to 128. Baseline/underline helpers preserve the documented signed formulas;
they do not substitute for a native layout's snapped drawing baseline.

`glyph_for_char` returns a typed primary-face GlyphId or the explicit
`MISSING_GLYPH` fault. `glyph_or_missing` includes glyph zero for diagnostics.
`glyph_metrics` scales cached design bounds/advances to pixels. Bounds use the
existing upward-Y baseline convention. `character_metrics` includes an explicit
`missing` flag and .notdef measurements. Foreign/stale/out-of-range IDs reject
before a native query. This does not make handle values unforgeable.

`typographic_bounds(font,size,scalar)` and `advance(font,size,scalar)` reject a
missing primary glyph. `em_width`/`em_advance` use `m`; `ch_width`/`ch_advance` use
`0`, matching pinned GPUI. These measure those glyphs, rather than defining
one em as a generic font-size constant. Original fixtures deliberately have
different contour widths and advances.

`layout_width(font,size,scalar,options={})` is a separate actual shaping query.
It follows features and fallback mappings, and can differ from the primary
glyph's ideal advance. Its cache key includes the integer size and copied C3
line options, including tracking. It uses the existing strict single-line scalar
admission and 1..128 integer shaping sizes. Full fractional layout/TextStyle,
control characters and wrapped editing are separate work.

This increment supplies the retained metric/isolated-query slice. Full retained
line caches/wrapper services, primary-resolution stacks/aliases, global font
providers, missing-glyph reporting, Window/TextStyle facades and broad language/
DPI/performance/other-platform qualification remain. TEXT-08 remains unearned
until the wider font/text cache scope closes. No audited API percentage is inferred.

Run `tools/check-text-system.ps1` (also `-Unchecked`) for focused real native
queries and ownership. See [T122 evidence](validation-t122.md).

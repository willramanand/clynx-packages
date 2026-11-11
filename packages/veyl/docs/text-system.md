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
line caches/wrapper services, primary-family aliases, global font
providers, missing-glyph reporting, Window/TextStyle facades and broad language/
DPI/performance/other-platform qualification remain. TEXT-08 remains unearned
until the wider font/text cache scope closes. No audited API percentage is inferred.

Run `tools/check-text-system.ps1` (also `-Unchecked`) for focused real native
queries and ownership. See [T122 evidence](validation-t122.md).

## Primary font resolution

`font_id` remains strict. `resolve_font(requested)` first tries the requested
complete selector, then each configured primary fallback in order. It returns the
actual admitted FontId; `get_font_for_id` returns that actual selector, including
the fallback's own weight/slant/features/source/policy. Requested properties are
not imposed on a fallback candidate. This is separate from per-character
`FontFallbacks` mappings inside a native layout.

The initial ten selectors match pinned GPUI order: `.ZedMono`, `.ZedSans`,
Helvetica, Segoe UI, Ubuntu, Adwaita Sans, Cantarell, Noto Sans, DejaVu Sans,
Arial. Family alias expansion follows in a later increment; currently these are
literal names. No default font is installed or bundled by this service.

`set_primary_fallbacks(Font[])` replaces this list with up to 16 complete copied
selectors. An empty list requests strict resolution with `FONT_NOT_FOUND` for
confirmed missing families. `primary_fallback_count` and `primary_fallback(index)`
return copied configuration. Replacement explicitly stages all primary-file and
per-character-policy pins before changing the list. A later invalid candidate or
pin-capacity failure releases staged owners and preserves the previous list.
Caller owners may be released after a successful configuration; registry storage
must still outlive the service. Copying a returned selector adds no owner.

The 64-entry bounded resolution cache distinguishes direct, missing and resolved
fallback entries. An already resolved fallback is usable for its original
request, but is not treated as a directly available stack candidate for another
request. Every public request validates its weak source/policy before consulting
the cache. Cache eviction does not invalidate issued face IDs. Only a successful
native family lookup that confirms absence permits fallback and negative caching.
Native failures, invalid/stale selectors, metric failures and capacity errors
propagate; they are not cached as missing families.

Replacing the stack invalidates resolution entries while retaining admitted
faces and their IDs. `clear` invalidates both face IDs and resolution entries,
but keeps the configured stack and its explicit pins. `close` also releases that
stack. Mutable stack configuration and bounded replacement are documented C3
policies: pinned GPUI constructs its default stack privately and uses a growing
map. Exhausted resolution returns a fault here rather than source Rust panic.
See [T123 evidence](validation-t123.md).

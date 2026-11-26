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
line caches/wrapper services, global font
providers, missing-glyph reporting, Window/TextStyle facades and broad language/
DPI/performance/other-platform qualification remain. TEXT-08 remains unearned
until the wider font/text cache scope closes. No audited API percentage is inferred.

Run `tools/check-text-system.ps1` (also `-Unchecked`) for focused real native
queries and ownership. See [T122 evidence](validation-history.md#validation-t122).

## Primary font resolution

`font_id` remains strict. `resolve_font(requested)` first tries the requested
complete selector, then each configured primary fallback in order. It returns the
actual admitted FontId; `get_font_for_id` returns that actual selector, including
the fallback's own weight/slant/features/source/policy. Requested properties are
not imposed on a fallback candidate. This is separate from per-character
`FontFallbacks` mappings inside a native layout.

The initial ten selectors match pinned GPUI order: `.ZedMono`, `.ZedSans`,
Helvetica, Segoe UI, Ubuntu, Adwaita Sans, Cantarell, Noto Sans, DejaVu Sans,
Arial. Native family alias expansion uses the mapping below. No default font
is installed or bundled by this service.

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
See [T123 evidence](validation-history.md#validation-t123).

## Family aliases and Windows UI font

`font_name_with_fallbacks(name, system)` matches the pinned pure mapping:

| Logical family | Concrete family |
|---|---|
| `.SystemUIFont` | supplied `system` string |
| `.ZedSans`, `Zed Plex Sans` | IBM Plex Sans |
| `.ZedMono`, `Zed Plex Mono` | Lilex |
| Any other spelling | unchanged |

This helper returns borrowed strings. The caller must keep supplied storage
alive; the helper adds no owner, validates no availability, and installs no font.
Mapping is case sensitive. Passing an empty system string returns that empty
string for `.SystemUIFont`, matching the source helper.

The Windows backend expands aliases consistently for installed/bundled family
lookup, file membership, primary metrics, whole/range layouts and per-character
fallback mappings. Public Font values retain their logical family and weak
source/policy identities. Alias and concrete spellings can occupy distinct
FontId/atlas cache entries; alias expansion does not promise ID deduplication.
Existing strict family admission and checked source ownership still apply.

For `.SystemUIFont`, the backend reads `SPI_GETICONTITLELOGFONT` with flags zero,
matching the pinned Windows source. It copies the family into a stable private
process snapshot on first alias use. No window, font installation, setting change
or input injection is involved. Failed, empty, malformed UTF16 or invalid family
values use Segoe UI. A full 32-unit native field is bounded without an extra read.
Valid Unicode is converted strictly to copied UTF8.

Strict malformed-value rejection and the explicit Segoe UI fallback are C3
policies; pinned Rust uses lossy UTF16 conversion. The snapshot does not refresh
when OS preferences change, and TextSystem.clear does not refresh it. Live font/
preference generations and broader provider services remain separate work.
The common mapping is portable; macOS/Linux native adapters remain unimplemented.
See [T124 evidence](validation-history.md#validation-t124).

## Retained line owners

`layout_line` and typed `layout_line_runs` now return explicit owned TextLine
resources with copied source/font/cluster metadata and retained original native
geometry. Line owners survive font-cache clear; service close rejects outstanding
lines before mutation. See [ownership and queries](retained-lines.md). Frame
caching, retained-line painting and full glyph/Window facades remain separate.

The separate [LineCache owner](line-cache.md) adds bounded current/previous-frame
unwrapped line reuse, checked usage indices and lazy font-epoch refresh. Close the
cache before the service; independently returned lines can outlive cache closure.
Wrapped caches, retained-line painting and wider Window/provider services remain.

[WrappedLine](wrapped-lines.md) adds independent original-line ownership, copied
row plans and source width/size helpers. Font clear preserves wrappers; service
close preflights them before line/font state. Wrapped frame-cache integration
and broader row/paint/Window services remain open.

Wrapped frame-cache entries now share original shaping through clamp-aware keys,
dual usage indices and staged [cross-layer publication](line-cache.md). Force-width
glyph adjustment and wider row/paint/Window/provider services remain open.

[Explicit font collections](font-sets.md) now supply aggregate/system selectors
through the same metric/layout/line/fallback source contracts. File and set weak
identity participate in cache keys. A [configured service provider](font-provider.md)
now supplies provider-first family resolution, immutable fallback snapshots and
staged epoch replacement. [Copied-byte/file additions](font-loading.md) now extend
that provider atomically. [Available-family snapshots](font-names.md) now copy a
sorted unique installed/provider union with independent explicit ownership.

[Retained monochrome atlas painting](retained-text-paint.md) now borrows original
line/wrapper layouts and stored row plans for full/crop/wrapped output without
reshaping. Full row/physical glyph/styled-color/reporting/Window services remain.

[Wrapped geometry](wrapped-geometry.md) now adds explicit caret affinity, native
intracluster queries, aligned visual-row hits and bounded selection projection.
Full physical glyph/runs/force-width/styled-color/reporting/Window services remain.

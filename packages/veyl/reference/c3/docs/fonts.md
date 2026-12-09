# Copied font selectors

`text::Font` selects a family, weight, slant and stretch from the system or an
explicit bundled font file. It is
a bounded C3 value containing its own UTF8 family bytes; copying it does not
retain a native object. `text::font("Arial", 700, text::Slant.ITALIC)` validates
and copies the name. Families hold at most 127 UTF8 bytes, weights range 1–999
(zero canonicalizes to 400), and stretch ranges from ultra-condensed to
ultra-expanded. An all-zero selector canonicalizes to Segoe UI, normal/400.
The default family is currently a Windows policy, not a cross-platform promise.

Use the returned value with `Element.font(selector)` after `shaped_label` or an
editable description. The frame copies it before layout. Existing calls without
a selector keep their defaults. `Atlas.prepare`, `prepare_region`, `measure`,
`caret`, `hit_text` and `selection_regions` accept an optional final Font argument.
Use the same selector for rendering and geometry queries. Committed editable
snapshots retain the selected value for pointer placement and caret geometry.

Windows resolves the primary family explicitly against the DirectWrite system
collection. A missing primary family returns `TEXT_FAILED`; it does not silently
replace the requested family. DirectWrite family lookup is case-insensitive;
our cache keys preserve the exact UTF8 family spelling. Character fallback and
nearest-face matching/simulation remain DirectWrite behavior. These are distinct
from primary-family existence. See Microsoft's [family lookup contract](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritefontcollection-findfamilyname)
and [text format contract](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritefactory-createtextformat).

Atlas identity includes family, weight, slant and stretch as well as text, size
and requested crop. Copied text bytes can be shared between font-specific runs.
Invalid selectors and missing-family failures leave the current atlas and
committed frame intact. Native collections/formats/layouts are scoped and released
explicitly; no native font pointer enters the public API.

## Bundled font files

`FontRegistry` owns checked main-thread font resources. Keep its storage at a
stable address until every handle/selector use ends. Initialize it with `init`,
then load a font with `text::font_bytes(&registry, bytes)`. Loading copies the
input once: a caller can clear or release its input buffer after success. For
immutable bytes that live for the rest of the process, such as `$embed`
constants, `text::font_static_bytes(&registry, bytes)` loads without any copy.
The platform text service may keep reading those bytes after every `FontFile`
and the registry are released. Windows checks that the bytes lie in committed,
image-backed read-only memory and rejects heap/stack buffers with
`INVALID_FONT_FILE`; that narrows misuse but does not prove lifetime (a module
can still unload), so it is no memory-safety guarantee. Use `font_bytes` for
buffers. On Windows both paths hand DirectWrite an owner object, so DirectWrite
borrows the bytes instead of keeping a second copy. The current
limit is 16 MiB per file; malformed/empty/oversized input rejects. Windows uses
a private per-file DirectWrite in-memory collection and does not install a system
font. Since T121, its independently owned loader registration uses the shared
text/fallback factory context so native in-memory fallback targets can resolve.
This path needs DirectWrite 5 (Windows 10 build 15063 or newer); failure to obtain
that interface returns `INVALID_FONT_FILE` rather than silently substituting fonts.

The returned `FontFile` is an explicit owner. Assignment aliases its lease.
`clone()` acquires an independent lease; `take()` clears a source; `release()`
retires a lease. `dispose()` supports explicit deferred cleanup. `downgrade()`
returns a checked `WeakFontFile`; `upgrade()` is fallible. Closing a registry with
owners fails. Closed registry storage remains a tombstone and must still outlive
escaped uses. These conventions do not provide compiler-enforced moves or memory
safety for arbitrary storage destruction.

`family_count()` and `copy_family(index, output)` enumerate copied UTF8 names,
preferring en-US then the first available localized name. `select(family, weight,
slant, stretch)` returns a Font referring to that resource. A selector is a
borrowed weak identity: copying it into an element, entity or committed field does
**not** retain the FontFile. Keep an owner alive while using the selector. Checked
admission and every atlas operation, including cache hits, reject retired sources.
Temporary native layouts acquire an independent owner until native layout and
format teardown completes. Atlas pixels remain copied data.

The complete source registry/slot generation participates in atlas identity.
Loading two different files with identical family names cannot share glyph runs;
retiring and reloading a slot cannot revive a prior selector. A custom collection
cannot silently use a same-named installed primary family. Character fallback
remains DirectWrite behavior. Missing requested family selection rejects early;
manually edited selectors also fail native lookup without partial publication.

One FontFile currently describes one input file, including its collection faces.
Combining several independent files into a pack, WOFF unpacking, explicit fallback
lists, variation axes, the full rich-text/Style facade and wrapping
remain. Copied [OpenType features](font-features.md) now flow through atlas/paint
and editor geometry. Bundled production Geist/Manrope/Cormorant font assets and their
licenses have not been added; the tests use original rectangle fonts.
Copied [mixed-font runs](font-runs.md) support static labels and matching
atlas/geometry queries. [Styled text](styled-text.md) adds per-run colors,
backgrounds and solid underline/strike. [Analytic wavy underlines](underlines.md)
and explicit exclusion spans now execute at 1x; automatic ink discovery remains.
[Line options](line-options.md) control pixel line height and signed tracking
across static/rich labels and editor geometry; tracking is an original extension.
[T96 evidence](validation-history.md#validation-t96) and [T97 evidence](validation-history.md#validation-t97) cover
portable values/provider lifetime and actual DirectWrite CPU execution. Live
visual review and other-platform text backends remain unqualified.

## Font and glyph measurements

`Atlas.font_metrics(font = {})` returns copied design units: units per em, ascent,
signed descent, line gap, underline position/thickness, cap/x heights and the
font-wide bounding box. `FontMetrics.at_size(pixels)` scales into copied
`FontMeasurements`, accepting positive finite sizes up to 128px, including
fractional sizes. Invalid units/signs/bounds, nonfinite values and scaled overflow
reject. Copied results remain usable after their source font is released.

The signed convention and formulas follow pinned GPUI. Descent is negative and
font/glyph boxes use baseline design coordinates with upward Y.
`FontMeasurements.baseline_offset(line_height)` computes
`(line_height - ascent - descent) / 2 + ascent`; `underline_y_offset` adds
`descent * 0.618`. These preserve the upstream contract. They do not yet change
element painting by themselves. Line options separately use actual natural line
metrics for centered line-height painting and solid decorations.

`Atlas.character_metrics(scalar, pixels, font = {})` returns a copied primary-face
glyph index, ideal horizontal advance and typographic bounds. An unmapped valid
scalar explicitly returns `missing = true`, glyph zero and .notdef measurements;
there is no hidden fallback. Glyph indices are diagnostic values, not owning
handles. Space can have advance with empty bounds. Contextual shaping can differ
from an individual character's ideal advance; use `Atlas.measure` for line width.

Queries obey atlas thread/source guards and do not publish runs/pixels. Native
face references remain scoped. [T98 evidence](validation-history.md#validation-t98) records execution
and independent SDK structure checks. Full retained text services/cache/fallback,
rich runs and other-platform text remain incomplete.

[Explicit fallback policies](font-fallbacks.md) now provide copied ordered named
or bundled families, checked borrowed Font selectors and scoped policy/file pins.
Primary metrics stay separate from shaped fallback resolution. Full text services,
metric/cache facades and broad qualification remain.

[Retained metric queries](text-system.md) now provide checked FontId/GlyphId
epochs, explicit face/file/policy ownership, copied cached design metrics and
fractional/em/ch/baseline helpers. Actual shaped width remains separate from
primary glyph advance; full retained line/provider/resolution services remain.

`TextSystem.resolve_font` now supplies an explicit separate primary-resolution
path: ordered full-selector candidates, direct/missing/resolved cache entries
and transactional copied stack configuration with explicit pins. Strict Atlas
and `font_id` family admission retain their existing behavior. Only confirmed
native absence triggers resolution fallback. See
[primary resolution](text-system.md#primary-font-resolution) and
[T123 evidence](validation-history.md#validation-t123). Family aliases and wider line/provider
services remain; TEXT-08 is still unearned.

The [family alias mapping](text-system.md#family-aliases-and-windows-ui-font)
now covers `.SystemUIFont`, current Zed names and legacy Plex names. Windows
membership/selection/metrics/ranges/fallbacks share expansion; public selectors
keep logical names and checked weak identities. No alias installs or bundles a
font. UI preferences are a copied first-use snapshot; live updates remain open.

[Retained line owners](retained-lines.md) now pin copied font selectors and the
original native layout across font-ID clear. Typed FontId runs retain mixed file/
feature/fallback geometry. Public snapshots/selectors remain copied values; they
add no implicit owner. Frame cache/painting and broader font services remain.

[FontSet](font-sets.md) adds immutable aggregate families/styles and read-only
installed collection snapshots. Existing FontFile selectors remain supported;
weak file and set sources are mutually exclusive. Explicit typed source pins now
cover all existing metrics/layout/fallback/retained/stack paths. Caller file owners
can release after set construction while the set retains their loader lifetimes.

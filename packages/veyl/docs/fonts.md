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
input: a caller can clear or release its input buffer after success. The current
limit is 16 MiB per file; malformed/empty/oversized input rejects. Windows uses
an isolated DirectWrite in-memory collection and does not install a system font.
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
lists, OpenType features/axes, rich runs, wrapping, tracking and configurable line
height remain. Bundled production Geist/Manrope/Cormorant font assets and their
licenses have not been added; the tests use original rectangle fonts.
[T96 evidence](validation-t96.md) and [T97 evidence](validation-t97.md) cover
portable values/provider lifetime and actual DirectWrite CPU execution. Live
visual review and other-platform text backends remain unqualified.

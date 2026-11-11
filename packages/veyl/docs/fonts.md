# Copied font selectors

`text::Font` selects an installed system family, weight, slant and stretch. It is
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

Bundled fonts, registration from memory/files, explicit fallback lists, OpenType
features/axes, rich runs, wrapping, tracking and configurable line height remain.
This slice does not yet deliver the bundled Geist/Manrope/Cormorant typography
required by the two proof applications. [T96 evidence](validation-t96.md) covers
portable values and actual DirectWrite CPU execution; live visual review and
other-platform text backends remain unqualified.

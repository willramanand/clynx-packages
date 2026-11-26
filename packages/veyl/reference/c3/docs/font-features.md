# OpenType font features

Font selection now contains copied `FontFeatures`: at most 16 ordered
`FontFeature` values, each a four-byte ASCII alphanumeric tag and a uint parameter.
`text::feature(tag,value=1)` validates a pair; `text::font_features(entries)` copies
the list; `Font.with_features(features)` returns a canonical font value. An empty
list keeps the native defaults. These values neither own native objects nor retain
the borrowed FontFile source of a font selector.

```c3
text::FontFeature[2] entries={text::feature("kern",0)!!,text::feature("tnum",1)!!};
text::Font selected=text::font()!!.with_features(text::font_features(entries[..])!!)!!;
// Pass selected through shaped_label/text_field .font(selected), or Atlas APIs.
```

Unsupported but well-formed tags pass through to the native font engine; whether
they change shaping depends on the font. Values use the full uint range. Order
and duplicates are preserved, matching GPUI's underlying pair list. `value(tag)`
returns the first matching parameter, or FEATURE_ABSENT. `calt_enabled()` similarly
returns the first calt parameter compared with 1, or FEATURE_ABSENT when missing.
`copy_entries` writes copied values only when caller output capacity is sufficient.
Canonicalization clears unused storage; malformed active entries/counts reject.

The pinned GPUI `disable_ligatures()` helper sets only `calt=0`. Standard `liga`
and contextual `clig` ligatures remain separate features. To disable all three,
specify each zero explicitly. On Windows, the adapted GPUI policy appends default
liga/clig/calt entries enabled at 1, with any explicit zero of those tags disabling
the corresponding default. Other/nonzero pairs are added in input order first.
With duplicates, the first-pair lookup is an input inspection operation and can
differ from the final platform policy; no hidden deduplication is performed.

Feature lists participate in font and atlas identity. Label measurement/raster,
caret positions, hit testing and selection geometry all open the same selected
native typography. Frame descriptions copy the canonical values, so changing a
caller array/value after admission does not change the staged style. Invalid
features reject before cache hits, empty-run culling and publication. A failed
frame retains the prior committed text/geometry/identity.

DirectWrite feature tags, structures, COM pointers and method slots stay private.
Typography spans the complete UTF16 layout and releases its references with the
layout, including failed creation/add/set paths. Font/glyph design-metric APIs
continue to report nominal face metrics; a base scalar-to-glyph lookup is not a
feature-shaped run. See Microsoft's
[typography feature method](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritetypography-addfontfeature)
and [layout range method](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritetextlayout-settypography).

`tools/check-typography.ps1 [-Unchecked]` executes focused value checks and actual
DirectWrite shaping/raster/geometry tests without opening a window or requesting
a GPU device. The original GSUB font has calt/ss01 substitutions with independently
known advances; it contains no third-party outlines. Bounded [styled static spans](styled-text.md)
and [line options](line-options.md) now execute. Full retained/inherited/wrapped
text, automatic ink discovery, explicit fallback/variation axes, color glyphs and portable
text backends remain open. No broad visual/performance/DPI/IME qualification is
implied by these focused checks. See [T107 evidence](validation-history.md#validation-t107).

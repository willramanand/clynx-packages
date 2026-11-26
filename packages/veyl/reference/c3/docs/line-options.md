# Line height and tracking

`text::LineOptions` is a copied value with `height` and `tracking` floats.
`text::line_options(height = 0, tracking = 0)` validates both: height is finite
0–1024px, tracking is finite −128–128px. Zero height keeps the existing natural
line height. Negative zero canonicalizes to positive zero; NaN/infinity reject.
Font size remains the existing common integer 1–128px.

Pass options as the final argument to atlas preparation/measurement and caret,
hit or selection queries. This includes monochrome, cropped font-run and styled
paths. For example:

```c3
text::LineOptions options = text::line_options(32, 0.5)!;
text::Run run = atlas.prepare("Hello UI", 20, face, options)!;
text::Caret caret = atlas.caret("Hello UI", 20, 6, face, options)!;
```

Elements accept `.line_height(32).letter_spacing(0.5)` after a shaped label,
styled label or text field. These settings apply to that text description;
parent style inheritance/refinement is not yet implemented. Frame captures the
copied values, and committed fields retain them for pointer/caret/candidate
geometry. Bitmap labels reject nondefault options. Empty prepared text retains
an explicitly requested height without allocating glyph masks.

An explicit line height changes the line box, not glyph size. The baseline is
centered using `natural_baseline + (height - natural_height) / 2`, following the
pinned GPUI line-painting policy. Windows applies uniform native line spacing.
Ink outside a short line box remains in the atlas overhang; callers choose
clipping. Native hit-test glyph metrics keep natural font height, so the private
backend normalizes explicit-height carets and selections to Y=0/height and uses
the requested line box for the hit's inside flag. Closest byte positions still
come from native shaping. Thus a line box can be smaller than visible glyph ink.

Styled backgrounds use the line box. Decorations keep the natural ascent/descent:
underline Y is the new baseline plus natural descent ×0.618; strike Y is natural
ascent ×0.25 plus the new baseline ×0.5. Extra leading does not become font descent.
Fractional height and tracking are accepted and retained by geometry.

Tracking is an original extension for the supplied design systems, not a claim
that pinned GPUI exports a letter-spacing API. Windows uses optional
IDWriteTextLayout1 character spacing: zero leading, requested reading-order
trailing spacing and zero minimum advance, across the complete UTF16 line.
Trailing spacing also affects the final character. Strong negative tracking
can collapse advances to zero while glyph ink remains. Native shaping determines
complex-cluster behavior; CSS/grapheme/script parity is not claimed. Missing
optional interface support fails instead of silently dropping the setting.

Both options participate in monochrome/rich cache identity. Validation occurs
before cache/empty/native publication. Layout/font/effect ownership is unchanged;
the optional interface reference is scoped, including nonnull error outputs.
Invalid/native/capacity failures preserve the atlas or committed frame. Valid
heights can still exceed raster headroom: the existing texture needs padding
and overhang, and has a fixed 1024px height.

This is pixel-valued line control, not the full GPUI TextStyle/rem/proportional
default/refinement facade. [Wavy drawing and explicit exclusions](underlines.md)
are available at 1x; automatic ink discovery, wrapping/truncation,
color glyphs, fractional font size, other-platform text and broad qualification
remain. Tracking adds no separate GPUI checklist point. See
[T110 evidence](validation-history.md#validation-t110), Microsoft's
[uniform line-spacing contract](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritetextformat-setlinespacing)
and [character-spacing contract](https://learn.microsoft.com/en-us/windows/win32/api/dwrite_1/nf-dwrite_1-idwritetextlayout1-setcharacterspacing).

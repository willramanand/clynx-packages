# Aligned rich wrapping

`Atlas.prepare_wrapped_styled(utf8, size, width, styles, options = {}, max_lines = 0,
alignment = TextAlignment.START)` returns `WrappedStyledLine { line, plan }`.
Its `line` is an ordinary `StyledLine` for `Scene.styled_run`. The matching
`measure_wrapped_styled` returns logical dimensions and a plan, with no raster
layers, rectangles or atlas publication. Mono/font-run wrapped APIs now accept
the same optional final alignment argument.

Static `Element.styled_label(...).text_wrap()` uses this operation after final
layout. `.text_align(TextAlign.START/CENTER/END)` aligns each row inside the actual
content width. It also works for monochrome/font-run wrapped labels. No additional
whole-block alignment shift is applied. These names select physical left, center
and right offsets; they do not claim logical RTL paragraph alignment.

```c3
frame.add(parent,
    el::box((el::Key)2, 0).height(el::content())
        .styled_label("Styled text", 20, spans)
        .text_wrap().text_align(el::TextAlign.END).line_height(28)
)!!;
```

Alignment follows pinned GPUI: zero for START, `(available_width - row_width)/2`
for CENTER and `available_width - row_width` for END. Oversized rows receive a
negative offset. `row_alignment_offset` exposes the checked copied-value formula.
Logical width remains the smaller of original advance and requested width; moved
ink can extend outside it. Native row ink measurements include those shifts, so
clipping decides what is visible.

The whole native layout retains font/feature spans and rich paint-boundary shaping.
Each layer selects both its existing drawing effect and complete original row
clusters. Backgrounds and decorations use the same row transforms. A style applying
only to part of a shaped glyph is ignored for that glyph: the leading source
index chooses the style, matching GPUI's partial-glyph rule. For example, a
background-only change between A and B does not split an AB ligature. The same
leading-glyph background rule now applies to ordinary unwrapped rich text.

Matching wavy underline styles join across font/foreground/background spans within
each connected row. They never join different rows; each row retains its own phase.
Backgrounds paint first, glyph layers next, decorations last. Solid underline,
strike, line height and tracking remain copied values. Authored `line_height`
provides predictable boxes. With natural height, the pinned next-up font sizes
used at paint boundaries can introduce tiny native metric changes; existing ceil
measurement can turn such a difference into another layout pixel. This increment
does not supply the full inherited/snapped GPUI TextStyle defaults.

All geometry and every layer/row bitmap finish before atlas pixels, strings,
placement or cache entries publish. Width, explicit clamp, alignment, options and
all copied styles participate in the eight-entry rich wrapped cache. Source-font
admission is checked even on hits. Copying results retains no font owner or pixel
storage; atlas coordinates expire on reset. Empty requests need no raster cache
entry. Capacity remains 2048 UTF8 bytes, 16 glyph groups, 64 rows, 128 paint
rectangles and a 2048×1024 atlas; combinations can exhaust geometry or texture
capacity before reaching every other bound.

Measurement callbacks and measurement-only trees create no raster cache entries.
Frame/erased descriptions capture styles and alignment before later use. Wrapped
editing remains rejected. Remaining paragraph controls, start/end/middle/custom-affix
truncation, complete retained TextStyle/Window facades and broad language/bidi,
DPI, accessibility, other-platform and performance qualification remain open.
See [executed checks](validation-history.md#validation-t115).

[LF paragraphs](paragraphs.md) now combine these physical-line operations into
hard/empty/trailing lines with global source spans, aligned staged masks and
fractional native phase. Static shaped labels detect LF automatically. Truncation,
wrapped editing and the documented broad qualifications remain open.

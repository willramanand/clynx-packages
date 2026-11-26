# Responsive static overflow and visible line limits

Static shaped mono, font-run and rich labels accept copied overflow controls:

```c3
el::Element title=el::box(key,0).height(el::content())
    .shaped_label("A long title",20,color)
    .text_overflow(text::text_overflow()!!);

el::Element summary=el::box(other_key,0).height(el::content())
    .styled_label(body,20,styles)
    .text_wrap().line_clamp(2)
    .text_overflow(text::text_overflow(text::TruncateFrom.END,"…")!!);
```

`text_overflow(from, affix)` creates a checked value with at most 128 UTF8 affix
bytes. END, START and MIDDLE use the [selected source rules](truncation.md).
The value owns its copied affix bytes, not a native resource. A zero-initialized
`TextOverflow` disables truncation; an enabled empty affix removes text without
inserting characters. `line_clamp(0)` disables the row limit; 1..64 enables it.
The limit also works without an overflow affix. Set these controls after the
label factory, which clears previous wrap/overflow/clamp metadata.

Bitmap labels and editable/composing fields reject these static controls.
Invalid counts, enum values, UTF8, controls and forged storage lengths reject
before Frame capture. Frames and owned heterogeneous descriptions capture the
affix/direction/count as values, alongside the existing copied text/style spans.
Font selectors remain checked weak identities requiring live source owners.

Intrinsic measurement starts from the original source without truncating it.
Known or definite available widths trigger fresh native truncation and subsequent
measurement, with no raster/cache publication. A known zero width remains a real
constraint. Final preparation repeats the decision at the actual content width.
Each pass starts from the captured original bytes, so widening a previously
truncated label restores text instead of reusing a shortened intrinsic value.
Measurement-only sample trees retain geometry without publishing mask pixels.

When wrapping and a line limit are both enabled, the source wrapped truncation
algorithm supplies the output. Otherwise the honest physical-line shaped-fit
guard precedes flat truncation. For an available-width probe with a limit, its
flat budget follows GPUI's width×count rule; a known/final width is used directly.
The result can still overflow because of mixed fonts, shaping or an overwide
affix. Each row receives START/CENTER/END alignment at actual content width, and
limited static text clips to its content box. This is an explicit C3 painting
policy for these controls; it does not change ordinary labels.

## Global paragraph row policy

All six paragraph prepare/measure APIs accept a final `max_lines=0` argument.
The paragraph cache includes it. `ParagraphPlan.clamped` reports omitted rows or
stopped soft wrapping; `physical_count` retains the total source LF line count.
`physical_lines(value, limit=0)` similarly returns a bounded visible prefix plus
`total` and `clamped`. Without a limit, the existing 64-row capacity fault remains.

This global hard-plus-soft row bound is original C3 behavior. The pinned GPUI
`shape_text` passes a soft-wrap budget between physical lines and counts wrap
boundaries rather than all physical rows. C3 deliberately counts every visible
physical or soft row against the explicit limit. It omits later physical lines,
including blank trailing lines that correctly received no truncation affix.

On the last permitted soft row, original shaped overflow remains in that row,
following the existing wrap plan; it is not reshaped or dropped to make a false
fit promise. The content clip controls visible overflow. Hidden physical lines
emit no glyph layers, backgrounds or decorations. Source fonts/styles still
undergo fresh checked admission, including spans outside the visible prefix.
All visible masks and geometry stage before destination atlas publication.

`Atlas.truncate_paragraph/_runs/_styled` expose the non-wrapped LF decision:
honestly shape each physical line and preserve the source if every one fits;
otherwise apply the source flat scalar-width algorithm over the LF text. These
return copied output/spans and do not publish pixels. Single-line APIs retain
their strict no-LF contract.

Limits remain 2048 source/output bytes, 16 font/style spans/groups, 64 visible
rows, 128 paragraph paint rectangles and the shared atlas. Limited labels use
the eight-entry paragraph cache. An overwide retained final row can exceed a
bitmap/atlas capacity; this returns a fault and aborts the staged Frame. The
committed identity, paint, atlas and input state remain intact. Internal overflow
scratch is explicitly freed and large preparation results stay outside recursive
tree traversal; no implicit destructor, retained selector or compiler move is
implied.

Full inherited TextStyle/Window defaults, wrapped editing, other text controls,
grapheme-aware truncation, broad Unicode/bidi, DPI, accessibility, performance and
other-platform qualification remain separate. See [T119 evidence](validation-history.md#validation-t119).

# Responsive shaped labels

`Element.text_wrap(enabled = true)` opts a shaped static label into wrapping at
its final content width. It also works with copied FontRun spans. The flag is a
copied C3 value captured by Frame admission and erased descriptions. Existing
labels keep their previous behavior until opted in; `text_wrap(false)` disables
wrapping. Selecting a bitmap label clears the flag.

```c3
frame.add(parent,
    el::box((el::Key)2, 0).height(el::content())
        .shaped_label("A long label", 20, ui::rgb(0xffffff))
        .font(selected_font).text_wrap()
)!!;
```

The default Taffy path first obtains natural native text dimensions without
rasterizing. Its measurement callback selects a known content width, otherwise a
definite available width, otherwise the natural unwrapped width. This follows
the selected pinned GPUI TextLayout measurement decision. Min/max-content probes
without known/definite width remain unwrapped. Definite widths clamp nonnegative
and no larger than the natural advance. Known zero is preserved.

These probes call the native wrap measurement API and never publish atlas pixels
or cache entries. After the final layout solve, the label prepares one original-
shape wrapped raster at its actual padded content width. The same font spans,
features, line height and tracking reach measurement and paint. Measurement-only
trees used for virtual-list sampling also avoid raster work. The implementation
currently repeats native geometry work across probes; it makes no performance or
incremental text-cache qualification claim.

`height(content())` lets row count determine flow height; fixed heights continue
to behave as authored. Resizing recomputes width/rows while keyed identities stay
stable. Percentage widths, padding, explicit zero, natural self sizing, flex shrink
with authored minimum constraints and mixed own-text/child content use the same
path. Scroll extents and hit rectangles use final layout bounds. Existing node/
ancestor clipping controls ink overflow. Transparent atlas margins can extend a
paint quad beyond the text origin without extending the node's hit rectangle.

Wrapping supports shaped static mono/font-run and rich labels, with START/CENTER/
END text alignment applied to each row. Bitmap text and wrapped editing reject.
See [rich wrapping](rich-wrapping.md) for row style/geometry and capacity rules.
Font-source owners must remain live through native admission, including Frame
rebuilds. Failed measurement/raster/capacity work leaves the committed scene,
identity and input state unchanged.

The [wrapped atlas](wrapped-text.md) bounds still apply: 2048 UTF8 bytes, 16 font
spans, 64 rows, eight wrapped cache entries and a 2048×1024 mask atlas. The line
operations are combined by the LF paragraph path described below. Wrapped editing
geometry and start/end/middle/custom-affix truncation remain. See
[executed checks](validation-history.md#validation-t114). Full bidi/language,
DPI, accessibility, other-platform and performance qualification remain separate.

[LF paragraphs](paragraphs.md) now combine these physical-line operations into
hard/empty/trailing lines with global source spans, aligned staged masks and
fractional native phase. Static shaped labels detect LF automatically. Truncation,
wrapped editing and the documented broad qualifications remain open.

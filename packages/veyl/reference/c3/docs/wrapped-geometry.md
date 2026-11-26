# Original wrapped text geometry

WrappedLine now projects caret, hit and selection queries through its stored visual
rows while reusing the original native layout. Public results are copied C3 Caret,
TextHit and Regions values. Queries do not reopen/configure a layout, reshape text,
recompute wrapping or modify the atlas.

```c3
text::Caret before=wrapped.caret(byte_offset)!;
text::Caret after=wrapped.caret(byte_offset,text::CaretAffinity.DOWNSTREAM)!;
text::TextHit hit=wrapped.hit_text(local_x,local_y)!;
text::Regions selection=wrapped.selection_regions(start_byte,end_byte)!;
```

Source positions are UTF8 byte boundaries. UPSTREAM (the default) chooses the
logical preceding cluster's trailing edge at a cluster boundary; DOWNSTREAM
chooses the following cluster's leading edge. At a wrap boundary these can be
different rows. Inside a shaped cluster, the original native caret query supplies
its position, preserving native ligature behavior. Start/end boundaries fall back
to the available first/last logical cluster. Native caret height is preserved.

All three methods accept an optional TextAlignment (START/CENTER/END). They use
the same requested container width, signed alignment offset and row origins as
retained atlas painting. A clamped final row keeps its complete overflowing
geometry; an explicit Scene clip controls visible bounds. Zero-width wrapping
still preserves whole clusters. Disabled wrapping keeps one original row.

Hit coordinates are local to the wrapped result. The query chooses a visual row
from the original line height, translates x into the original layout and returns
the native nearest UTF8 position. Outside horizontal edges return that row's
nearest visual edge. Outside vertical bounds use the nearest row with inside=false.
Row selection compares the exact float origins used by painting; division/cast
rounding cannot move an adjacent point into the wrong row or past the final row.
The inside flag refers to actual row geometry, including overflowing clamped rows,
and does not impose a caller's separate clip. Empty rows return offset zero and
inside=false.

Selection queries retain the original native range semantics, including partial
ligatures. Native rectangles are intersected with each visual row and translated
to row/alignment coordinates. At most 64 copied rectangles are returned; overflow
fails TEXT_FULL instead of returning a truncated selection. Empty selections return
no rectangles. Invalid byte positions, affinity/alignment values or nonfinite hit
coordinates fail explicitly; native query failure returns TEXT_FAILED.

The wrapper is borrowed. Original lines and sources remain explicitly pinned by
its owner, so font cache clear and caller original-line release preserve queries.
Parent service/source registry headers must outlive escaped owners and weak values.
Existing optimized thread/anchor/provenance/stale checks apply. This does not add
implicit retention or compiler-enforced moves.

The projection follows the existing stored visual-row wrapping model. Focused
native RTL/Unicode cases do not establish broad complex-script/DPI/IME/editor or
other-platform qualification. See [T134 evidence](validation-history.md#validation-t134).

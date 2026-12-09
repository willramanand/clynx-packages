# LF paragraphs

Static shaped labels now recognize LF hard breaks, including styled labels and
copied FontRun spans. No extra builder flag is needed. `text_wrap()` additionally
wraps each physical line at its content width. Without it, hard lines retain
their original advances. START/CENTER/END text alignment applies independently
to each visual row. Leading, consecutive and trailing empty lines remain line
boxes; LF bytes are consumed from source style lengths without shaping glyphs.

```c3
frame.add(parent,
    el::box((el::Key)2, 0).height(el::content())
        .shaped_label("First line\n\nAnother line", 20, ui::rgb(0xffffff))
        .font(selected_font).text_wrap().line_height(28)
)!!;
```

`Atlas.prepare_paragraph`/`measure_paragraph` take `(utf8, size, width, font = {},
options = {}, wrap = true, alignment = TextAlignment.START)` and return a copied
`ParagraphRun { run, plan }`. The `_runs` variants replace the font argument with
a FontRun slice. `_styled` variants accept TextRun slices and return a
`StyledParagraph { line, plan }`; use ordinary `Scene.shaped_run` or
`Scene.styled_run` for painting. Measurements return dimensions/row plans without
raster pixels or cache publication. Wrapped editing is still single-line only.

`paragraph_runs` and `paragraph_styles` validate full UTF8 byte coverage, including
LF. Existing single-line factories keep their previous contract. The checked
`paragraph_slice_runs/styles` helpers clip copied spans to scalar-aligned physical
line ranges, retaining font features, paints, decorations and checked weak source
identities. All font owners/registry storage must remain valid during admission,
including cache hits. Frame and erased descriptions copy text/styles before later
layout. Caller-carried hard-line metadata is recomputed at admission.

`ParagraphPlan.rows` contains at most 64 global visual rows. `start/length` identify
the physical line's original UTF8 byte range, excluding LF. `physical` is its
ordinal. `first/last` are visual cluster ordinals relative to that line's shaped
snapshot; they are not a global logical byte range. `y/height` describe the line
box, `origin/width` its unwrapped row geometry and `offset` its alignment shift.
The plan owns no source string, font, layout or pixels. Atlas run coordinates
remain valid only until reset; copying retains no owner.

The implementation stages physical lines through the existing whole-line shaper
and wrapped glyph filter. It then combines monochrome masks into one atlas run or
rich masks into their global copied glyph groups, retaining row paint geometry.
LF-only styles emit no glyph layers. Every physical line, row, effect, rectangle
and final placement finishes before any destination atlas pixel, cache, string or
placement changes. A late line/layer or capacity failure leaves the previous
destination data and committed Frame unchanged.

Fractional line-box heights retain their global native raster phase. Each staged
line draws with its fractional Y component, then combines at an integer texture
offset; later lines are not rounded to whole pixels. Explicit pixel line height
provides uniform predictable rows. Natural height remains measured independently
per physical line, and the full inherited/snapped GPUI TextStyle defaults remain
future work.

Limits are 2048 UTF8 bytes, 16 source font/style spans, 64 total visual rows, 16
output glyph groups, 128 paragraph paint rectangles, eight paragraph cache entries
and the shared 2048×1024 atlas. A logically valid request can exceed bitmap or
paint capacity. A paragraph containing only empty lines needs no mask bitmap, so
its line boxes can exceed atlas pixel height. The retained piece/composition
staging budget is 64 MiB, plus the scratch atlas, metadata and ordinary per-line
raster temporaries. This is a bounded implementation, not measured memory/startup
or performance qualification. Native layouts are scoped to individual line calls.

An ordinary-stack regression also removes redundant large shaped-value copies
from internal wrapping validation. Final text preparation lives outside recursive
tree traversal so large copied results are not reserved at every nesting level.
The maximum supported descriptor depth executes in checked and optimized unchecked
builds without increasing process stack limits.

This increment supports LF separators. CR/CRLF, tabs, Unicode paragraph separators,
wrapped editing/caret movement, truncation and full retained TextStyle/Window
facades remain open. Broad language/bidi, DPI, accessibility, other-platform,
overlapping-ink fidelity and performance/release qualification remain separate.
See [executed checks](validation-history.md#validation-t116).

T119 adds a final `max_lines=0` parameter to each prepare/measure API and explicit
`ParagraphPlan.clamped` metadata. A positive limit bounds all visible hard/soft
rows, preserves the original physical total and retains overflow in the final
soft row. Hidden physical lines emit no pixels/paint. This global row policy is
original C3 behavior; see [source differences and API](responsive-overflow.md).
The unlimited bounded-row contract and existing cache/ownership checks remain.

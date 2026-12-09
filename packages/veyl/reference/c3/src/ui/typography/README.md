# Typography authoring

`ui::typography` adapts the selected `TextStyle`, `TextStyleRefinement`, and `Styled` typography helpers from GPUI f0d896f2c18a543335eb155f729d36b624695591 (Zed Industries, Apache-2.0). The `ui::style` mask has 60 fields; typography has its own 18-field mask. Text rendering mode is appended without changing earlier field indices.

```c3
alias typo=module ui::typography;
typo::TextStyle heading=typo::text_refinement()
    .text_size(typo::rems(1.25f)).font_weight(600)
    .whitespace_nowrap().underline().resolve()!;
el::Element label=el::box((el::Key)2,40)
    .shaped_label("Heading",20,ui::rgb(0xffffff))
    .typography(&heading,16)!;
```

`TextRefinement.merge` gives later selected fields precedence; `inherit` applies the caller-supplied parent before local text fields. Generic clipping does not inherit. `TextStyle.refine`, `font`, `line_height_in_pixels`, `resolve`, and `to_run` expose copied results. Font family, weight, slant, features, and fallbacks refine independently; replacing a whole font replaces its components. Text rendering mode inherits through Tree ancestors; an explicit `PLATFORM_DEFAULT` resets it to system policy. Other typography scalars keep explicit application/inheritance; there is no global rem preference. Default text size is one rem; default line height is relative 1.618034. Rem conversion uses the explicit caller basis, and line height rounds after conversion.

`Element.typography` applies scalars immediately to static shaped labels. Later existing Element/font/Style scalar calls retain their normal precedence. Letter spacing and non-text metadata are preserved. Complete explicit TextRun spans keep their own fonts/colors/background/decorations; FontRun labels gain common typography paint while retaining their per-run fonts. Normal whitespace enables soft wrapping; neither mode collapses spaces, removes LF, nor rewrites source bytes. `truncate` includes clipping, nowrap, and end ellipsis; `line_clamp` includes clipping. `clear_line_clamp` selects unlimited lines explicitly.

Only visible optional text background/decorations add a borrowed `TextPaint*` to Element (eight bytes on the selected target). Keep that authoring storage alive until Frame.add/root admission or explicit AnyElement description admission. Those boundaries copy paint into existing private TextRuns and clear the pointer. Empty/zero paint takes the plain path. Plain value construction/application allocates no owners. Dynamic descriptions use their existing explicit allocation. Font selectors and fallback references remain borrowed checked values: copies do not retain their source; keep source owners and registry headers alive through use. C3 assignment has no implicit destructor, retain, or compiler-enforced move.

Rendering retains existing bounds: font size (0,128] logical pixels; rounded line height (0,1024]; copied features16, family127 UTF8 bytes, font/text spans16, Tree depth16. Authoring computes rounded zero line height, but Element rejects it because zero in the existing backend means default spacing. A present zero line clamp is also rejected, preserving its distinction from unlimited. Explicit clear remains available. Existing integer font weights and slants are used; fractional weights are unsupported. Zero-thickness authored decorations remain present in authoring values and produce no physical decoration. `text_decoration_none` clears underline only; `clear_strikethrough` is separate. Base rich paint for editors is outside this static-label facade.

HighlightStyle admits the source font weight/slant, color/background and decoration subset. TextStyle.highlight blends in encoded RGB space (converting the public linear channels), keeps base alpha for partial overlays, and then applies source-clamped fading. Transparent/opaque source branches retain their distinct alpha behavior.

This batch does not implement automatic cascading, new text formats, or OS typography preference integration. Focused checks are CPU/fake or native text-only; they do not qualify native windows, accessibility clients, IME, or performance.

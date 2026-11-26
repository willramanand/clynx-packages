# Styled static text

`text::TextRun` copies a UTF8 byte length, Font, straight linear foreground color,
optional background, solid/wavy underline and solid strikethrough. The optional
background uses `has_background`; an enabled `Decoration` supplies thickness and
an optional color override. `text::decoration(thickness = 1, wavy = false)` enables a
decoration; `.tint(color)` overrides its color. Otherwise it inherits the run's
foreground. Enabled thickness must be finite and positive, at most 128px.
Colors must have finite channels in 0–1; `ui::rgb` converts packed sRGB.

```c3
text::TextRun[2] spans = {
    {.length = 6, .font = text::font("Segoe UI")!,
     .color = ui::rgb(0xffffff)},
    {.length = 2, .font = text::font("Segoe UI", 700)!,
     .color = ui::rgb(0x73c2ff), .underline = text::decoration()!}
};
// Borrowed until frame.add captures the description.
Element label = box((Key)2, 0).height(content()).styled_label("Hello UI", 20, spans[..]);
```

`text::text_runs(value, spans)` returns copied canonical TextRuns. At most 16
positive spans must cover the entire valid single line, splitting only at Unicode
scalar boundaries. Identical adjacent styles coalesce. Fonts/features canonicalize;
inactive background/decoration fields zero out. Empty text has zero spans.
Malformed nested values, nonfinite/out-of-range paint and forged counts reject
before atlas/native/Frame admission. These are explicit runtime checks, also in
optimized builds; they do not change C3 assignment or storage lifetime rules.

`Atlas.prepare_styled(value, size, spans)` returns StyledLine, containing colored
glyph layers and background/decoration rectangles. `Scene.styled_run(line, x, y)`
paints every background first, then glyphs, then decorations, through existing
clipping and linear blending. `measure_styled`, `caret_styled`, `hit_styled` and
`selection_styled` use the same whole-line layout and UTF8 byte positions. The
common size is an integer 1–128px. Prepared lines refer to the current atlas pixels
and must be painted before that atlas resets.

Windows shapes the complete line once. Private IUnknown effect markers separate
glyph masks by foreground/font/decoration groups. Background-only differences do
not create a glyph boundary. Alternating next-up native font sizes follow pinned
GPUI's paint-boundary ligature policy; geometry uses that same policy. Native line
metrics supply the baseline. Solid underline Y uses baseline plus descent ×0.618;
strike Y uses baseline ×0.75 at the current natural line height. Effects, typography,
collections and font pins stay alive through layout release, then close explicitly.
No native pointer, COM method or tag enters the public API.

The frame atlas has eight rich cache entries, in addition to existing monochrome
entries, sharing the existing 2048×1024 grayscale texture and 4096-byte text arena.
A line has at most 16 glyph layers and 128 total paint rectangles. Every layer
currently reserves its complete line raster bounds; insufficient atlas/cache or
rectangle capacity rejects. Geometry and all masks finish in temporary storage
before pixels or metadata publish. Cache identity includes complete canonical
styles. Failure preserves prior atlas bytes; Scene failure restores its prior
instance count. This implementation adds bounded CPU descriptor/mask storage;
memory and performance targets have not been measured.

`Element.styled_label` is static text. Frame copies the borrowed spans before
caller mutation; erased-element descriptions copy them when created. Calling
`label`, `shaped_label`, `font` or `font_runs` clears prior rich formatting. Editing
fields reject rich formatting. FontFile selectors remain borrowed weak identities:
copying a style does not retain its source. Keep explicit owners and registry
storage alive under the [font rules](fonts.md). Stale sources reject even cached
style requests; temporary native layouts acquire independent source pins.

This implements bounded rich static spans and OpenType shaping features. Shared
pixel line height and signed tracking are available through [line options](line-options.md).
[Wavy underlines and explicit exclusions](underlines.md) are available at 1x.
Automatic ink discovery, rich editing, wrapping/truncation, inherited
TextStyle defaults, fractional font sizes, DPI/snapping parity, color glyphs, retained
TextSystem services and other-platform text remain. Broad visual/language,
performance, IME and accessibility qualification is unrun.

See [T109 evidence](validation-history.md#validation-t109), Microsoft's
[drawing effect contract](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritetextlayout-setdrawingeffect)
and [line metrics contract](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritetextlayout-getlinemetrics).

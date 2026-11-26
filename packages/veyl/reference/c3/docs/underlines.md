# Underlines and exclusion spans

`text::decoration(thickness, true)` enables a wavy underline. The default second
argument is false for a solid decoration. `.tint(color)` supplies an override;
otherwise the decoration inherits its foreground. `Decoration.canonical()` checks
the copied value and clears inactive fields. Wavy strikethrough rejects: the
pinned GPUI strikethrough style has no such option.

Rich static TextRuns copy the flag into their canonical style, glyph grouping,
cache key and Frame/erased description. Matching resolved wavy styles continue
across font/foreground/background changes. Their logical ranges are queried
together; connected native regions merge before drawing so the phase does not
restart and overlapping regions do not double the alpha.

For direct painting:

```c3
text::Decoration style = text::decoration(1.5, true)!.tint(ui::rgb(0x73c2ff))!;
ui::HorizontalSpan[2] holes = {{24, 32}, {40, 48}};
scene.underline(12, 24, 100, style, ui::rgb(0xffffff), holes[..])!;
```

Scene exclusions are absolute client-pixel horizontal spans. The PAINT-only
CustomContext method has the same arguments but accepts local origin/spans,
translating them exactly once into client coordinates. Slices are borrowed only
for the call. At most 64 finite spans are admitted. Empty/reversed/outside spans
are ignored after clipping; unsorted, adjacent and overlapping spans merge.
Exclusions are explicit caller data, not automatic glyph-ink discovery.

`ui::underline_geometry` returns a checked copied UnderlineGeometry.
`ui::underline_coverage` evaluates the corresponding CPU coverage. Selected GPUI
1× rules snap origin, width and stroke half toward zero; every positive authored
width/stroke snaps to at least one pixel. A wave occupies a band three snapped
strokes high. The shader uses the pinned sine/derivative-normalized distance,
frequency constant 2 and amplitude ratio 0.8, with a half-pixel alpha ramp. This
corresponds to a nine-stroke period. It is an analytic wave, not a dashed or
polyline substitute. Solid decorations also use this 1× snapping path.

Origins/width/endpoints must stay finite within the declared ±1,000,000 client
coordinate range; authored stroke is positive and at most 128px. Colors have
bounded finite linear channels. Empty/disabled geometry still checks inputs.
Every clipped gap retains the complete original band in the private shader
payload. Only its visible rectangle changes, preserving phase through clips and
exclusions. If instance capacity runs out partway through a split draw, the
previous Scene count is restored. Callback faults preserve the committed Frame.
Raw renderer admission checks the new private mode and unused fields, including
optimized builds. The existing 128-byte Quad layout and native wgpu ABI are unchanged.

Prepared rich paint rectangles retain authored positions/band size; final Scene
painting applies 1× snapping. Line-height and tracking options still use the
natural font metrics described in [line options](line-options.md). The helper is
not a full Window/opacity/DPI facade or ShapedLine underline-handler API. Automatic
descender/ink exclusions, broad device-scale/visual/platform/performance
qualification, rich editing and wrapping remain. Accepted numeric bounds are not
a claim that every rendering case has been qualified.

Selected behavior follows pinned GPUI window.rs/util.rs and its Windows underline
shader, retaining Apache-2.0 attribution. See [T111 evidence](validation-history.md#validation-t111).

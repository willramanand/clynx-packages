# Selected Windows color text

Static shaped labels can opt into ordered native COLR layers:

```c3
el::box((el::Key)2,0).height(el::content())
    .shaped_label(value,20,foreground).font(font)
    .text_wrap().color_glyphs(true,0);
```

The second argument chooses the native palette. Mono labels, copied font spans
and rich TextRuns share this path, including LF paragraphs, alignment, explicit
line height, tracking, responsive overflow and global line limits. Bitmap labels
and editable fields reject this option. Calling `label` clears it; disabling
`color_glyphs` also clears the palette. Ordinary shaped text keeps its grayscale
path by default.

`Atlas.prepare_colored(value,size,width,runs,options,wrap,alignment,max_lines,
palette,empty_font)` returns a small copied `ColorRun`. `measure_colored` accepts
the same arguments and returns a copied `ParagraphPlan`, without discovering
palette layers, rasterizing, or admitting cache entries. `empty_font` retains an
explicit line box when overflow yields empty output. Fresh weak font selectors
are validated even before exact cache hits and in hidden source spans.

`Atlas.color_snapshot(run)` explicitly copies ordered `ColorText` planes and
background/decoration rectangles. `color_plan(run)` copies the admitted source
row plan. `Scene.color_run(run,x,y,opacity)` paints backgrounds, ordered native
layers, then decorations. Opacity is a finite value from zero to one and scales
each layer/rectangle alpha. It is per-paint opacity, rather than an isolated
group-compositing effect.

Native palette RGB bytes become linear colors; their native alpha is retained.
Palette layers use their own colors. COLR current-foreground layers and ordinary
outline glyphs use the corresponding TextRun foreground, including its alpha.
Backgrounds and decorations retain ordinary rich-text rules. Mixed ordinary and
COLR glyphs remain in their original shaped run; moved rows filter original
clusters/effects before native layer expansion, without reshaping substrings.

The atlas stores separately cropped, padded grayscale coverage planes in its
existing texture. It neither adds an RGBA atlas nor retains native font/layout/
enumerator/analysis owners. ColorRun validates its atlas address, identity,
epoch, index and logical geometry, including in optimized unchecked builds.
Reset expires old runs; copying an initialized atlas does not transfer its
anchored color cache. These are explicit checked C3 lifetime conventions, not
compiler-enforced moves, memory safety, implicit retention or OS sandboxing.

Admission is bounded: 2048 source bytes, 16 canonical style/font groups, 64
visible rows, 64 visible layer planes and 128 paint rectangles per result; eight
color entries share the existing 4096-byte source pool and 2048x1024 mask atlas.
Individual cropped planes include one pixel of padding. Private staging has a
64 MiB byte budget. Every visible row, layer, paint rectangle, placement and mask
must succeed before pixels, strings or cache identity are published. A failed
staged Frame leaves committed pixels, handles and identity intact.

Selected native translation follows pinned GPUI Windows `color_layers`, retaining
upstream Apache-2.0 attribution. Important C3 choices differ: color is explicit
opt-in; whole mixed runs request COLR plus ordinary TrueType/CFF outlines; current
foreground follows TextRuns; layers blend in the existing linear GPU pipeline.
Pinned GPUI instead creates an encoded color bitmap with its Windows alpha/gamma
correction and paints emoji with element opacity. No full raster-policy or pixel
parity with that encoded bitmap is claimed.

This increment covers COLR v0 and ordinary outlines. Bitmap/SVG emoji, COLRv1,
full rendering/hinting/gamma/subpixel controls, inherited TextStyle/Window
services, editable color text, broad language/bidi/DPI/performance qualification
and macOS/Linux adapters remain open. The fixed TEXT-07 category also calls for
expanded raster options, so this selected slice alone does not earn that point.

Focused native checks: `tools/check-color-text.ps1`. Explicit offscreen GPU
comparisons: `tools/check-color-pixels.ps1`. Both accept `-Unchecked`; neither
opens a project window or presents a surface. See [T120 evidence](validation-history.md#validation-t120).

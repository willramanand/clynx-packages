# T113: original-shape wrapped mono/font-run raster

Executed 2026-11-11 on Windows x64. The atlas now rasterizes selected original
glyph clusters into planned visual rows. It adds no native dependency or shader.
Responsive Element layout, rich paragraphs and truncation remain separate work.

Checked and optimized unchecked actual DirectWrite typography checks verify that
two AB ligatures paint once each in two rows: **114,240** coverage units versus
**57,120** for one independently prepared ligature. Each integer-height row matches
that original whole-ligature mask pixel for pixel. Explicit liga=0 produces four
painted rows. Mixed font/feature spans, word-space opportunities, line height,
zero-width/empty measurement, explicit clamp/overflow and exact cache reuse execute.
Raster-height overflow preserves placement/cache and cached masks do not bypass
stale source checks. Native layout/font/glyph-analysis references balance.

Review found that reusing original whole-line overhang can crop a negative-bearing
glyph moved to a new row start. The adapter now measures every selected row's
actual ink bounds before placement. A new original reproducible font gives B a
−200-unit left bearing. The moved B retains its left ink and matches an independent
single-line B mask across the complete tested row. Earlier fixture bytes remain
unchanged and all whole-font checksums reproduce.

Private callback fixtures validate cluster-map expansion to every glyph in a
selected cluster; partial UTF16 cluster selection, bad maps/source ranges, nonfinite
advances/offsets and native glyph capacity reject. Captured fake native analyses
verify original glyph IDs/offsets, advance-prefix origins with both RTL signs and
disjoint selected groups. These are private adapter tests, not native RTL shaping
or language qualification. Eight new independent SDK/C3 facts cover glyph offset
and glyph-description layouts, bringing the DirectWrite comparison to **79 facts**.

Portable synthetic tests fail the second staged row and verify every atlas pixel,
string/cache entry and placement remains unchanged. Success publishes all rows
together. Width/clamp keys, exact reuse, cache-full rejection, measurement and reset
execute. These use an explicitly named fake font provider and are not native raster
evidence. Shared admission guards also run checked and optimized unchecked.

Actual offscreen GPU execution passes both modes: **2 frames / 61,440 channel
comparisons**, zero envelope violations, maximum ideal error **1/255** per run.
Expected rows use independently prepared unwrapped glyph masks, with clipping,
translucent tint and moved negative-bearing ink on transparent clear. NVIDIA
GeForce RTX 5090, driver 621.14, Vulkan enum 6. The existing T103 half-UNORM8
source-alpha envelope and 2 RGB/1 alpha output-code allowances are unchanged.
This focused run is separate from the previous T111 63-frame suite; counts are
not combined. No window, surface, presentation or input injection occurred.

The full headless suite passes **18 tooling tests**, 50 intended compile-time
rejections, checked/unchecked runtime suites, 79 DirectWrite/951 wgpu facts,
288 wgpu initializer defaults and final checked builds. Focused native and
portable checks pass both modes. Full native IME/accessibility/performance, broad
language/bidi, DPI, other platforms and release qualification remain unexecuted.

**TEXT-05 remains unearned: 51% overall / 57% Windows (51/90)**, Kit excluded.
Audited API coverage remains unset. This milestone supplies the raster operation
needed for responsive wrapped content; it does not close the paragraph/truncation
capability or enable automatic wrapping in Element.

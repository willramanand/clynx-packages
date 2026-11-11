# T115: aligned rich wrapped text

Executed 2026-11-11 on Windows x64. Selected per-row alignment and partial-glyph
style behavior follow pinned GPUI text_system/line.rs. The C3 copied style/cache,
row/source selection and private effect-plus-cluster filtering are original.

Checked and optimized unchecked native checks execute two rows with four original
narrow/wide-font effects, four backgrounds, four strikes and two continuous wavy
underlines. Each isolated effect matches an independently prepared original
single-glyph coverage exactly once. Matching explicit wave style spans both fonts
and foregrounds within each row, without merging rows. Fractional alignment changes
geometry/cache identity. Sixteen effects execute across eight rows. Native paint
size alternation introduces ULP-scale metric deltas; geometry checks allow 0.0001px
for those deltas while the pure alignment anchors remain exact.

An original AB ligature exposed a native partial-hit-range mismatch: DirectWrite
assigned its advance to trailing B, while GPUI paints the style at leading A and
ignores partial-glyph-only style runs. Cluster-leading selection now retains two
red AB backgrounds across the wrapped rows, and the ordinary unwrapped painter
uses the same rule. Background-only changes preserve one glyph group and the two
complete ligatures. This fixes product behavior rather than splitting the glyphs
or accepting trailing-character styling.

Rich measurement returns no pixels/paint rectangles. Exact cache reuse and stale
source rejection execute. A 50-row background/underline/strike request exceeds the
128-rectangle budget and leaves atlas placement/cache unchanged. A later Frame
geometry fault preserves committed identity, paint and atlas state. Native
references balance. Responsive END-aligned rich labels reflow from two 20px rows
at 32px width to one at 64px; authored line_height(20) keeps exact layout boxes.
Natural metrics remain unrounded at the text boundary and existing measurement
ceil behavior is unchanged; full TextStyle default fidelity is not claimed.

Portable checks cover exact fractional and negative oversized alignment offsets,
malformed enum/metric guards and copied rich Frame values. An explicitly synthetic
provider fails the first row of a later glyph layer after earlier row masks finish;
every atlas pixel, string/cache count and placement remains unchanged. Success,
alignment/background cache keys, measurement, cache capacity and reset execute.
These provider checks are not native raster evidence.

The focused offscreen GPU suite passes both modes: **8 frames / 245,760 channel
comparisons**, zero envelope violations, maximum ideal error **1/255** per run.
New cases include START/CENTER/END rich Frames with independent original glyph
masks, authored background/strike geometry and a standalone analytic wave formula,
plus a negatively aligned oversized ligature row. The existing full offscreen
suite also passes both modes: **63 frames / 1,905,024 comparisons**, zero envelope
violations, maximum ideal error 6/255 within the unchanged T103 source-alpha
half-UNORM8 envelope and 2 RGB/1 alpha output-code allowances. Counts describe
separate suites. NVIDIA GeForce RTX 5090, driver 621.14, Vulkan enum 6. No window,
surface, presentation, input injection or real clipboard operation ran.

Full headless checks pass **20 tooling tests**, 50 intended compile-time rejections,
checked/unchecked runtime suites, 79 DirectWrite/951 wgpu facts, 288 wgpu default
fields and final checked builds. No new dependency, SDK structure, packet or shader
is added. Hard-line paragraphs, truncation, wrapped editing, complete facades and
broad IME/accessibility/language/bidi/DPI/performance/other-platform qualification
remain. **TEXT-05 stays unearned: 51% overall / 57% Windows (51/90)**, Kit excluded;
audited API coverage remains unset.

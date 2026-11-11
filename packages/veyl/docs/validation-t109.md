# T109: rich static text paint

Executed 2026-11-11 on Windows x64. Selected TextRun/decoration values, background-
independent glyph grouping and solid-decoration baseline formulas follow pinned
GPUI text_system.rs, text_system/line.rs, style.rs and window.rs. Alternating
next-up font sizes follow pinned gpui_windows/direct_write.rs's paint-boundary
ligature policy. Apache-2.0 attribution remains. Copied bounded C3 values, private
effect markers, staged mask publication and ownership integration are original.

Checked and optimized unchecked portable checks cover copied canonical paint,
identical style coalescing, background-only glyph grouping, invalid active colors
and decoration thickness, inactive storage canonicalization, oversized/forged
counts, scalar splits and nested invalid features. Frame and erased descriptions
capture styles before caller mutation. Scene ordering is background/glyph/solid
decoration; capacity failure restores the prior instance count.

A deliberately nonexistent family is accepted only by a synthetic portable test
adapter. Its second raster operation writes partial temporary bytes then fails.
The test checks every atlas byte by weighted checksum, as well as cache/text/shelf
metadata, before/after failure. Exact style reuse bypasses that failing adapter;
eight-entry capacity rejects before raster. This proves staging/failure behavior,
not native shaping or raster fidelity.
Synthetic rectangle overflow and insufficient raster placement also reject before
mask publication and retain every prior atlas byte and relevant metadata.

Actual checked/unchecked DirectWrite tests use original narrow/wide rectangle
fonts with the same family name. AB measures 30px at 20px; separate native effect
masks contain only their selected A/B glyphs. Background and underline/strike
extents follow the known 12px/18px native advances. Measure/caret/hit/selection
share that geometry. Decoration positions match actual native baseline formulas.
Background-only changes produce one glyph group. All 16 alternating font/color
groups produce nonempty independent masks at 240px line width. Empty geometry
remains valid. An actual effect getter confirms B's UTF16 range after a four-byte
supplementary UTF8 scalar; this is conversion evidence, not emoji qualification.

Actual native layouts retain marker references and release them on close. Fake
COM tables execute all five effect/size failures across three groups, including
partial retained outputs; every marker/native count balances after layout-first
cleanup. Marker IUnknown queries, unsupported interface rejection and inactive
queries are checked. Actual late missing-family failure preserves rich metadata;
retired font sources reject cached rich pixels. Production static Frame paint
retains captured caller colors and correct ordered instances. A failed later
frame retains committed identity/scene. Existing native references return to baseline.
Five later metrics/line-metrics/dimension/overhang failures also unwind every
previously retained marker; ten setup failure phases are exercised in total.

Windows SDK C/C3 verification grows to **63 facts**, adding independent line-metric
size/height/baseline/BOOL offsets. New method slots regenerate from the unchanged
pinned SDK headers. No new native dependency is added.

The GPU suite passes **55 frames / 1,659,264 channel comparisons** in checked and
unchecked builds, zero envelope violations. Added fixtures cover actual rich
glyph masks, ordered colors/background/solid decorations, clipping and translucent
foregrounds on transparent clear. Independent pixel composition uses CPU atlas
coverage and native geometry. NVIDIA GeForce RTX 5090, driver 621.14, Vulkan enum 6.
The documented T103 UNORM8 source-alpha half-step envelope remains, with 2 output
code RGB allowance/1 alpha code; maximum ideal dark-RGB difference is 6/255, not a
blanket six-code tolerance. No window/surface/presentation/input injection occurs.

Full headless checks pass 14 tooling tests, 50 intended compile-time rejections,
63 DirectWrite and 951 wgpu ABI facts, 288 wgpu initializer defaults,
checked/unchecked runtime suites and final checked builds. Extended final
16-group/empty/Unicode-effect assertions also pass the focused checked/unchecked
typography tool. Focused portable and GPU tools pass in both modes.

TEXT-04 earns its fixed capability point for bounded styled spans plus OpenType
features: **50% overall / 56% Windows** (50/90), Kit excluded. This is a planning
estimate, not exported API coverage or release readiness. Wavy/ink exclusions,
line height/tracking, richer text facade and broad platform/performance/language/
IME/accessibility qualification remain. No measured memory/performance claim.

# T111: analytic wavy underlines and explicit exclusions

Executed 2026-11-11 on Windows x64. Selected 1× stroke/origin snapping, band bounds
and explicit exclusion semantics follow pinned GPUI window.rs/util.rs. Analytic
wave coverage follows gpui_windows/shaders.hlsl. Apache-2.0 attribution remains.
C3 copied geometry, bounded admission, private mode packing and phased rich-text
integration are original.

Checked/optimized unchecked portable tests cover half-toward-zero ties, positive
thin-width/stroke clamping, maximal stroke with narrow width, quarter-period crest,
trough and antialias numeric anchors, nine-stroke period and clipped band bounds.
Malformed/overflowed geometry and forged raw wave payloads reject. Unsorted,
overlapping, inverted/outside and fully covering exclusions execute; the inclusive
64-span case emits 65 nonoverlapping gaps, while 65 inputs reject before culling.
NaN spans reject. Every split retains the original shape/phase. Partial Scene
capacity failure restores the prior count.

Custom callbacks verify PAINT-only admission, local origin/span translation,
expired frame rejection and committed Frame rollback after a later invalid span.
Copied styles retain the wavy flag, and wavy strike rejects. A synthetic portable
text adapter additionally sorts/unions 64 reversed overlapping native-style
regions into one wave. This validates grouping, not native shaping or rasterization.

Actual checked/unchecked DirectWrite fixtures verify authored wave bands, canonical
rich cache identity/reuse and source-snapped procedural instances. Frame painting
retains a captured wavy flag after caller mutation. A review found phase restarting
at font/background boundaries; matching resolved wave styles now coalesce logical
ranges and connected native regions. Original narrow/wide font files with different
foregrounds and the same explicit wavy tint produce one continuous 30px band.
Existing font/native reference counters return to baseline.

Checked and unchecked offscreen GPU suites pass **63 frames / 1,905,024 channel
comparisons**, zero envelope violations. Added cases cover rich continuous waves
across a font/foreground boundary, source-snapped fractional thickness, content
clipping and overlapping exclusions with unchanged original phase. Standalone
pixel references independently evaluate the pinned formula; **278 fractional-
coverage pixels** exercise its antialias ramp. NVIDIA GeForce RTX 5090, driver
621.14, Vulkan enum 6. The T103 UNORM8 source-alpha half-step envelope remains,
with 2 RGB/1 alpha output-code allowances; maximum ideal dark-RGB error is 6/255,
not a blanket six-code tolerance. No window/surface/presentation/input injection.

The 128-byte/eight-float4 Quad layout is unchanged; mode 6 uses existing fields
and no atlas texture sampling. No native dependency, SDK structure or wgpu binding
is added. Full headless checks pass 14 tooling tests, 50 intended compile-time
rejections, 66 DirectWrite/951 wgpu ABI facts, 288 wgpu initializer defaults,
checked/unchecked runtime suites and final checked builds. Final portable region-
union/boundary assertions pass both modes as well.

TEXT-06 earns its fixed capability point for the accumulated line-height and
typographic decoration controls: **51% overall / 57% Windows** (51/90), Kit excluded.
The original tracking extension earns no extra point. This is a planning estimate;
audited exported API coverage remains unset. Full TextStyle/Window/handler/DPI
facades, automatic ink discovery, wrapping and broad language/visual/platform/
performance/IME/accessibility qualification remain. No such qualification is claimed.

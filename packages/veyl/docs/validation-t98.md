# T98: font and primary glyph measurements

Executed 2026-11-10 on Windows x64. Copied FontMetrics/FontMeasurements and
GlyphMeasurements expose design units, checked scaling, font bounds, ideal
primary glyph advances and typographic bounds. Baseline/underline helper formulas
and signed descent follow pinned GPUI; element line height and decorations are
not changed by this slice. Native font/glyph objects stay private.

References at Zed `f0d896f2c18a543335eb155f729d36b624695591`:

| Reference | Exact Git blob | Lines |
|---|---|---|
| `crates/gpui/src/text_system.rs` | `0b75b980e6e440682a78db3e8b8ef94d71189026` | 1400 |
| `crates/gpui_windows/src/direct_write.rs` | `82ff963c1d7136af3d387f05169f9f3fcbcc0455` | 2076 |

Selected scaling, signed metric and baseline/glyph-box conversions are adapted
with Apache-2.0 attribution. C3 ownership, validation and private ABI boundaries
remain original. The port map records source links. Four selected text contracts
extend the API ledger from 34 to 38 grouped rows; these are not a denominator.

Portable checked/unchecked checks exercise negative descent and bounding origins,
baseline/underline formulas, invalid units/sizes/signs, finite-to-infinite scaling
rejection, surrogate/range guards, runtime thread checks and no atlas mutation.

Actual DirectWrite CPU checks verify original 1000-unit font metrics (ascent 800,
descent -200, box x=50/y=0/w=500/h=700), A glyph index 2, 12px ideal advance and
x=1/y=0/w=10/h=14 bounds at 20px. A second same-named font gives 18px advance and
16px outline width. Space has advance with empty bounds. A valid supplementary
scalar absent from the primary explicitly maps to glyph zero/.notdef. Installed
Segoe UI metrics also execute. Missing families and retired sources reject;
queries preserve atlas packing/cache and balance tracked native face references.

`tools/check.ps1 -Headless` passes ten tooling regressions, generated/data checks,
49 independent DirectWrite SDK GUID/layout/enum facts, existing WIC/wgpu ABI
checks, checked/unchecked execution, 44 expected compile-time rejections and final
checked builds. Portable checked/unchecked runs also pass. No native UI/input
injection or GPU presentation ran. See Microsoft's [design glyph metrics](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritefontface-getdesignglyphmetrics)
and [extended metric structure](https://learn.microsoft.com/en-us/windows/win32/api/dwrite_1/ns-dwrite_1-dwrite_font_metrics1)
for the native boundary.

Planning estimates stay 47% overall / 52% Windows. This advances part of the
larger metrics/cache/fallback milestone and earns no extra full checklist point.
Rich spans, element line-height/decorations, features/axes, font packs, retained
text services/caches, explicit fallback stacks and non-Windows text remain open.
Live typography/IME/DPI/accessibility and broad performance remain unqualified.

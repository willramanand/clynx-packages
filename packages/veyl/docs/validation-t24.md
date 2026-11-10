# T24 linear color and explicit sRGB output

Windows host, 2026-11-09. Live review exposed a washed-out palette: encoded sRGB
bytes were passed as linear shader intensities and encoded again by the sRGB
surface. Shared `render::color::Linear` values now hold linear RGB and unencoded
alpha. `ui::rgb` decodes packed sRGB once. The renderer selects a supported BGRA/RGBA
sRGB surface explicitly, preserving driver preference among compatible formats,
and rejects an incompatible list. The grayscale text atlas stays R8 linear coverage.
The clear background also uses the shared conversion.

Checks cover black/white, a known middle-gray intensity, both sides of the sRGB
breakpoint and independent channels; all 256 gray bytes round-trip monotonically
through the output transfer. Native format-selection tests cover a non-sRGB first
preference, either supported sRGB format and rejection without one. A legacy
focus-outline check used encoded-channel thresholds; it now compares its semantic
focus color, while independent transfer anchors/ramp check the conversion itself.

`tools/check.ps1` passed safe/unchecked focused checks, native input regression,
generators/architecture checks and three presented GPU frames with zero reported
GPU errors. Portable safe/unchecked checks passed without native linkage. The
expanded architecture source scan was rerun separately: five tests passed. Final
executables were rebuilt safe.

Live review observed the corrected dark palette, normal text and hover contrast,
the Latin/accented, Greek, Hebrew, Arabic, CJK and emoji label, outer scrolling and
nested list scrolling with clipping. The review window was closed afterward.
This is visual review plus focused checks, not pixel readback, colorimeter,
wide-gamut/HDR, broad font/language, high-DPI or platform qualification. Real IME
and clipboard review remain separate.

Reference: [wgpu texture-format transfer semantics](https://docs.rs/wgpu/latest/wgpu/enum.TextureFormat.html).

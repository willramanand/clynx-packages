# Retained glyph grayscale correction

`SubpixelSettings.grayscale_contrast` is independent of RGB `contrast`.
The value factory appends it with default zero; zero ratios plus zero grayscale
contrast preserve identity A8 coverage. Native settings copy the actual
`IDWriteRenderingParams1` getter through private checked COM calls. Missing or
invalid settings fail before publication; all partial references release.

Retained ordinary A8 glyphs and copied COLR planes use glyph-only mode8 when
correction is active. Brightness uses encoded ink reconstructed from the C3
linear color. The pinned scalar contrast/gamma formula corrects coverage, then
clamps after multiplying ink alpha. Output remains linear. Generic A8 masks,
images and paths retain their existing coverage behavior. Emoji monochrome
black fallback stays raw, matching the source polychrome fallback path.

The mode uses the existing A8 atlas and ordinary renderer pipeline; dual-source
blending is unnecessary. Clipping, opacity and cached packet replay preserve the
gamma coefficients and contrast. Settings changes invalidate relevant Tree/cache
identity. Unavailable settings use identity coverage.

Legacy `Scene.shaped_run`/`color_run` remain raw. T253 applies source scalar
correction to renderer-selected COLR planes before ordered C3 linear composition
into one cached bitmap; element opacity applies once to the resulting group.
Straight RGB is encoded for sRGB atlas storage. This differs from upstream's
encoded accumulation. The RGB helper now has separate
[encoded-input validation](active-actions-and-emoji.md). No encoded Windows
swapchain byte-parity claim is made.

Independent SDK getter and raw coverage probes, seven double-precision scalar
anchors and offscreen comparisons cover this scope. Source: pinned GPUI
alpha_correction.hlsl/direct_write.rs; Microsoft Terminal MIT attribution is
retained in code. T253 focused SDK/GPU checks pass eight frames/163,840 channels
with zero mismatches and maximum ideal error 1/255. The final combined frozen
gate passes full optimized native/portable and both GPU modes; see
[Windows closure review](text07-closure.md).

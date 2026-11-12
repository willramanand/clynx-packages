# Windows subpixel text

`GlyphRasterMode.SUBPIXEL` requests copied RGB0 coverage; each pixel has three
independent coverage bytes and a zero reserved byte. `GlyphRasterKind.SUBPIXEL`
distinguishes it from A8 outlines and flat COLR layers. Packet options, kind,
length, bounds and reserved bytes are checked before publication. Native objects
remain private; snapshots and sprites retain copied values and pixels.

`SubpixelSettings` carries gamma ratios, contrast and BGR selection.
`system_subpixel_settings()` reads checked Windows values;
`system_subpixel_rendering()` follows the pinned recommendation, including its
SPI-query-failure default. Host and prototype sessions copy native settings once.
This does not change Windows settings.

The renderer requests dual-source blending when available. It samples coverage
through a linear view of the existing RGBA image atlas, applies contrast/gamma
per channel, and preserves destination alpha. Ordinary images keep the sRGB view.
No additional default CPU coverage buffer is allocated. This uses the project's
existing linear foreground/compositing contract; it does not claim byte identity
with GPUI's encoded-color Windows swapchain.

Host installs renderer support and opacity before bound Tree text preparation.
`GlyphTextRenderingMode` selects `PLATFORM_DEFAULT`, `GRAYSCALE` or `SUBPIXEL`.
An explicit subpixel request overrides system recommendation but still requires
renderer support, an opaque target and available settings. Otherwise the glyph
is rasterized as grayscale, rather than averaging RGB coverage. Per-glyph emoji
classification selects the existing COLR preference path.

`Element.text_rendering`, Style's `with_text_rendering`, and Typography's
`text_rendering` expose the mode. Tree ancestors pass it to descendants; an
explicit platform default resets inherited preference. Bound plain/rich labels,
editors, wrapping, hard paragraphs, clamps and truncation use retained physical
glyphs. Unbound legacy and bitmap text remain supported. Context, style or
settings changes invalidate cached packets before replay; mode7 packets copy
RGBA bytes and preserve their gamma parameters through opacity.

Real prototype screens exposed capacity problems that small fixtures missed:

- Glyph metadata now packs512 entries over1024 shared layers, shrinking storage
  from219,168 to106,528bytes. This is metadata size, not whole-app memory usage.
- Exact raster/options/layer/pixel equality reuses tiles across independent
  snapshot IDs. Source names and unchecked hashes do not establish equality.
- Retained raster caches keep64 entries with transactional replacement. Whole
  line staging is separate: up to8192 distinct requests and32MiB admitted pending
  masks, with one additional bounded native packet possible before rejection.
- Text-specific checked pools support512 objects/4096 leases and128 layouts/
  1024 uses per cache generation. Default resource registries stay64/256; an
  algorithm-parity test guards the explicit-capacity specialization.

All staging remains bounded. Native, shelf, metadata or output-admission faults
preserve prior state; copied sprites survive private cache eviction. A successful
private raster warm is not rolled back merely because a later Frame aborts;
committed Scene/layout authority still rolls back correctly.

Source basis: Zed GPUI f0d896f2c18a543335eb155f729d36b624695591,
Windows DirectWrite, window text policy and dual-source shader/blend paths
(Apache-2.0). Gamma/correction helpers originate in Microsoft Terminal
1283c0f5b99a2961673249fa77c6b986efb5086c (MIT); attribution is retained in code.
Pinned Windows rasterizes COLR and monochrome fallback, not embedded SVG/bitmap
glyph images. Those image formats remain extensions; broad font/script, visible
window/DPI/compositor, IME/accessibility, performance and other OS qualification
remain separate. See [executed validation](validation-cleartype-text.md) and
[machine-readable results](cleartype-text-results.json). Renderer-selected
[emoji paint](emoji-text.md) and [retained grayscale correction](grayscale-text.md)
now have separate validation. [RGB helper input and native color-error recovery](active-actions-and-emoji.md)
are validated too. T253 now composes renderer-selected COLR layers as one cached
polychrome group, with one element-opacity application. Its focused SDK/GPU probe
passes eight frames/163,840 channels with zero mismatches; the combined frozen
gate passes full optimized native/portable and both GPU modes. See the
[TEXT-07 Windows closure review](text07-closure.md)
for the pinned-source scope and explicit linear-color/negative-X adaptations.

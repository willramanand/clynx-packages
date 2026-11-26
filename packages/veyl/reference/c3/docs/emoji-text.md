# Renderer-selected emoji paint

Retained plain/styled preparation copies `GlyphPaintPolicy.EMOJI` for
renderer-selected emoji. It rounds the full device origin to the nearest whole
pixel, with half ties toward zero, and requests raster phase zero. Ordinary
glyphs retain quarter-pixel X phases.

Successful COLR palette planes keep their colors. Current-color planes and
monochrome no-COLR fallback use opaque black ink, independently of text foreground
RGB or alpha. T253 corrects and composes ordered COLR planes into a cached
polychrome bitmap before applying element opacity once to the whole glyph.
This follows the pinned
`Window.paint_emoji` distinction from foreground-colored monochrome glyphs.

Composition uses C3 linear colors, then encodes straight RGBA for the shared
sRGB image atlas. Upstream Windows accumulates encoded colors, so encoded-byte
parity is not claimed. Cache reuse checks settings and image-atlas authority;
bitmap/shelf/cache/Scene publication is transactional across plain and styled
calls. Image reset rebuilds from retained copied masks.

The policy is copied in each `GlyphInstance`; painting needs no source line,
font or native owner. Atlas authority, phase/mode compatibility and invalid
policy checks run before publication, including clipped or unused styled
instances. Late failure publishes no partial Scene quads. Explicit raw
`PREFER_COLR` extraction/sprite painting retains its existing foreground contract.

Focused portable/native checks pass for A8/COLR/current-color, source release,
clipping, opacity, signed origins/scales and failures. An authored monochrome
font marked as emoji exercises actual DirectWrite NOCOLOR fallback. Complete
frozen native/portable runtime and independent GPU checks pass; see
[validation](validation-emoji-actions.md). Native color-raster
[error recovery](active-actions-and-emoji.md) and [grayscale correction](grayscale-text.md)
now have separate validation. T253 focused actual-SDK/GPU checks pass eight frames
and 163,840 channel comparisons with zero mismatches and maximum ideal error
1/255. Its final combined frozen gate passes full optimized native/portable
and both GPU modes; see the
[Windows closure review](text07-closure.md). Broad font/platform qualification
remains deferred. Explicit raw Atlas/sprite and whole-line APIs retain their
separate contracts. Ordinary negative-X quarter-phase placement deliberately
uses a floor split rather than the source truncation/fract unsigned cast.

Source: Zed GPUI window.rs::paint_emoji and direct_write.rs::rasterize_glyph at
`f0d896f2c18a543335eb155f729d36b624695591`, Apache-2.0.

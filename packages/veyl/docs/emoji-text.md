# Renderer-selected emoji paint

Retained plain/styled preparation copies `GlyphPaintPolicy.EMOJI` for
renderer-selected emoji. It rounds the full device origin to the nearest whole
pixel, with half ties toward zero, and requests raster phase zero. Ordinary
glyphs retain quarter-pixel X phases.

Successful COLR palette planes keep their colors. Current-color planes and
monochrome no-COLR fallback use opaque black ink, independently of text foreground
RGB or alpha. Element opacity still applies. This follows the pinned
`Window.paint_emoji` distinction from foreground-colored monochrome glyphs.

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
now have separate validation. COLR bitmap/group opacity and broad font/platform
qualification remain open at this milestone.

Source: Zed GPUI window.rs::paint_emoji and direct_write.rs::rasterize_glyph at
`f0d896f2c18a543335eb155f729d36b624695591`, Apache-2.0.

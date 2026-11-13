# Immutable glyph snapshots and checked sprites

`GlyphRasterRegistry` owns immutable `GlyphRasterSnapshot` resources. Construct a
snapshot by validating/copying raster options, info, A8 masks and layer values, or
capture one with `TextLine.snapshot_shaped_glyph`. The owner supports explicit
clone/take/release/dispose/downgrade; weak upgrade is checked. Read info/options or
copy masks/layers into caller slices in bounded chunks. Arbitrary supplied pixels
are a copied resource, not a claim that native rasterization produced them.

Registry storage is lazy, address-stable and thread-bound, with 64 objects and
256 leases. Assignment aliases a lease. Every registry must outlive use of its
owners and weak values, including after close. No implicit retention or destructor
is provided. Native capture and owner admission stage data before transfer;
failures leave caller buffers/source ownership intact.

`Atlas.prepare_glyph(snapshot)` returns a checked GlyphSprite. It preflights all
layers and one-pixel zero guard borders before changing atlas pixels, cache or
cursors. Cache keys use immutable process-unique raster identity; clones reuse
the entry, while independent captures are distinct resources. Atlas retains
copied pixels/metadata only, so source snapshots, registries, lines and fonts can
close before painting. Sprites expire on Atlas reset and reject foreign/moved/
stale use, including empty and clipped requests.

`ui::glyph_placement(logical_x, logical_y, scale)` returns an integer device anchor
plus four-by-one phase. Compute placement before rasterization and copy its phase
and scale into raster options. Positive quantization follows the pinned rule;
negative X uses an explicit C3 floor split. `Scene.glyph_sprite` checks agreement,
then paints at anchor plus signed raster bounds in Scene/device coordinates.
Phase is already baked into masks; it is not added twice. No hidden DPI transform
or stretching occurs.

Palette colors stay fixed and linear. Foreground layers use the caller's current
foreground; opacity scales alpha. Painting stages every clipped layer before
appending any quad. Upload and paint are separate transactions. Oversized raster
resources may correctly return TEXT_FULL when they cannot fit the atlas.

See [CPU/GPU evidence](validation-history.md#validation-t149) and the opt-in headless
`tools/check-glyph-pixels.ps1 [-Unchecked] [-Wave manifest]` runner. Force-width,
Window DPI integration, source BGRA/gamma and broad GPU/font/platform qualification
are separate work.

T163 adds `Scene.prepare_styled_line_glyphs` and `Scene.styled_glyph_line`:
copied instance/operation slices preserve foregrounds, backgrounds, solid/wavy
underline, strike and flat-COLR colors with original or forced glyph positions.
Paint-time height and alignment are independent of layout. Output geometry uses
device pixels; original measurements remain logical. Background-only preparation
does not raster/upload. Source endpoint/empty-background quirks remain explicit.
See [combined verification](validation-history.md#validation-t163) and
`tools/check-styled-line-pixels.ps1 [-Unchecked] [-Wave manifest]`.

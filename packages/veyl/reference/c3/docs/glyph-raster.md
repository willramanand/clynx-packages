# Independent physical-glyph raster masks

`TextLine.shaped_glyph_raster_info(font, glyph, options)` reports exact required
mask bytes, layer count and signed device bounds. Allocate caller-owned buffers,
then call `rasterize_shaped_glyph(font, glyph, options, masks, layers)` to fill
them. Both calls borrow a checked original physical-font view. Successful output
contains no owner or native pointer and remains usable after the line closes.

Create options with `glyph_raster_options(actual_em_size, scale=1)`. A retained
ShapedRun supplies its actual em size, including fallback runs. Device em size is
the requested size times scale; both must be finite and positive, with device em
at most 1,000,000. Device phase has four horizontal variants (0, 1/4, 1/2, 3/4)
and one vertical variant. Palette indices are bounded to 65,535.

`OUTLINE` produces an ordinary foreground mask. `PREFER_COLR` requests supported
outline/flat COLR glyphs, using the selected palette and explicit NOCOLOR fallback
to the ordinary outline. The reported kind is EMPTY, OUTLINE or COLR. Broader
formats reported by [image diagnostics](glyph-images.md) do not imply raster
support here.

Each GlyphRasterLayer supplies signed baseline-relative device bounds, packed
mask offset/length, copied linear color and a `foreground` flag. A foreground
layer carries canonical white; the caller supplies the text foreground when
composing it. Palette RGB values are decoded to linear color, while alpha stays
unencoded. Layers retain native order. Masks are tightly packed A8, with each
length equal to width times height; the info bounds enclose every layer.

| Bound | Limit |
|---|---:|
| Layers | 64 |
| Each layer and union | 2048 × 1024 device pixels |
| Packed mask data | 8 MiB |

Query does not write caller output. Fill stages all native results and masks,
validates complete metadata and both capacities, then copies both outputs.
Short buffers, late native errors, malformed metadata, unsupported formats and
overflow preserve all caller bytes and layer values. Empty output is canonical
zero bounds/counts. Missing interfaces, unsupported formats, capacity and general
native failure have separate checked faults. Every temporary reference/buffer is
released on every exit.

The Windows implementation uses actual retained Face3 recommendations and
Factory3 grayscale analysis without reopening, reshaping or another layout Draw.
Its A8/linear-color composition follows this project's established renderer
model. It does not claim parity with the source Windows BGRA/system-gamma path,
ClearType RGB, dilation, bitmap/SVG/COLR paint-tree rasterization, atlas caching,
forced positioning or complete Window text services. Broad font/platform/GPU
qualification remains separate.

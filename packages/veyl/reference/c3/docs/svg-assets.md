# Static SVG assets

`svg::parse` normalizes UTF8 vector XML into an explicitly owned parsed document.
Its registry stays on the main thread, remains address-stable and outlives every
handle access. Assignment aliases a lease. Use `clone`, `take`, `release`,
`downgrade` and checked weak `upgrade` explicitly. A parsed document is independent
of the source bytes after parse returns; no implicit retain or destructor applies.

```c3
svg::Registry vectors; vectors.init()!!;
image::Registry images; images.init()!!;
svg::Document icon=svg::parse(&vectors,icon_xml)!!;
image::Owner pixels=icon.rasterize(&images,{32,32},svg::Mode.ALPHA)!!;
icon.release()!!;
vectors.close()!!;
// Use pixels through Element.picture, Scene.sprite or CustomContext.sprite.
// Keep the image owner until the relevant frame/call admits its pixel copy.
pixels.release()!!;
images.close()!!;
```

`Document.size()` returns copied intrinsic width/height in 96-DPI CSS pixels and
the source element count. Raster sizes are exact output pixels, independently
scaled in X/Y like GPUI's ExactSize path. COLOR preserves raster colors; ALPHA
sets RGB to white and keeps coverage so the existing image tint colors an icon.
The returned image uses the existing immutable straight-alpha sRGB RGBA8 contract.
Tiny-skia premultiplied bytes are explicitly unpremultiplied for COLOR, with zero
RGB at zero alpha. ALPHA keeps white RGB even at zero alpha. Raster images survive
parsed-document retirement and use the existing checked image-owner lifecycle.

The static subset covers paths, shapes, fills/strokes, gradients, groups, local
references/transforms, clip paths and masks supported by the pinned native kernel.
Unsupported text/tspan/textPath, embedded raster images/feImage, foreignObject,
script, filter and animation/media elements reject with UNSUPPORTED_SVG. Nonlocal
hrefs reject; internal `#id` references work. Both embedded-data and string image
resolvers return no resource. System font discovery, text and raster-image Cargo
features are disabled. Other unsupported SVG/CSS semantics follow the pinned
parser; this is not a complete SVG validator or an OS sandbox.

Admission limits are 1 MiB UTF8 XML, 16,384 parser nodes, 128 ancestor levels,
intrinsic dimensions at most 1,000,000, and 1-4096 pixels per output dimension,
matching the existing static image resource bound. Raster storage is allocated
on request; the default shared atlas remains 512 by 512. Larger admitted rasters
use existing lazy image pages, bounded to seven extra pages and 64 MiB per atlas.
Nonrepresentable target/source scale rejects before rasterization. These bounds
do not establish a total CPU/memory budget for arbitrary vector complexity.
Normal builds are offline. Explicit `tools/bootstrap-svg.ps1` installs only
checksum-pinned development dependencies into the local project cache.

`CustomContext.sprite(owner,local_rect,tint)` borrows the checked image owner for
that PAINT call, translates local coordinates once, and copies admitted pixels
into the staged atlas under inherited clipping. The scope and source owner must
be valid. It also works with non-SVG images. Custom owned payloads still require
explicit adoption and a disposer. Element.picture retains its existing
contain/cover/stretch sizing, rounded masks, rectangular hits and staged rollback.

The native resvg/usvg/tiny-skia kernels are private implementation details behind
a versioned packet; public APIs contain C3 values and typed owners. This shares
the image path across design systems without introducing a Kit component.
Named providers and bounded parsed/raster reuse are available through
[SVG cache](svg-cache.md) and [asset sources](asset-sources.md). Paging,
SVG text/filters/embedded raster, full Svg Element transforms and automatic
DPI/supersampling remain separate.
See [T104 evidence](validation-history.md#validation-t104) and
[dependency notices](../third_party/svg-dependencies.md).

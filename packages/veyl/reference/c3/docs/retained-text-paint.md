# Painting original retained text layouts

The atlas accepts checked retained owners directly:

Retained and ordinary Atlas text now share exact floating-point font-size keys;
see [fractional text](fractional-text.md). Raster dimensions and crop coordinates
remain whole pixels.

```c3
text::Run full=atlas.prepare_line(line)!;
text::Run viewport=atlas.prepare_line_region(line,start,span)!;
text::WrappedRun rows=atlas.prepare_wrapped_line(wrapped)!;
scene.shaped_run(rows.run,x,y,ink)!;
```

`prepare_line` and `prepare_line_region` borrow the TextLine's original private
native layout. `prepare_wrapped_line` also borrows the original copied cluster
snapshot and stored row plan. They do not reopen/configure a layout, reshape text
or recompute wrapping. Returned Run values use the existing scene/atlas painting
path. Source/font/options/crop or width/clamp/alignment/phase remain cache keys.
Crop start/span are horizontal pixel values, not source-byte offsets.
Single-font retained lines share the ordinary single-font atlas key; mixed lines
use the existing ranged-font key.

The owners are borrowed for the call. No line/source owner is transferred into
the atlas. All fallible bounds/raster work stages before publishing atlas bytes,
cache entries, copied strings or shelf positions. Cache hits avoid native drawing.
Wrong-thread/stale owners and invalid/capacity requests fail before publication.
Empty originals preserve their actual line height without raster or cache entry;
an empty crop requires start zero and a nonzero span.

Font cache clear or provider changes invalidate FontIds, while independently owned
old lines and wrappers still paint their original native layouts. Keep their
TextSystem and source registry headers alive. The atlas holds copied coverage and
weak cache selectors, so releasing the final line/source owner can expire those
selectors. Passing a stale retained owner is rejected before cache lookup.

Wrapped painting accepts TextAlignment (START/CENTER/END) and a vertical subpixel
phase in [0,1). It preserves the existing logical clipped width, original row
geometry, native overhangs, full-cluster rendering and final-row clamp behavior.
The caller supplies clipping through the ordinary Scene API when needed.

This integrates monochrome retained originals with the explicit atlas/Scene path.
Wrapped [caret/hit/selection projection](wrapped-geometry.md) now uses the same row
origins and alignment. Retained styled/color painting, full physical glyph/runs and automatic Window/
Element text-service binding remain separate work. No new native ABI escapes into
public interfaces. See [T133 evidence](validation-history.md#validation-t133).

# Retained wrapped paint width

`Atlas.prepare_styled_wrapped_line` accepts a final `LinePaintWidth paint_width={}`
argument after alignment and vertical phase. Construct an enabled value with
`line_paint_width(width)`. The checked width is finite and between zero and
1,000,000; zero is distinct from the disabled default.

An enabled value aligns foreground masks, backgrounds and decorations within
that paint width. Without it, painting uses the retained wrap width, or the
original unwrapped width when wrapping is disabled. The operation keeps the
retained layout, wrap plan and reported measurements unchanged. It does not
reshape or rewrap. Invalid widths and failed rasterization publish no Atlas
metadata or pixels.

This follows pinned GPUI `WrappedLine::paint/paint_background` in
`text_system/line.rs`, commit `f0d896f2c18a543335eb155f729d36b624695591`,
Zed Industries, Apache-2.0. Its optional bounds width controls alignment; the
source does not install those bounds as a new clipping mask. This API does not
claim a complete Window paint-bounds or clipping facade.

Focused checked portable and native tests pass. The independent offscreen GPU
oracle passes 18 frames and 552,960 channel comparisons with zero mismatches.
It caught a preexisting wrapped-row precision bug: subtracting a distant source
row origin before native Draw changed fractional raster phase. Bounds and raster
transport now keep source origin separate from destination X, cancel coordinates
in widened callback arithmetic, then convert once to float. The oracle and its
comparison intervals were unchanged for this production fix.

Complete optimized Windows checked and portable unchecked suites pass the
1,126-input frozen milestone. Checked and unchecked independent GPU runs total
36 frames and 1,105,920 channel comparisons with zero mismatches. See
[validation](validation-wrapped-paint-width.md) and
[results](wrapped-paint-width-results.json). Wider phase, script, compositor and
platform qualification remains separate. Packet caching remains an optimization
opportunity.

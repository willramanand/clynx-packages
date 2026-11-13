# Dashed border style

`ui::BorderStyle` has SOLID (default) and DASHED. Select it with
`Element.border_style(style)` or the optional final argument to `Scene.border`,
`CustomContext.border` and `BorderWidths.coverage`. Width/radius setters and the
border style are independent properties. Focus rings keep their separate solid
style. Invalid enum values reject before scene/frame publication, including when
the shape would otherwise be culled.

The layout follows the pinned GPUI Windows shader. A nominal dash is twice the
border width and a gap is one width. Unrounded edges fit independently, beginning
and ending with a dash; short edges reduce their gap or become one continuous
dash. Rounded shapes use cumulative clockwise dash space through straight sides
and quarter-circle arcs. Each side uses its own width; a corner uses the slower
nonzero adjacent dash velocity. The available dash space adjusts the final period
so it fits an integer number of periods. These rules are not a general CSS dash
array API.

The original rectangle, corner radii and edge widths remain in the packet after
clipping, so a crop does not restart the phase. One solid/dashed style bit reuses
the existing border mode's stroke slot: packet size stays 128 bytes/eight
attributes. Solid coverage and corner/inner-ellipse masks stay shared.

Explicit guards define degenerate cases: absent widths never divide by zero,
zero-radius corners do not evaluate an undefined angle, and a lone unrounded side
uses the nonzero orientation at its corners. The latter avoids the pinned shader's
documented single-side corner limitation. A common UI/renderer preflight bounds
derived reciprocal width and worst-case float dash phase. Unrepresentable
calculations return `INVALID_RECT` from Scene/CPU queries or `INVALID_SCENE` for
forged renderer packets. This is an arithmetic representability guard, not an
arbitrary minimum authored width. Very small representable values are admitted;
GPU subnormal and extreme subpixel fidelity are not qualified.

`BorderWidths.coverage(bounds, corners, x, y, style)` is a CPU reference. Numeric
anchors, copied style lifetime and fault preservation have executed checks;
headless shader/pipeline validation has also run. [T102 evidence](validation-history.md#validation-t102)
records the exact scope. GPU pixel readback, live visual/DPI/performance review,
full combined-quad/style/refinement/layout services and other platforms remain.

# Corners, asymmetric borders and image masks

`ui::corners(top_left, top_right, bottom_right, bottom_left)` and
`ui::uniform_corners(radius)` create copied Corners values. Each value must be
finite and nonnegative. `clamped(bounds)` independently caps each radius to half
the shorter dimension, following pinned GPUI rather than CSS radius-sum scaling.
`Corners.coverage(bounds, x, y)` is a CPU antialiased outer-mask reference.

`ui::border_widths(top, right, bottom, left)` creates copied BorderWidths. Values
must be finite, nonnegative and at most 1,000,000 client pixels. The solid border
mask follows GPUI's quadrant-selected physical edges, zero-width suppression,
circular equal-width inner edge and approximate inner ellipse for unequal corner
widths. `BorderWidths.coverage(bounds, corners, x, y)` is its CPU reference.
These helpers do not establish CSS border geometry or pixel-exact GPU agreement.

Scene APIs share the original geometry after clipping:

- `rounded_corners(bounds, color, corners)` paints a solid fill.
- `border(bounds, color, widths, corners = {})` paints a border ring; an optional final BorderStyle selects SOLID or DASHED.
- `gradient_corners(bounds, gradient, corners)` adds the mask to a gradient.
- `sprite_run_masked(run, image_bounds, mask_bounds, corners, tint)` clips image
  UVs independently from the original rounded mask geometry.
- `shadow_corners(bounds, shadow, corners)` preserves separate per-corner blur
  source and original inset element masks.

Image runs refer to copied atlas pixels and keep the existing epoch/thread checks.
They do not retain the source image owner. An inset shadow contracts each hole
radius by spread, then clamps to the hole size; its element mask keeps the original
corners. Uniform shadow/fill entrypoints remain available.

Use `Element.corners(value)` and `Element.borders(widths, color)` for copied
descriptions. Later `rounded(radius)` or `border(width, color)` selects the uniform
variant; later asymmetric setters select the asymmetric variant. The frame copies
the values before caller mutation. Fills, gradients, images, shadows and focus
rings share the selected corners. Layout and hit testing retain their current
rectangular policy; these border APIs are paint styles and do not add native
layout border padding. Existing custom paint scopes have `rounded_corners`,
`gradient_corners`, `border` and `shadow_corners` with node-local coordinates.
Failed/uncommitted frames preserve prior output and identity.

The renderer packet is now eight float4 attributes, 128 bytes (16 more than T99's
112-byte packet). One attribute stores the source corner radii. Border mode 5
reuses the atlas payload for widths; inset shadows reuse it for original element
corners. Their checked mode contracts keep those values separate from real atlas
coordinates. Mixed legacy/explicit radii, invalid payloads and oversized corners
reject. This storage cost is explicit; performance remains unmeasured.

See [T101 evidence](validation-history.md#validation-t101) and [T102 dashed borders](dashed-borders.md).
Arbitrary stencil/path or
rounded subtree clipping, full Style/refinement/layout integration, GPU pixel
readback, live DPI/visual and broad performance qualification remain open.

BorderWidths.coverage and CustomContext.border accept the same optional final
BorderStyle. Element.border_style is independent of width/radius setters.

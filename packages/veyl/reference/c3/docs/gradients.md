# Two-stop gradients

`ui::linear_gradient(angle, from, to, space = SRGB)` returns a copied
`LinearGradient`. Each stop is `ui::color_stop(linear_color, percentage)`.
Colors use the existing linear RGB values; percentages are ordered within 0–1.
Angles are bounded to 0–360 degrees: 0 points up, 90 right, 180 down, 270 left.
360 canonicalizes to zero. `GradientSpace.OKLAB` selects Oklab interpolation.
Colors/alpha must be finite and within 0–1. Invalid inputs reject before scene
publication. Equal stops form a deterministic hard edge owned by the second stop.

`Scene.gradient(bounds, value, radius = 0, stroke = 0)` paints a gradient fill or
inward rounded stroke. The same curve/coverage path used by solid rounded shapes
applies; radius and stroke clamp to half the shortest dimension. Cropping retains
the original shape bounds, direction and stop positions. Fully clipped geometry
uses no scene capacity. Capacity and invalid-input failures leave output intact.

`Element.gradient(value)` selects a base gradient. A later `bg(color)` selects a
solid base; a later gradient selects the gradient again. Existing solid hover and
pressed colors override a gradient for their respective states. Returning to the
base state restores it. `CustomContext.gradient` paints the same primitive using
node-local coordinates within the existing checked paint scope. Failed frames
preserve the previous committed scene.

`LinearGradient.sample(original_bounds, x, y)` is a CPU color reference before
rounded coverage. The direction/aspect mapping follows the pinned GPUI Windows
shader, including its short-axis scaling and dominant-axis extent. It is not a
claim of complete CSS gradient geometry. Endpoint RGB is converted to encoded
sRGB for sRGB interpolation, or Oklab for Oklab interpolation; the result is
converted back to linear RGB for the existing sRGB output target. Alpha uses
straight interpolation, matching the selected GPUI policy. Oklab output clips
out-of-gamut linear components to 0–1. This renderer preserves its existing exact
sRGB transfer instead of the reference shader's gamma-2.2 approximation.

The current private instance packet has eight float4 attributes, 128 bytes versus
the initial 80. Two attributes store second color and direction/stops, and T101
adds per-corner radii. This increases instance storage/bandwidth by 48 bytes per quad. Color-space preparation
happens once when emitting the quad. No performance improvement is claimed; future
material batching/storage changes need measurements. Triangle/image/text/solid
modes reject incompatible gradient payloads.

See [T99 validation](validation-history.md#validation-t99). Dithering, multi-stop/radial gradients,
pattern/checkerboard backgrounds, complete Background/opacity/refinement APIs,
gradient path fills and broad visual/performance qualification remain. The actual
headless GPU pipeline validates; GPU pixel readback and live presentation have not
been executed for this slice.

T101 adds `gradient_corners` and Element corner styles; see [corners](corners.md).

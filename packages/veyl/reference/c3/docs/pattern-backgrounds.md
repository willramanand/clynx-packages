# Pattern backgrounds and image filtering

Ported from pinned GPUI f0d896f2 (Apache-2.0, see
[third-party notices](third-party-notices.md)): `color.rs` `pattern_slash` /
`checkerboard`, Windows `shaders.hlsl` `gradient_color` cases 2/3, and the
Windows sprite sampler.

## Patterns

`ui::pattern_slash(color, width, interval)` and `ui::checkerboard(color, size)`
return a checked `PatternBackground`; `Scene.pattern` / `Scene.pattern_corners`
paint it. Packet: `paint_mode` 6 (slash) / 7 (checkerboard), `gradient.xy` =
width, interval. Lengths are device pixels (not logical-scaled, as pinned
`paint_quad`), quantized to 1/255 steps and at least 1/255; stripe phase starts
at the unclipped bounds origin.

Deliberate difference: C3 keeps both lengths in exact separate lanes. Pinned
packs them into one f32, which is lossy (precision loss above ~1px, u32
overflow above ~257px), so large patterns differ from pinned on purpose.

## Image filtering

RGBA sprites (`image_mode` 1) are filtered bilinearly like pinned's single
`MIN_MAG_MIP_LINEAR` sampler. The generated wgpu bindings have no sampler
creation yet, so the shader does four `textureLoad`s; a hardware sampler is a
later tooling follow-up.

- Colour domain: filter in C3's linear domain; pinned filters sRGB-encoded
  UNORM texels (`directx_atlas.rs:185-190`, `directx_renderer.rs:27`). Visible
  difference at blend midpoints; not claimed equal.
- Addressing: clamps to the sprite's own untrimmed source run, carried in
  `gradient.xy` (origin) and `stop0/stop1` (size); zero falls back to the uv
  run. Pinned atlases have no padding and wrap-address, so pinned can bleed
  atlas neighbours at sprite edges; C3 does not.
- Clipping trims the uv run but not the source run, so visible pixels are
  identical clipped or unclipped. Validation requires the run inside its page
  and containing the uv run. View-cache replay shrinks the run to the copied
  patch (uv run plus one texel margin) before remapping it.

Not covered: element fill wiring for patterns, linear filtering for rotated
glyph sprites (both later follow-ups).

Checks: `tools/check-pattern-pixels.ps1` (pattern + animated image GPU readback
per backend), `tests/unit/patterns.c3` (encoding/validation).

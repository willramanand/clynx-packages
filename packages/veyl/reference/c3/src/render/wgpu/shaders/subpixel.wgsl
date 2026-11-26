enable dual_source_blending;
struct Out {
    @builtin(position) position: vec4f,
    @location(0) color: vec4f,
    @location(1) uv: vec2f,
    @location(2) @interpolate(flat) shape: vec4f,
    @location(3) @interpolate(flat) style: vec4f,
    @location(4) @interpolate(flat) color1: vec4f,
    @location(5) @interpolate(flat) gradient: vec4f,
    @location(6) @interpolate(flat) radii: vec4f,
    @location(7) @interpolate(flat) payload: vec4f,
};
@group(0) @binding(2) var coverage: texture_2d<f32>;

@vertex fn vs(@builtin(vertex_index) index: u32,
              @location(0) rect: vec4f, @location(1) color: vec4f,
              @location(2) uv: vec4f, @location(3) shape: vec4f,
              @location(4) style: vec4f, @location(5) color1: vec4f,
              @location(6) gradient: vec4f, @location(7) radii: vec4f) -> Out {
    let corners = array<vec2f, 6>(
        vec2f(0,0), vec2f(1,0), vec2f(0,1),
        vec2f(0,1), vec2f(1,0), vec2f(1,1));
    var result: Out;
    result.position = vec4f(rect.xy + corners[index] * rect.zw, 0, 1);
    if (style.w == 3) {
        result.position = vec4f(shape.xy + corners[index].x * shape.zw + corners[index].y * style.xy, 0, 1);
    }
    result.color = color;
    result.uv = uv.xy + corners[index] * uv.zw;
    result.shape = shape;
    result.style = style;
    result.color1 = color1;
    result.gradient = gradient;
    result.radii = radii;
    result.payload = uv;
    return result;
}

// Selected GPUI ClearType composition, Zed Industries, Apache-2.0.
// Alpha correction adapted from Microsoft Terminal dwrite.hlsl, revision
// 1283c0f5b99a2961673249fa77c6b986efb5086c.
// Copyright (c) Microsoft Corporation. Licensed under the MIT license.
// Coverage remains linear RGB; atlas alpha is deliberately ignored.
struct DualSource {
    @location(0) @blend_src(0) foreground: vec4f,
    @location(0) @blend_src(1) coverage: vec4f,
};
// Pinned HLSL color is encoded RGB. Encode only correction inputs;
// foreground output and attachment composition retain C3 linear RGB.
fn corrected_alpha(sample: vec3f, linear_ink: vec3f, contrast: f32, ratios: vec4f) -> vec3f {
    let ink = select(1.055 * pow(linear_ink, vec3f(1.0 / 2.4)) - vec3f(0.055),
                     linear_ink * 12.92, linear_ink <= vec3f(0.0031308));
    let brightness = dot(ink, vec3f(0.30, 0.59, 0.11));
    let enhanced = contrast * clamp(4.0 * (0.75 - brightness), 0.0, 1.0);
    let alpha = sample * (enhanced + 1.0) / (sample * enhanced + vec3f(1));
    let adjustment = ratios.x * ink + vec3f(ratios.y);
    let correction = adjustment * alpha + (ratios.z * ink + vec3f(ratios.w));
    return alpha + alpha * (vec3f(1) - alpha) * correction;
}
@fragment fn fs(in: Out) -> DualSource {
    if (in.style.w == 3 && (any(in.position.xy < in.radii.xy) || any(in.position.xy >= in.radii.zw))) { discard; }
    var sample = textureLoad(coverage, vec2i(floor(in.uv)), 0).rgb;
    if (in.gradient.y == 1) { sample = sample.bgr; }
    let alpha = corrected_alpha(sample, in.color.rgb, in.gradient.x, in.color1);
    var result: DualSource;
    result.foreground = vec4f(in.color.rgb, 1);
    result.coverage = vec4f(in.color.a * alpha, 1);
    return result;
}

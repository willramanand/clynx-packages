struct Out {
    @builtin(position) position: vec4f,
    @location(0) color: vec4f,
    @location(1) uv: vec2f,
    @location(2) @interpolate(flat) shape: vec4f,
    @location(3) @interpolate(flat) style: vec4f,
};
@group(0) @binding(0) var atlas: texture_2d<f32>;
@group(0) @binding(1) var images: texture_2d<f32>;

@vertex fn vs(@builtin(vertex_index) index: u32,
              @location(0) rect: vec4f, @location(1) color: vec4f,
              @location(2) uv: vec4f, @location(3) shape: vec4f,
              @location(4) style: vec4f) -> Out {
    let corners = array<vec2f, 6>(
        vec2f(0,0), vec2f(1,0), vec2f(0,1),
        vec2f(0,1), vec2f(1,0), vec2f(1,1));
    var result: Out;
    result.position = vec4f(rect.xy + corners[index] * rect.zw, 0, 1);
    result.color = color;
    result.uv = uv.xy + corners[index] * uv.zw;
    result.shape = shape;
    result.style = style;
    return result;
}

@fragment fn fs(in: Out) -> @location(0) vec4f {
    if (in.style.z > 0) {
        // RGBA8 sRGB sampling decodes RGB once; source alpha stays linear.
        return textureLoad(images, vec2i(floor(in.uv)), 0) * in.color;
    }
    var coverage = textureLoad(atlas, vec2i(floor(in.uv)), 0).r;
    if (in.style.x > 0 || in.style.y > 0) {
        let half_size = in.shape.zw * 0.5;
        let q = abs(in.position.xy - in.shape.xy - half_size) - half_size + vec2f(in.style.x);
        let distance = length(max(q, vec2f(0))) + min(max(q.x, q.y), 0) - in.style.x;
        var shape_coverage = clamp(0.5 - distance, 0, 1);
        if (in.style.y > 0 && in.style.y < min(half_size.x, half_size.y)) {
            shape_coverage -= clamp(0.5 - distance - in.style.y, 0, 1);
        }
        coverage *= shape_coverage;
    }
    return vec4f(in.color.rgb, in.color.a * coverage);
}

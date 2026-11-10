struct Out {
    @builtin(position) position: vec4f,
    @location(0) color: vec4f,
    @location(1) uv: vec2f,
};
@group(0) @binding(0) var atlas: texture_2d<f32>;

@vertex fn vs(@builtin(vertex_index) index: u32,
              @location(0) rect: vec4f, @location(1) color: vec4f,
              @location(2) uv: vec4f) -> Out {
    let corners = array<vec2f, 6>(
        vec2f(0,0), vec2f(1,0), vec2f(0,1),
        vec2f(0,1), vec2f(1,0), vec2f(1,1));
    var result: Out;
    result.position = vec4f(rect.xy + corners[index] * rect.zw, 0, 1);
    result.color = color;
    result.uv = uv.xy + corners[index] * uv.zw;
    return result;
}

@fragment fn fs(in: Out) -> @location(0) vec4f {
    let coverage = textureLoad(atlas, vec2i(floor(in.uv)), 0).r;
    return vec4f(in.color.rgb, in.color.a * coverage);
}

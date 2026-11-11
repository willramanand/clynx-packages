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

fn path_edge(a: vec2f, b: vec2f, p: vec2f) -> f32 {
    var first = a;
    var last = b;
    var sign = 1.0;
    if (a.x > b.x || (a.x == b.x && a.y > b.y)) {
        first = b;
        last = a;
        sign = -1.0;
    }
    return sign * ((last.x - first.x) * (p.y - first.y) - (last.y - first.y) * (p.x - first.x));
}
fn path_inside(a: vec2f, b: vec2f, p: vec2f) -> bool {
    let value = path_edge(a, b, p);
    return value > 0 || (value == 0 && (b.y < a.y || (b.y == a.y && b.x > a.x)));
}
@fragment fn fs(in: Out) -> @location(0) vec4f {
    if (in.style.z == 2) {
        let a = in.shape.xy;
        let b = in.shape.zw;
        let c = in.style.xy;
        let p = in.position.xy;
        if (!path_inside(a,b,p) || !path_inside(b,c,p) || !path_inside(c,a,p)) { discard; }
        return in.color;
    }
    if (in.style.z == 1) {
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

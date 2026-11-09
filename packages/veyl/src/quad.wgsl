struct Out {
    @builtin(position) position: vec4f,
    @location(0) color: vec4f,
};

@vertex fn vs(@builtin(vertex_index) index: u32,
              @location(0) rect: vec4f, @location(1) color: vec4f) -> Out {
    let corners = array<vec2f, 6>(
        vec2f(0,0), vec2f(1,0), vec2f(0,1),
        vec2f(0,1), vec2f(1,0), vec2f(1,1));
    var result: Out;
    result.position = vec4f(rect.xy + corners[index] * rect.zw, 0, 1);
    result.color = color;
    return result;
}

@fragment fn fs(in: Out) -> @location(0) vec4f { return in.color; }

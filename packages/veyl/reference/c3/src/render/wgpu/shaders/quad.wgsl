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
@group(0) @binding(0) var atlas: texture_2d<f32>;
@group(0) @binding(1) var images: texture_2d<f32>;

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
    if (style.w == 3 || style.w == 5) {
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
// Selected gradient mapping and Oklab conversion adapted from GPUI shaders.hlsl.
// Copyright Zed Industries, Apache-2.0; see docs/third-party-notices.md.
fn srgb_decode(c: vec3f) -> vec3f {
    return select(pow((c + vec3f(0.055)) / 1.055, vec3f(2.4)), c / 12.92, c <= vec3f(0.04045));
}
fn gradient_color(in: Out) -> vec4f {
    let offset = in.position.xy - in.shape.xy - in.shape.zw * 0.5;
    let extent = select(in.shape.w, in.shape.z, abs(in.gradient.x) > abs(in.gradient.y));
    let position = dot(offset, in.gradient.xy) / extent + 0.5;
    var t = select(0.0, 1.0, position >= in.gradient.w);
    if (in.gradient.z != in.gradient.w) {
        t = clamp((position - in.gradient.z) / (in.gradient.w - in.gradient.z), 0.0, 1.0);
    }
    let color = mix(in.color, in.color1, t);
    if (in.style.w == 1) { return vec4f(srgb_decode(color.rgb), color.a); }
    let lms = vec3f(color.r + 0.3963377774 * color.g + 0.2158037573 * color.b,
                   color.r - 0.1055613458 * color.g - 0.0638541728 * color.b,
                   color.r - 0.0894841775 * color.g - 1.2914855480 * color.b);
    let cube = lms * lms * lms;
    let linear = vec3f(4.0767416621 * cube.x - 3.3077115913 * cube.y + 0.2309699292 * cube.z,
                     -1.2684380046 * cube.x + 2.6097574011 * cube.y - 0.3413193965 * cube.z,
                     -0.0041960863 * cube.x - 0.7034186147 * cube.y + 1.7076147010 * cube.z);
    return vec4f(clamp(linear, vec3f(0), vec3f(1)), color.a);
}
// GPUI shaders.hlsl gradient_color cases 2 (PatternSlash) and 3 (Checkerboard),
// Zed Industries, Apache-2.0. Pattern coordinates are relative to the original
// (unclipped) bounds origin; gradient.xy carries the decoded width/interval.
fn pattern_color(in: Out) -> vec4f {
    let relative = in.position.xy - in.shape.xy;
    var color = in.color;
    if (in.style.w == 6) {
        let pattern_width = in.gradient.x;
        let pattern_height = pattern_width + in.gradient.y;
        let stripe_angle = 3.141592653589793 / 4.0;
        let pattern_period = pattern_height * sin(stripe_angle);
        // HLSL mul(float2, float2x2(c,-s,s,c)).x
        let rotated = relative.x * cos(stripe_angle) + relative.y * sin(stripe_angle);
        // HLSL fmod: quotient truncated toward zero.
        let pattern = rotated - trunc(rotated / pattern_period) * pattern_period;
        let distance = min(pattern, pattern_period - pattern) - pattern_period * (pattern_width / pattern_height) / 2.0;
        color.a *= clamp(0.5 - distance, 0.0, 1.0);
        return color;
    }
    let size = in.gradient.x;
    let index = floor(relative.x / size) + floor(relative.y / size);
    let colored = index - trunc(index / 2.0) * 2.0;
    color.a *= clamp(colored, 0.0, 1.0);
    return color;
}
// Bilinear image filtering matching GPUI's Windows sprite sampler
// (D3D11_FILTER_MIN_MAG_MIP_LINEAR on single-mip atlas textures). Filter in
// C3's linear domain; pinned filters sRGB-encoded UNORM texels
// (directx_atlas.rs:185-190, directx_renderer.rs:27) - visible midpoint
// difference. Addressing clamps to the sprite's untrimmed source run
// (gradient lanes; payload uv run when zero), so unpadded atlas neighbours
// never bleed in and clipping never changes visible texels.
fn sample_image(uv: vec2f, run: vec4f) -> vec4f {
    let size = vec2i(textureDimensions(images));
    let first = clamp(vec2i(floor(run.xy)), vec2i(0), size - vec2i(1));
    let last = clamp(vec2i(ceil(run.xy + run.zw)) - vec2i(1), first, size - vec2i(1));
    let p = uv - vec2f(0.5);
    let base = floor(p);
    let f = p - base;
    let low = clamp(vec2i(base), first, last);
    let high = clamp(vec2i(base) + vec2i(1), first, last);
    let top = mix(textureLoad(images, low, 0), textureLoad(images, vec2i(high.x, low.y), 0), f.x);
    let bottom = mix(textureLoad(images, vec2i(low.x, high.y), 0), textureLoad(images, high, 0), f.x);
    return mix(top, bottom, f.y);
}
// Selected GPUI Gaussian shadow integral. Evaluate its vertical Gaussian in
// dimensionless units to avoid density overflow for very small positive sigma.
fn pick_radius(radii: vec4f, point: vec2f) -> f32 {
    if (point.x < 0) { return select(radii.w, radii.x, point.y < 0); }
    return select(radii.z, radii.y, point.y < 0);
}
fn source_radii(in: Out) -> vec4f {
    return select(in.radii, vec4f(in.style.x), all(in.radii == vec4f(0)));
}
fn quad_distance(q: vec2f, radius: f32) -> f32 {
    return length(max(q, vec2f(0))) + min(max(q.x, q.y), 0) - radius;
}
fn rounded_mask(shape: vec4f, radii: vec4f, point: vec2f) -> f32 {
    if (shape.z <= 0 || shape.w <= 0) { return 0; }
    let half_size = shape.zw * 0.5;
    let delta = point - shape.xy - half_size;
    let radius = pick_radius(radii, delta);
    let q = abs(delta) - half_size + vec2f(radius);
    let distance = quad_distance(q, radius);
    return clamp(0.5 - distance, 0.0, 1.0);
}
fn shadow_erf(value: vec2f) -> vec2f {
    let a = abs(value);
    let polynomial = vec2f(1) + (vec2f(0.278393) + (vec2f(0.230389) + 0.078108 * a * a) * a) * a;
    let square = polynomial * polynomial;
    return sign(value) * (vec2f(1) - vec2f(1) / (square * square));
}
fn shadow_mask(in: Out) -> f32 {
    let sigma = in.style.y;
    var alpha = 0.0;
    if (in.shape.z > 0 && in.shape.w > 0) {
        if (sigma == 0) { alpha = rounded_mask(in.shape, source_radii(in), in.position.xy); }
        else {
            let half_size = in.shape.zw * 0.5;
            let point = in.position.xy - in.shape.xy - half_size;
            let radius = pick_radius(source_radii(in), point);
            let low = max((point.y - half_size.y) / sigma, -3.0);
            let high = min((point.y + half_size.y) / sigma, 3.0);
            if (high > low) {
                let step = (high - low) * 0.25;
                for (var i = 0u; i < 4u; i++) {
                    let u = low + (f32(i) + 0.5) * step;
                    let y = point.y - u * sigma;
                    let delta = min(half_size.y - radius - abs(y), 0.0);
                    let curved = half_size.x - radius + sqrt(max(0.0, radius * radius - delta * delta));
                    let integral = 0.5 * shadow_erf(((point.x + vec2f(-curved, curved)) * 0.70710678118) / sigma);
                    alpha += (integral.y - integral.x) * exp(-0.5 * u * u) * 0.3989422804 * step;
                }
            }
        }
    }
    alpha = clamp(alpha, 0.0, 1.0);
    if (in.style.z == 4) {
        let element_radii = select(in.payload, vec4f(in.gradient.x), all(in.payload == vec4f(0)));
        alpha = (1.0 - alpha) * rounded_mask(in.color1, element_radii, in.position.xy);
    }
    return alpha;
}
fn corner_dash_velocity(first: f32, second: f32) -> f32 {
    if (first == 0) { return second; }
    if (second == 0) { return first; }
    return min(first, second);
}
fn dash_alpha(phase: f32, period: f32, dash_length: f32, velocity: f32) -> f32 {
    if (velocity <= 0 || period <= 0) { return 1; }
    let value = phase + period * 0.5 - dash_length * 0.5;
    // HLSL fmod uses a quotient truncated toward zero.
    let centered = value - trunc(value / period) * period - period * 0.5;
    return clamp(0.5 - (abs(centered) - dash_length * 0.5) / velocity, 0.0, 1.0);
}
fn border_dashes(in: Out) -> f32 {
    let local = in.position.xy - in.shape.xy;
    let point = local - in.shape.zw * 0.5;
    let radius = pick_radius(in.radii, point);
    let corner = abs(point) - in.shape.zw * 0.5 + vec2f(radius);
    let unrounded = all(in.radii == vec4f(0));
    var horizontal = corner.x < corner.y;
    var phase = 0.0;
    var extent = 0.0;
    var velocity = 0.0;
    if (unrounded) {
        let horizontal_width = max(in.payload.x, in.payload.z);
        let vertical_width = max(in.payload.y, in.payload.w);
        if ((horizontal && horizontal_width == 0) || (!horizontal && vertical_width == 0)) { horizontal = !horizontal; }
        let width = select(vertical_width, horizontal_width, horizontal);
        if (width == 0) { return 1; }
        velocity = (1.0 / 3.0) / width;
        phase = select(local.y, local.x, horizontal) * velocity;
        extent = select(in.shape.w, in.shape.z, horizontal) * velocity;
    } else {
        var speeds = vec4f(0);
        if (in.payload.x > 0) { speeds.x = (1.0 / 3.0) / in.payload.x; }
        if (in.payload.y > 0) { speeds.y = (1.0 / 3.0) / in.payload.y; }
        if (in.payload.z > 0) { speeds.z = (1.0 / 3.0) / in.payload.z; }
        if (in.payload.w > 0) { speeds.w = (1.0 / 3.0) / in.payload.w; }
        let vtr = corner_dash_velocity(speeds.x, speeds.y);
        let vbr = corner_dash_velocity(speeds.z, speeds.y);
        let vbl = corner_dash_velocity(speeds.z, speeds.w);
        let vtl = corner_dash_velocity(speeds.x, speeds.w);
        let tr = (in.shape.z - in.radii.x - in.radii.y) * speeds.x;
        let right = tr + in.radii.y * 1.57079632679 * vtr;
        let br = right + (in.shape.w - in.radii.y - in.radii.z) * speeds.y;
        let bottom = br + in.radii.z * 1.57079632679 * vbr;
        let bl = bottom + (in.shape.z - in.radii.z - in.radii.w) * speeds.z;
        let left = bl + in.radii.w * 1.57079632679 * vbl;
        let tl = left + (in.shape.w - in.radii.w - in.radii.x) * speeds.w;
        extent = tl + in.radii.x * 1.57079632679 * vtl;
        if (corner.x >= 0 && corner.y >= 0) {
            var arc = 0.0;
            if (radius > 0) { arc = atan2(corner.y, corner.x) * radius; }
            if (point.x >= 0) {
                if (point.y < 0) { velocity = vtr; phase = right - arc * velocity; }
                else { velocity = vbr; phase = br + arc * velocity; }
            } else {
                if (point.y >= 0) { velocity = vbl; phase = left - arc * velocity; }
                else { velocity = vtl; phase = tl + arc * velocity; }
            }
        } else if (horizontal) {
            if (point.y < 0) { velocity = speeds.x; phase = (local.x - in.radii.x) * velocity; }
            else { velocity = speeds.z; phase = bl - (local.x - in.radii.w) * velocity; }
        } else {
            if (point.x < 0) { velocity = speeds.w; phase = tl - (local.y - in.radii.x) * velocity; }
            else { velocity = speeds.y; phase = right + (local.y - in.radii.y) * velocity; }
        }
    }
    if (velocity <= 0) { return 1; }
    let dash_length = 2.0 / 3.0;
    if (unrounded) { extent -= dash_length; }
    if (extent >= 1) { return dash_alpha(phase, extent / floor(extent), dash_length, velocity); }
    if (unrounded && extent > dash_length) { return dash_alpha(phase, extent, dash_length, velocity); }
    return 1;
}
// Selected GPUI asymmetric border inner-edge approximation and dash layout.
fn border_mask(in: Out) -> f32 {
    if (all(in.payload == vec4f(0))) { return 0; }
    let half_size = in.shape.zw * 0.5;
    let point = in.position.xy - in.shape.xy - half_size;
    let radius = pick_radius(in.radii, point);
    var border = vec2f(select(in.payload.y, in.payload.w, point.x < 0), select(in.payload.z, in.payload.x, point.y < 0));
    border = select(border, vec2f(-0.5), border == vec2f(0));
    let corner = abs(point) - half_size + vec2f(radius);
    let straight = corner - vec2f(radius) + border;
    let outer = quad_distance(corner, radius);
    var inner = 0.0;
    if (corner.x <= 0 || corner.y <= 0) { inner = -max(straight.x, straight.y); }
    else if (straight.x > 0 || straight.y > 0) { inner = -1; }
    else if (border.x == border.y) { inner = -(outer + border.x); }
    else {
        let ellipse = max(vec2f(radius) - border, vec2f(0));
        if (ellipse.x == 0 || ellipse.y == 0) { inner = -1; }
        else { inner = (1 - length(corner / ellipse)) * (ellipse.x + ellipse.y) * 0.5; }
    }
    var coverage = clamp(0.5 - inner, 0.0, 1.0) * clamp(0.5 - outer, 0.0, 1.0);
    if (in.style.y == 1 && coverage > 0) { coverage *= border_dashes(in); }
    return coverage;
}
// Selected analytic GPUI Windows underline formula, Zed Industries, Apache-2.0.
fn underline_mask(in: Out) -> f32 {
    let height = in.shape.w;
    let st = (in.position.xy - in.shape.xy) / height - vec2f(0, 0.5);
    let frequency = (3.141592653589793 * 2.0 * in.style.y) / height;
    let amplitude = (in.style.y * 0.8) / height;
    let sine = sin(st.x * frequency) * amplitude;
    let derivative = cos(st.x * frequency) * amplitude * frequency;
    let distance = (st.y - sine) / sqrt(1.0 + derivative * derivative) * height;
    return clamp(0.5 - (abs(distance) - in.style.y * 0.5), 0.0, 1.0);
}
// GPUI alpha_correction.hlsl / Microsoft Terminal dwrite.cpp, Apache-2.0 / MIT.
// Copyright Zed Industries and Microsoft Corporation; see third-party notices.
// Encode only brightness input; C3 ink RGB and attachment blending stay linear.
fn grayscale_glyph(in: Out) -> vec4f {
    let encoded = select(1.055 * pow(in.color.rgb, vec3f(1.0 / 2.4)) - vec3f(0.055),
                         in.color.rgb * 12.92, in.color.rgb <= vec3f(0.0031308));
    let brightness = dot(encoded, vec3f(0.30, 0.59, 0.11));
    let k = in.gradient.x * clamp(4.0 * (0.75 - brightness), 0.0, 1.0);
    let raw = textureLoad(atlas, vec2i(floor(in.uv)), 0).r;
    let x = raw * (k + 1.0) / (raw * k + 1.0);
    let y = x + x * (1.0 - x) * ((in.color1.x * brightness + in.color1.y) * x + in.color1.z * brightness + in.color1.w);
    return vec4f(in.color.rgb, clamp(y * in.color.a, 0.0, 1.0));
}
@fragment fn fs(in: Out) -> @location(0) vec4f {
    let transformed = in.style.w == 3 || in.style.w == 5;
    if (transformed && (any(in.position.xy < in.radii.xy) || any(in.position.xy >= in.radii.zw))) { discard; }
    if (in.style.z == 8) { return grayscale_glyph(in); }
    if (in.style.z == 6) { return vec4f(in.color.rgb, in.color.a * underline_mask(in)); }
    if (in.style.z == 3 || in.style.z == 4) { return vec4f(in.color.rgb, in.color.a * shadow_mask(in)); }
    if (in.style.z == 5) { return vec4f(in.color.rgb, in.color.a * border_mask(in)); }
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
        var sample = sample_image(in.uv, select(in.payload, in.gradient, in.gradient.z > 0.0));
        // GPUI polychrome coefficients in C3's sampled linear RGB domain.
        // Alpha is untouched; tint follows luma conversion.
        if (in.style.w == 4 || in.style.w == 5) { sample = vec4f(vec3f(dot(sample.rgb, vec3f(0.2126, 0.7152, 0.0722))), sample.a); }
        var color = sample * in.color;
        if (!transformed && any(in.radii != vec4f(0))) { color.a *= rounded_mask(in.shape, in.radii, in.position.xy); }
        return color;
    }
    var color = in.color;
    var coverage = 1.0;
    if (in.style.w == 0 || transformed) { coverage = textureLoad(atlas, vec2i(floor(in.uv)), 0).r; }
    else if (in.style.w == 6 || in.style.w == 7) { color = pattern_color(in); }
    else { color = gradient_color(in); }
    if (!transformed && (in.style.x > 0 || in.style.y > 0 || any(in.radii != vec4f(0)))) {
        let half_size = in.shape.zw * 0.5;
        let point = in.position.xy - in.shape.xy - half_size;
        let radius = pick_radius(source_radii(in), point);
        let q = abs(point) - half_size + vec2f(radius);
        let distance = quad_distance(q, radius);
        var shape_coverage = clamp(0.5 - distance, 0, 1);
        if (in.style.y > 0 && in.style.y < min(half_size.x, half_size.y)) {
            shape_coverage -= clamp(0.5 - distance - in.style.y, 0, 1);
        }
        coverage *= shape_coverage;
    }
    return vec4f(color.rgb, color.a * coverage);
}

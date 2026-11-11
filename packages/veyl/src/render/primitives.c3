module gpu;
import std::math, input, text, image;

excuse { INITIALIZATION_FAILED, RENDER_FAILED, INVALID_SCENE, WRONG_THREAD }
// Five float4 instance attributes: rect, linear color, atlas, original shape,
// radius/stroke/reserved. Triangle mode (2) uses shape.xy/zw and radius/stroke
// for its three client-pixel points; rect is its clipped bounding rectangle.
// Shape coordinates remain in client pixels when rect
// coordinates are converted to clip space by the renderer.
struct Quad
{
    float x, y, width, height, r, g, b, a, u, v, uw, vh;
    float shape_x, shape_y, shape_width, shape_height, radius, stroke, image_mode, reserved1;
}
$assert Quad::size == 80 && $reflect(Quad.r).offset == 16 && $reflect(Quad.u).offset == 32 &&
    $reflect(Quad.shape_x).offset == 48 && $reflect(Quad.radius).offset == 64 : "Quad must match five shader float4 attributes";
alias Input = input::Batch;
const QUAD_CAPACITY = 8192;

fn bool valid_shape(Quad q) @private
{
    if (!math::is_finite(q.shape_x) || !math::is_finite(q.shape_y) ||
        !math::is_finite(q.shape_width) || !math::is_finite(q.shape_height) ||
        !math::is_finite(q.radius) || !math::is_finite(q.stroke) || q.reserved1) return false;
    if (q.image_mode == 2)
    {
        double area=((double)q.shape_width-q.shape_x)*((double)q.stroke-q.shape_y)-((double)q.shape_height-q.shape_y)*((double)q.radius-q.shape_x);
        float left=math::min(q.shape_x,math::min(q.shape_width,q.radius));
        float top=math::min(q.shape_y,math::min(q.shape_height,q.stroke));
        float right=math::max(q.shape_x,math::max(q.shape_width,q.radius));
        float bottom=math::max(q.shape_y,math::max(q.shape_height,q.stroke));
        return area > 0 && left >= -1000000 && top >= -1000000 && right <= 1000000 && bottom <= 1000000 &&
            q.x >= left && q.y >= top && q.x+q.width <= right && q.y+q.height <= bottom && !q.u && !q.v && !q.uw && !q.vh;
    }
    if (q.radius < 0 || q.stroke < 0 || q.shape_width < 0 || q.shape_height < 0 || (q.image_mode != 0 && q.image_mode != 1)) return false;
    if (q.image_mode && (q.radius || q.stroke)) return false;
    if (!q.radius && !q.stroke) return true;
    float half = (q.shape_width < q.shape_height ? q.shape_width : q.shape_height) / 2;
    return q.radius <= half && q.stroke <= half &&
        math::is_finite(q.shape_x + q.shape_width) && math::is_finite(q.shape_y + q.shape_height) &&
        q.x >= q.shape_x && q.y >= q.shape_y &&
        q.x + q.width <= q.shape_x + q.shape_width && q.y + q.height <= q.shape_y + q.shape_height &&
        !q.u && !q.v && !q.uw && !q.vh;
}
fn bool valid_quad(Quad q) @private =>
    math::is_finite(q.x) && math::is_finite(q.y) && math::is_finite(q.width) && math::is_finite(q.height) &&
    q.width >= 0 && q.height >= 0 && math::is_finite(q.x + q.width) && math::is_finite(q.y + q.height) &&
    math::is_finite(q.r) && math::is_finite(q.g) && math::is_finite(q.b) && math::is_finite(q.a) &&
    math::is_finite(q.u) && math::is_finite(q.v) && math::is_finite(q.uw) && math::is_finite(q.vh) &&
    q.u >= 0 && q.v >= 0 && q.u < (q.image_mode ? image::WIDTH : text::WIDTH) && q.v < (q.image_mode ? image::HEIGHT : text::HEIGHT) &&
    q.uw >= 0 && q.vh >= 0 && q.u + q.uw <= (q.image_mode ? image::WIDTH : text::WIDTH) &&
    q.v + q.vh <= (q.image_mode ? image::HEIGHT : text::HEIGHT) && valid_shape(q);
fn void? validate_scene(Quad[] quads, char[] pixels = {}, char[] image_pixels = {})
{
    if (quads.len > QUAD_CAPACITY) return INVALID_SCENE~;
    if (pixels.len && pixels.len != text::WIDTH * text::HEIGHT) return INVALID_SCENE~;
    if (pixels.len && pixels[0] != 255) return INVALID_SCENE~;
    if (image_pixels.len && image_pixels.len != image::WIDTH * image::HEIGHT * image::CHANNELS) return INVALID_SCENE~;
    foreach (quad : quads)
    {
        if (!valid_quad(quad) || (quad.image_mode == 1 && !image_pixels.len) ||
            (!quad.image_mode && !pixels.len && (quad.u || quad.v || quad.uw || quad.vh))) return INVALID_SCENE~;
    }
}

module gpu;
import std::math, input, text;

excuse { INITIALIZATION_FAILED, RENDER_FAILED, INVALID_SCENE, WRONG_THREAD }
struct Quad { float x, y, width, height, r, g, b, a, u, v, uw, vh; }
alias Input = input::Batch;
const QUAD_CAPACITY = 8192;

fn bool valid_quad(Quad q) @private =>
    math::is_finite(q.x) && math::is_finite(q.y) && math::is_finite(q.width) && math::is_finite(q.height) &&
    q.width >= 0 && q.height >= 0 && math::is_finite(q.x + q.width) && math::is_finite(q.y + q.height) &&
    math::is_finite(q.r) && math::is_finite(q.g) && math::is_finite(q.b) && math::is_finite(q.a) &&
    math::is_finite(q.u) && math::is_finite(q.v) && math::is_finite(q.uw) && math::is_finite(q.vh) &&
    q.u >= 0 && q.v >= 0 && q.u < text::WIDTH && q.v < text::HEIGHT &&
    q.uw >= 0 && q.vh >= 0 && q.u + q.uw <= text::WIDTH && q.v + q.vh <= text::HEIGHT;
fn void? validate_scene(Quad[] quads, char[] pixels = {})
{
    if (quads.len > QUAD_CAPACITY) return INVALID_SCENE~;
    if (pixels.len && pixels.len != text::WIDTH * text::HEIGHT) return INVALID_SCENE~;
    if (pixels.len && pixels[0] != 255) return INVALID_SCENE~;
    foreach (quad : quads)
    {
        if (!valid_quad(quad) || (!pixels.len && (quad.u || quad.v || quad.uw || quad.vh))) return INVALID_SCENE~;
    }
}

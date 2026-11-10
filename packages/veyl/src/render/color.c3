// Portable rendering values. RGB intensities are linear; alpha is unencoded.
module render::color;
import std::math;
struct Linear { float r, g, b, a; }
fn float decode(uint byte) @private
{
    float value = (float)byte / 255.0f;
    return value <= 0.04045f ? value / 12.92f : math::pow((value + 0.055f) / 1.055f, 2.4f);
}
fn Linear srgb(uint rgb) => {decode((rgb >> 16) & 255), decode((rgb >> 8) & 255), decode(rgb & 255), 1};

// Portable rendering values. RGB intensities are linear; alpha is unencoded.
module render::color;
import std::math;
struct Linear { float r, g, b, a; }
fn bool Linear.bounded(self) => math::is_finite(self.r) && math::is_finite(self.g) && math::is_finite(self.b) && math::is_finite(self.a) && self.r>=0 && self.r<=1 && self.g>=0 && self.g<=1 && self.b>=0 && self.b<=1 && self.a>=0 && self.a<=1;
fn float encode_channel(float value) => value <= 0.0031308f ? value*12.92f : 1.055f*math::pow(value,1.0f/2.4f)-0.055f;
fn float decode_channel(float value) => value <= 0.04045f ? value/12.92f : math::pow((value+0.055f)/1.055f,2.4f);
fn float decode(uint byte) @private
{
    float value = (float)byte / 255.0f;
    return value <= 0.04045f ? value / 12.92f : math::pow((value + 0.055f) / 1.055f, 2.4f);
}
fn Linear srgb(uint rgb) => {decode((rgb >> 16) & 255), decode((rgb >> 8) & 255), decode(rgb & 255), 1};

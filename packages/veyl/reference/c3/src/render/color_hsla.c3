// HSLA colour helpers over the linear render colour (W1.5 step G1). Adapts
// pinned GPUI f0d896f2c18a543335eb155f729d36b624695591 crates/gpui/src/color.rs
// Hsla, Rgba conversions and hex parsing, Copyright Zed Industries,
// Apache-2.0; see third_party/gpui/LICENSE-APACHE.txt.
// Deviations (design D3): blend is source-over in sRGB-encoded space with
// source-over result alpha (pinned Rgba::blend/Hsla::blend keep the base alpha
// and mix HSLA components); hex parsing needs a leading '#', is bounded to 9
// bytes after trimming ASCII whitespace and never allocates; GREEN is pure
// green (h 1/3, s 1, l 0.5), where pinned green() is the darker l 0.25.
module render::color;
import std::math;
excuse { INVALID_COLOR }

// Hue, saturation, lightness in 0..1 (hue in turns), unencoded alpha.
// Channels are sRGB-encoded, like CSS hsl(); to_linear() decodes.
struct Hsla { float h, s, l, a; }

// sRGB-encoded straight-alpha RGB; the blend and conversion space.
struct Encoded @private { float r, g, b, a; }

fn float clamp01(float value) @private => value > 0 ? (value < 1 ? value : 1) : 0;

// Clamps every component into 0..1 (NaN becomes 0), like pinned hsla().
fn Hsla hsla(float h, float s, float l, float a) => {clamp01(h), clamp01(s), clamp01(l), clamp01(a)};

const Hsla BLACK = {0, 0, 0, 1};
const Hsla WHITE = {0, 0, 1, 1};
const Hsla RED = {0, 1, 0.5f, 1};
const Hsla GREEN = {1.0f / 3.0f, 1, 0.5f, 1};
const Hsla BLUE = {2.0f / 3.0f, 1, 0.5f, 1};
const Hsla TRANSPARENT_BLACK = {0, 0, 0, 0};

// Pinned color.rs Hsla -> Rgba. h == 1 lands in the last sextant and wraps to red.
fn Encoded hsla_to_encoded(Hsla color) @private
{
    float h = clamp01(color.h) * 6.0f;
    float s = clamp01(color.s);
    float l = clamp01(color.l);
    float c = (1.0f - math::abs(2.0f * l - 1.0f)) * s;
    int sector = (int)h;
    float within = h - (float)((sector / 2) * 2);
    float x = c * (1.0f - math::abs(within - 1.0f));
    float m = l - c / 2.0f;
    float cm = c + m;
    float xm = x + m;
    float alpha = clamp01(color.a);
    switch (sector)
    {
        case 0: return {cm, xm, m, alpha};
        case 1: return {xm, cm, m, alpha};
        case 2: return {m, cm, xm, alpha};
        case 3: return {m, xm, cm, alpha};
        case 4: return {xm, m, cm, alpha};
        default: return {cm, m, xm, alpha};
    }
}

// Pinned color.rs Rgba -> Hsla on encoded values.
fn Hsla encoded_to_hsla(Encoded color) @private
{
    float r = clamp01(color.r);
    float g = clamp01(color.g);
    float b = clamp01(color.b);
    float max = r > g ? (r > b ? r : b) : (g > b ? g : b);
    float min = r < g ? (r < b ? r : b) : (g < b ? g : b);
    float delta = max - min;
    float l = (max + min) / 2.0f;
    float s = (l == 0 || delta == 0) ? 0 : (l < 0.5f ? delta / (2.0f * l) : delta / (2.0f - 2.0f * l));
    float h = 0;
    if (delta != 0)
    {
        if (max == r)
        {
            float sextant = (g - b) / delta;
            if (sextant < 0) sextant += 6.0f;
            h = sextant / 6.0f;
        }
        else if (max == g)
        {
            h = ((b - r) / delta + 2.0f) / 6.0f;
        }
        else
        {
            h = ((r - g) / delta + 4.0f) / 6.0f;
        }
    }
    return hsla(h, s, l, color.a);
}

fn Encoded Linear.to_encoded(self) => {encode_channel(self.r), encode_channel(self.g), encode_channel(self.b), self.a};
fn Linear Encoded.to_linear(self) => {decode_channel(self.r), decode_channel(self.g), decode_channel(self.b), self.a};

// Source-over of straight-alpha colours; result alpha follows source-over (D3).
fn Encoded Encoded.over(self, Encoded source)
{
    float sa = clamp01(source.a);
    float ba = clamp01(self.a);
    if (sa >= 1.0f) return {source.r, source.g, source.b, 1};
    if (sa <= 0) return self;
    float keep = ba * (1.0f - sa);
    float alpha = sa + keep;
    return {(source.r * sa + self.r * keep) / alpha, (source.g * sa + self.g * keep) / alpha,
        (source.b * sa + self.b * keep) / alpha, alpha};
}

fn Linear Hsla.to_linear(self) => hsla_to_encoded(self).to_linear();
fn Hsla Linear.to_hsla(self) => encoded_to_hsla(self.to_encoded());

fn bool Hsla.is_transparent(self) => self.a == 0;
fn bool Hsla.is_opaque(self) => self.a == 1;
// Multiplies alpha by factor (negative becomes 0); the result stays in 0..1.
fn Hsla Hsla.opacity(self, float factor) => hsla(self.h, self.s, self.l, self.a * (factor > 0 ? factor : 0));
fn Hsla Hsla.alpha(self, float alpha) => hsla(self.h, self.s, self.l, alpha);
// Removes factor (clamped to 0..1) of the alpha: factor 1 is fully transparent.
fn Hsla Hsla.fade_out(self, float factor) => hsla(self.h, self.s, self.l, self.a * (1.0f - clamp01(factor)));
fn Hsla Hsla.grayscale(self) => {self.h, 0, self.l, self.a};
// self under source: source-over in sRGB-encoded space (D3).
fn Hsla Hsla.blend(self, Hsla source) => encoded_to_hsla(hsla_to_encoded(self).over(hsla_to_encoded(source)));

fn bool Linear.is_transparent(self) => self.a == 0;
fn bool Linear.is_opaque(self) => self.a == 1;
fn Linear Linear.opacity(self, float factor)
{
    float alpha = clamp01(self.a * (factor > 0 ? factor : 0));
    return {self.r, self.g, self.b, alpha};
}
fn Linear Linear.alpha(self, float alpha) => {self.r, self.g, self.b, clamp01(alpha)};
// self under source: source-over in sRGB-encoded space (D3).
fn Linear Linear.blend(self, Linear source) => self.to_encoded().over(source.to_encoded()).to_linear();

fn int hex_nibble(char c) @private
{
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

fn bool hex_space(char c) @private => c == ' ' || c == '\t' || c == '\n' || c == '\r';

// "#rgb", "#rgba", "#rrggbb" or "#rrggbbaa" (ASCII hex, either case). Untrusted
// input: at most 9 bytes survive the trim, nothing is allocated. RGB bytes are
// sRGB-decoded to linear intensity, alpha stays unencoded (matches srgb()).
fn Linear? parse_hex(String text)
{
    sz start = 0;
    sz end = text.len;
    while (start < end && hex_space(text[start])) start++;
    while (end > start && hex_space(text[end - 1])) end--;
    sz length = end - start;
    if (length > 9 || length < 4 || text[start] != '#') return INVALID_COLOR~;
    sz digits = length - 1;
    if (digits != 3 && digits != 4 && digits != 6 && digits != 8) return INVALID_COLOR~;
    int[4] channel = {0, 0, 0, 255};
    bool short_form = digits < 6;
    sz count = short_form ? digits : digits / 2;
    for (sz i = 0; i < count; i++)
    {
        sz at = start + 1 + (short_form ? i : i * 2);
        int high = hex_nibble(text[at]);
        int low = short_form ? high : hex_nibble(text[at + 1]);
        if (high < 0 || low < 0) return INVALID_COLOR~;
        channel[i] = short_form ? high * 17 : high * 16 + low;
    }
    return {decode_channel((float)channel[0] / 255.0f), decode_channel((float)channel[1] / 255.0f),
        decode_channel((float)channel[2] / 255.0f), (float)channel[3] / 255.0f};
}

module color_hsla_checks;
import render::color, std::math, std::io, libc;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("COLOR HSLA CHECK FAILED: %s", message); libc::exit(1); }
}
fn bool near(float a, float b, float tolerance = 0.0001f) => math::abs(a - b) <= tolerance;
fn bool near_linear(color::Linear a, color::Linear b, float tolerance = 0.0001f)
    => near(a.r, b.r, tolerance) && near(a.g, b.g, tolerance) && near(a.b, b.b, tolerance) && near(a.a, b.a, tolerance);
fn bool near_hsla(color::Hsla a, color::Hsla b, float tolerance = 0.0001f)
    => near(a.h, b.h, tolerance) && near(a.s, b.s, tolerance) && near(a.l, b.l, tolerance) && near(a.a, b.a, tolerance);
fn bool rejects(String text)
{
    if (catch error = color::parse_hex(text)) return error == color::INVALID_COLOR;
    return false;
}
fn bool hex_is(String text, uint rgb, float alpha)
{
    color::Linear? parsed = color::parse_hex(text);
    if (catch parsed) return false;
    color::Linear expected = color::srgb(rgb);
    return near_linear(parsed, {expected.r, expected.g, expected.b, alpha}, 0.00001f);
}
fn float encoded(float linear) => color::encode_channel(linear);

fn void primaries()
{
    check(near_linear(color::RED.to_linear(), {1, 0, 0, 1}), "red hsla is linear (1,0,0)");
    check(near_linear(color::GREEN.to_linear(), {0, 1, 0, 1}), "green hsla is linear (0,1,0)");
    check(near_linear(color::BLUE.to_linear(), {0, 0, 1, 1}), "blue hsla is linear (0,0,1)");
    check(near_linear(color::BLACK.to_linear(), {0, 0, 0, 1}), "black hsla");
    check(near_linear(color::WHITE.to_linear(), {1, 1, 1, 1}), "white hsla");
    check(near_linear(color::TRANSPARENT_BLACK.to_linear(), {0, 0, 0, 0}), "transparent black hsla");
    check(near_hsla((color::Linear){1, 0, 0, 1}.to_hsla(), color::RED), "linear red to hsla");
    check(near_hsla((color::Linear){0, 1, 0, 1}.to_hsla(), color::GREEN), "linear green to hsla");
    check(near_hsla((color::Linear){0, 0, 1, 1}.to_hsla(), color::BLUE), "linear blue to hsla");
    check(near_hsla((color::Linear){0, 0, 0, 1}.to_hsla(), color::BLACK), "linear black to hsla");
    check(near_hsla((color::Linear){1, 1, 1, 1}.to_hsla(), color::WHITE), "linear white to hsla");
    // Secondary hues pin the sextant table: yellow 1/6, cyan 1/2, magenta 5/6.
    check(near_linear(color::hsla(1.0f / 6.0f, 1, 0.5f, 1).to_linear(), {1, 1, 0, 1}), "yellow sextant");
    check(near_linear(color::hsla(0.5f, 1, 0.5f, 1).to_linear(), {0, 1, 1, 1}), "cyan sextant");
    check(near_linear(color::hsla(5.0f / 6.0f, 1, 0.5f, 1).to_linear(), {1, 0, 1, 1}), "magenta sextant");
}

fn void greys_and_wrap()
{
    // Encoded 0.5 grey decodes to the same linear value as srgb(0x808080)-ish midpoint.
    color::Linear mid = color::hsla(0.7f, 0, 0.5f, 1).to_linear();
    check(near(mid.r, color::decode_channel(0.5f)) && mid.r == mid.g && mid.g == mid.b, "grey ignores hue and decodes l");
    color::Hsla back = (color::Linear){0.2f, 0.2f, 0.2f, 1}.to_hsla();
    check(back.s == 0 && back.h == 0 && near(back.l, encoded(0.2f)), "linear grey has zero saturation and hue");
    check(color::hsla(1.0f, 1, 0.5f, 1).to_linear().r == 1 && color::hsla(1.0f, 1, 0.5f, 1).to_linear().g == 0
        && color::hsla(1.0f, 1, 0.5f, 1).to_linear().b == 0, "hue 1 wraps to red like hue 0");
    check(near_linear(color::hsla(1.0f, 0.4f, 0.3f, 1).to_linear(), color::hsla(0.0f, 0.4f, 0.3f, 1).to_linear()),
        "hue 1 equals hue 0 for any s/l");
    check(near_hsla(color::hsla(-3, 7, 9, 5), {0, 1, 1, 1}), "hsla clamps every component");
    float zero = 0;
    float not_a_number = zero / zero;
    check(near_hsla(color::hsla(not_a_number, 0.5f, 0.5f, 1), {0, 0.5f, 0.5f, 1}), "hsla maps NaN to 0");
    color::Hsla gray = color::hsla(0.3f, 0.8f, 0.4f, 0.6f).grayscale();
    check(gray.s == 0 && gray.h == 0.3f && gray.l == 0.4f && gray.a == 0.6f, "grayscale zeroes saturation only");
}

fn void round_trip()
{
    // 16^3 = 4096 colours on an encoded 0..255 grid; the Linear -> Hsla -> Linear
    // trip must stay within one 8-bit step per encoded channel.
    float worst = 0;
    for (uint r = 0; r < 16; r++) for (uint g = 0; g < 16; g++) for (uint b = 0; b < 16; b++)
    {
        float er = (float)(r * 17) / 255.0f;
        float eg = (float)(g * 17) / 255.0f;
        float eb = (float)(b * 17) / 255.0f;
        color::Linear source = {color::decode_channel(er), color::decode_channel(eg), color::decode_channel(eb), 0.75f};
        color::Hsla hsl = source.to_hsla();
        check(hsl.h >= 0 && hsl.h <= 1 && hsl.s >= 0 && hsl.s <= 1 && hsl.l >= 0 && hsl.l <= 1 && hsl.a == 0.75f, "hsla stays in range");
        color::Linear trip = hsl.to_linear();
        float dr = math::abs(encoded(trip.r) - er);
        float dg = math::abs(encoded(trip.g) - eg);
        float db = math::abs(encoded(trip.b) - eb);
        float most = dr > dg ? (dr > db ? dr : db) : (dg > db ? dg : db);
        if (most > worst) worst = most;
        check(most <= 1.0f / 255.0f && trip.a == 0.75f, "round trip within 1/255 per channel with alpha kept");
    }
    io::printfn("color_hsla round trip worst encoded error: %f (limit %f)", worst, 1.0f / 255.0f);
}

fn void alpha_ops()
{
    color::Hsla half = color::hsla(0.2f, 0.5f, 0.5f, 0.5f);
    check(half.opacity(0.5f).a == 0.25f && half.opacity(-1).a == 0 && half.opacity(10).a == 1, "opacity multiplies and clamps");
    check(half.alpha(0.9f).a == 0.9f && half.alpha(4).a == 1 && half.alpha(-4).a == 0, "alpha sets and clamps");
    check(half.fade_out(0.5f).a == 0.25f && half.fade_out(1).a == 0 && half.fade_out(7).a == 0 && half.fade_out(0).a == 0.5f
        && half.fade_out(-7).a == 0.5f, "fade_out clamps factor to 0..1");
    check(half.fade_out(1).is_transparent() && !half.is_transparent() && !half.is_opaque() && color::BLACK.is_opaque(),
        "transparent and opaque predicates");
    color::Linear lin = {0.1f, 0.2f, 0.3f, 0.5f};
    check(lin.opacity(0.5f).a == 0.25f && lin.opacity(5).a == 1 && lin.opacity(-5).a == 0 && lin.opacity(0.5f).g == 0.2f,
        "linear opacity touches alpha only");
    check(lin.alpha(0.1f).a == 0.1f && lin.alpha(9).a == 1 && lin.alpha(-9).a == 0 && lin.alpha(0.1f).b == 0.3f,
        "linear alpha sets and clamps");
    check((color::Linear){0, 0, 0, 0}.is_transparent() && (color::Linear){0, 0, 0, 1}.is_opaque() && !lin.is_opaque(),
        "linear predicates");
}

fn void blends()
{
    color::Linear base = color::srgb(0x204060).alpha(1);
    color::Linear red = color::srgb(0xff0000);
    check(near_linear(base.blend(red.alpha(1)), red), "blend a=1 returns the source");
    check(near_linear(base.blend(red.alpha(0)), base), "blend a=0 returns the base");
    // a=0.5 over an opaque base: mix of sRGB-encoded channels, alpha stays 1.
    color::Linear half = base.blend(red.alpha(0.5f));
    check(near(encoded(half.r), 0.5f * 1.0f + 0.5f * encoded(base.r), 0.0001f)
        && near(encoded(half.g), 0.5f * 0.0f + 0.5f * encoded(base.g), 0.0001f)
        && near(encoded(half.b), 0.5f * 0.0f + 0.5f * encoded(base.b), 0.0001f) && near(half.a, 1.0f), "blend a=0.5 mixes in encoded space");
    // Translucent base: source-over alpha 0.5 + 0.5*0.5 = 0.75, colour weighted by contribution.
    color::Linear under = color::srgb(0x00ff00).alpha(0.5f);
    color::Linear both = under.blend(red.alpha(0.5f));
    check(near(both.a, 0.75f) && near(encoded(both.r), (1.0f * 0.5f + 0.0f * 0.25f) / 0.75f)
        && near(encoded(both.g), (0.0f * 0.5f + 1.0f * 0.25f) / 0.75f), "blend alpha follows source-over");
    check(near_linear((color::Linear){0, 0, 0, 0}.blend({1, 1, 1, 0}), {1, 1, 1, 0}, 1.0f) && (color::Linear){0, 0, 0, 0}.blend({1, 1, 1, 0}).a == 0,
        "two transparent colours stay transparent without NaN");
    check(near_hsla(color::BLACK.blend(color::WHITE.alpha(0.5f)), color::hsla(0, 0, encoded_half(), 1)), "hsla blend mixes encoded channels");
    check(near_hsla(color::BLUE.blend(color::RED.alpha(0)), color::BLUE) && near_hsla(color::BLUE.blend(color::RED), color::RED),
        "hsla blend a=0 and a=1");
    color::Hsla translucent = color::BLUE.alpha(0.5f).blend(color::RED.alpha(0.5f));
    check(near(translucent.a, 0.75f), "hsla blend alpha follows source-over");
}
fn float encoded_half() => 0.5f;

fn void hex()
{
    check(hex_is("#fff", 0xffffff, 1) && hex_is("#000", 0x000000, 1) && hex_is("#f00", 0xff0000, 1), "#rgb");
    check(hex_is("#0f08", 0x00ff00, 136.0f / 255.0f), "#rgba nibble doubling");
    check(hex_is("#1a2B3c", 0x1a2b3c, 1), "#rrggbb mixed case");
    check(hex_is("#1a2b3c4d", 0x1a2b3c, 77.0f / 255.0f), "#rrggbbaa");
    check(hex_is("  #abc\t\r\n", 0xaabbcc, 1), "trims ASCII whitespace");
    check(hex_is("#12345678", 0x123456, 120.0f / 255.0f), "all eight digits");
    check(rejects("") && rejects("   ") && rejects("#"), "empty and bare hash");
    check(rejects("#12345") && rejects("#1234567") && rejects("#12") && rejects("#1"), "bad digit counts");
    check(rejects("abc") && rejects("123456"), "missing hash");
    check(rejects("#ggg") && rejects("#12345g") && rejects("#zzzzzzzz") && rejects("#0x1234"), "non-hex digits");
    check(rejects("#1234567890") && rejects("#123456789") && rejects("#aaaaaaaaaaaaaaaaaaaaaaaa"), "over-long input");
    check(rejects("#12 34") && rejects("# abc") && rejects("##abc"), "interior whitespace and extra hash");
    check(rejects("#\xc3\xa9\xc3\xa9\xc3\xa9") && rejects("#abc\xc3\xa9") && rejects("\xff#abc") && rejects("#ab\x00"), "non-ASCII and NUL bytes");
    // Over-long input with a huge tail still fails in bounded work (length checked first).
    char[1024] big;
    for (uint i = 0; i < 1024; i++) big[i] = 'a';
    big[0] = '#';
    check(rejects((String)big[0:1024]), "kilobyte input rejected");
}

fn void run()
{
    primaries();
    greys_and_wrap();
    round_trip();
    alpha_ops();
    blends();
    hex();
    io::printn("Color HSLA checks passed: primaries, greys, hue wrap, 4096-colour round trip, alpha ops, source-over blend, hex grammar and rejects");
}

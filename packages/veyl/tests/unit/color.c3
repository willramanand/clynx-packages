module color_checks;
import render::color, ui, std::math, std::io, libc;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("COLOR CHECK FAILED: %s", message); libc::exit(1); }
}
fn void run()
{
    ui::Color black = ui::rgb(0);
    ui::Color white = ui::rgb(0xffffff);
    check(black.r == 0 && black.g == 0 && black.b == 0 && black.a == 1 && white.r == 1 && white.g == 1 && white.b == 1,
        "sRGB endpoints and unencoded alpha preserved");
    ui::Color gray = ui::rgb(0x808080);
    check(math::abs(gray.r - 0.2158605f) < 0.000001f && gray.r == gray.g && gray.g == gray.b,
        "Middle sRGB gray is decoded to linear intensity before GPU blending");
    ui::Color dark = ui::rgb(0x010a0b);
    check(math::abs(dark.r - 0.000303527f) < 0.0000001f && math::abs(dark.g - 0.00303527f) < 0.0000001f &&
        math::abs(dark.b - 0.00334654f) < 0.0000001f, "Both sides of transfer breakpoint use the correct channel independently");
    float previous = -1;
    for (uint byte = 0; byte < 256; byte++)
    {
        ui::Color sample = ui::rgb((byte << 16) | (byte << 8) | byte);
        float encoded = sample.r <= 0.0031308f ? sample.r * 12.92f : 1.055f * math::pow(sample.r, 1.0f / 2.4f) - 0.055f;
        check(sample.r > previous && math::abs(encoded * 255 - (float)byte) < 0.001f && sample.a == 1,
            "Every 8-bit gray round-trips once through the sRGB output transfer without altering alpha");
        previous = sample.r;
    }
    io::printn("Color checks passed: linear shared values, sRGB anchors/breakpoint, 256-byte monotonic round trip and unencoded alpha");
}

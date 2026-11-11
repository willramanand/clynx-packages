module color_text_check;
import color_text_checks, native_color_checks, platform::windows::dwrite @public, std::io;
fn int main()
{
    if (!platform::windows::dwrite::verify()) { io::eprintn("DirectWrite color SDK ABI mismatch"); return 1; }
    color_text_checks::run(); native_color_checks::run();
    io::printn("Focused color text CPU checks passed with 99 independent SDK ABI facts; no window or GPU device");
    return 0;
}

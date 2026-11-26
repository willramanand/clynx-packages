module text_system_check;
import text_system_checks, native_text_system_checks, native_shaped_glyph_checks, fallback_checks, platform::windows::dwrite @public, std::io;
import glyph_image_checks, native_glyph_image_checks;
import glyph_raster_checks, native_glyph_raster_checks;
fn int main()
{
    if (!platform::windows::dwrite::verify()) { io::eprintn("DirectWrite retained-face ABI mismatch"); return 1; }
    text_system_checks::values(); native_text_system_checks::run();
    native_shaped_glyph_checks::run();
    glyph_image_checks::run(); native_glyph_image_checks::run();
    glyph_raster_checks::run(); native_glyph_raster_checks::run();
    io::printfn("Focused retained text CPU passed with %d SDK facts; no window/GPU",platform::windows::dwrite::DWRITE_ABI_FACTS);
    return 0;
}

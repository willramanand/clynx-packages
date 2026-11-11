module font_fallback_check;
import fallback_checks, native_fallback_checks, platform::windows::dwrite @public, std::io;
fn int main()
{
    if (!platform::windows::dwrite::verify()) { io::eprintn("DirectWrite fallback ABI mismatch"); return 1; }
    fallback_checks::values(); native_fallback_checks::run();
    io::printfn("Focused font fallback CPU passed with %d SDK facts; no window/GPU",platform::windows::dwrite::DWRITE_ABI_FACTS);
    return 0;
}

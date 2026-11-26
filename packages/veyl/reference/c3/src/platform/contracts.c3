// Portable values. Implementations are selected by config/targets.json.
module platform;
enum OperatingSystem { WINDOWS, MACOS, LINUX }
struct Capabilities
{
    bool native_window, gpu_surface, shaped_text, text_input, ime, accessibility, native_image_decode, key_text_preview;
}
// current(), capabilities(), thread_id() and ticks() are implemented once by
// the selected runtime backend. Unsupported targets are rejected by the build.

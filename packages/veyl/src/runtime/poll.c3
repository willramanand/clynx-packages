// Desktop integration joins private renderer/platform details to the app loop.
// Public callers pass C3 values/typed owners; no native wait handles escape.
module gpui::desktop;
import gpui @public, gpu @public, input, platform::wake @public;
fn bool? poll(gpui::App* app, gpu::RendererOwner renderer, input::Batch* input, bool wait = true, uint timeout_ms = uint::max)
{
    gpui::validate_app(app)!;
    if (app.flushing) return gpui::REENTRANT_FLUSH~;
    if (app.active_scopes) return gpui::BORROW_CONFLICT~;
    if (app.global_mutating) return gpui::GLOBAL_BUSY~;
    wake::Signal signal;
    if (app.background) signal = app.background.signal;
    return gpu::poll_signal(renderer, input, wait, timeout_ms, signal);
}

// App.refresh_windows adapts pinned GPUI app.rs:1420 Effect::RefreshWindows,
// Zed Industries, f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// The per-window dirty bit coalesces repeated refreshes until the next frame.
module gpui;
import ui::windows @public;
// Validates every registry before marking any window; returns windows marked.
fn sz? App.refresh_windows(&self)
{
    validate_app(self)!;
    foreach (sink : self.window_sinks) (void)application_window_registry(self,sink)!;
    sz count=0;
    foreach (sink : self.window_sinks)
    {
        ui::windows::Registry* registry=application_window_registry(self,sink)!!;
        if (registry) foreach (&slot : registry.slots) if (slot.record) { slot.record.dirty=true; count++; }
    }
    if (count) self.dirty=true;
    return count;
}

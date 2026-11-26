// App.windows adapts pinned GPUI app.rs:1581-1586, Zed Industries,
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// UI-only App extensions return copied nonowning handles in caller storage.
// Ordering is registry-registration slot then retained-window slot, not z-order.
module gpui;
import ui::windows @public;
alias app_windows=module ui::windows;

fn app_windows::Registry*? application_window_registry(App* app,InvalidationSink sink) @private
{
    if (!sink.state || sink.invalidate!=&app_windows::invalidate) return null;
    app_windows::Registry* registry=sink.state;
    app_windows::registry_ok(registry)!;
    if (registry.app!=app || registry.app_identity!=app.identity) return WRONG_APP~;
    if (registry.mutating) return app_windows::WINDOW_BUSY~;
    return registry;
}

fn sz? App.window_count(&self)
{
    validate_app(self)!; sz count=0;
    foreach (sink : self.window_sinks)
    {
        app_windows::Registry* registry=application_window_registry(self,sink)!;
        if (registry) count+=registry.count;
    }
    return count;
}

fn sz? App.windows(&self,app_windows::AnyWindowHandle[] output)
{
    sz count=self.window_count()!;
    if (output.len<count) return CAPACITY~;
    // Validate every root before writing any output. Main-thread ownership and
    // no callback between passes keep this snapshot stable without retaining.
    foreach (sink : self.window_sinks)
    {
        app_windows::Registry* registry=application_window_registry(self,sink)!;
        if (registry) foreach (slot : registry.slots)
            if (slot.record) (void)slot.record.root.entity_type()!;
    }
    sz index=0;
    foreach (sink : self.window_sinks)
    {
        app_windows::Registry* registry=application_window_registry(self,sink)!;
        if (registry) foreach (i,slot : registry.slots)
            if (slot.record) output[index++]={registry,{registry.identity,slot.generation,(uint)i+1},slot.record.root.entity_type()!!};
    }
    return count;
}

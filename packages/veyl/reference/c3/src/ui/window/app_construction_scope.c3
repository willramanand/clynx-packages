// AsyncWindowContext AppContext entry policy adapted from Zed GPUI
// app/async_context.rs:397-443, f0d896f2c18a543335eb155f729d36b624695591.
// Zed Industries, Apache-2.0. Checked C3 scope ownership is original.
module ui::windows;
import gpui @public;
struct ConstructionEntry @private { gpui::App* app; Context context; bool entered; }
fn bool construction_fallback(fault error) @private
{ return error==STALE_WINDOW || error==REGISTRY_CLOSED || error==WINDOW_BUSY; }
fn ConstructionEntry? begin_app_construction(VisualOrigin origin) @private
{
    // Validate the parent independently of a potentially closed registration.
    gpui::App* app=origin.app()!;
    AnyWindowHandle? handle=origin.window_handle();
    if (catch error=handle)
    {
        if (construction_fallback(error)) return {.app=app};
        return error~;
    }
    Context? context=begin_context(handle,app);
    if (catch error=context)
    {
        if (construction_fallback(error)) return {.app=app};
        return error~;
    }
    return {app,context,true};
}
fn void end_app_construction(ConstructionEntry* entry) @private
{
    if (entry.entered) end_context(entry.context);
    *entry={};
}

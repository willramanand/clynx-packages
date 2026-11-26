// Scoped C3 adaptation of pinned GPUI AppContext window target operations.
// Zed Industries, Apache-2.0; explicit C3 scope/ownership rules are original.
// UI-specific facade extensions stay outside the common core implementation.
module gpui::app_context <Type>;
import gpui @public, gpui::entity @public, ui::windows @public, ui::window @public;
alias windows=module ui::windows;
alias window=module ui::window;

macro void? @update_window(origin,windows::AnyWindowHandle target; @body(windows::Context context))
{
    gpui::App* app=origin_app(origin)!;
    windows::AnyWindowHandle checked_target=target;
    checked_target.@update(app; windows::Context context) { @body(context); }!;
}

macro void? @read_window(origin,window::WindowHandle{Type} target; @body(entity::Context{Type} model))
{
    gpui::App* app=origin_app(origin)!;
    window::WindowHandle{Type} checked_target=target;
    checked_target.@read(app; entity::Context{Type} model) { @body(model); }!;
}

// The current route is looked up directly; no retained dependency-list search.
// Successful C3 publication seeds synchronously, before a first render.
macro bool? @with_window(origin,gpui::EntityId subject; @body(windows::Context context))
{
    gpui::App* app=origin_app(origin)!;
    gpui::EntityId checked_entity=subject;
    gpui::WindowRoute route=gpui::lookup_current_window(app,checked_entity)!;
    windows::AnyWindowHandle target=windows::current_window_target(app,route);
    if (!target.registry) return false;
    windows::Context context=windows::begin_context(target,app)!;
    defer windows::end_context(context);
    @body(context);
    return true;
}

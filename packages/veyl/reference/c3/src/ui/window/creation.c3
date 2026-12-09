// Private UI bridge: core retains checked route values, never UI types or owners.
module ui::windows;
import gpui @public, gpui::creation @public;
excuse { NO_CREATION_WINDOW }
fn void? dispatch_creation(gpui::App* app, gpui::WindowRoute route, void* delivery, gpui::CreationInvoke invoke) @private
{
    AnyWindowHandle target = current_window_target(app, route);
    if (target.registry)
    {
        if (try window = begin_context(target, app))
        {
            defer end_context(window);
            invoke(delivery, &window)!;
            return;
        }
    }
    invoke(delivery, null)!;
}

module gpui::creation;
import ui::windows @public;
fn windows::Context? Context.window(self)
{
    (void)self.app()!;
    if (!self.invocation.window_scope) return windows::NO_CREATION_WINDOW~;
    windows::Context* window = self.invocation.window_scope;
    (void)window.app()!;
    return *window;
}

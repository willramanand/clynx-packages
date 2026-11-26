// AsyncWindowContext and Window::spawn adapted from pinned GPUI
// app/async_context.rs:294-376 and window.rs:2917-2996,
// f0d896f2c18a543335eb155f729d36b624695591. Zed Industries, Apache-2.0.
// Checked weak handles and close-time task retirement are original C3.
module ui::windows;
import gpui @public;

// Weak App plus window identity; plain copyable value with no retain. The
// window registry's storage must outlive the handle (as for AnyWindowHandle).
struct AsyncWindowContext { gpui::AsyncApp cx; AnyWindowHandle window; }

// Pinned Window::to_async (window.rs:2917).
fn AsyncWindowContext? Context.to_async(self)
{
    (void)context_data(self)!;
    return {self.handle.registry.app.to_async()!, self.handle};
}
fn AnyWindowHandle AsyncWindowContext.window_handle(self) => self.window;
// Checked App upgrade first, so a gone App never touches window storage.
// Also makes AsyncWindowContext a context origin.
fn gpui::App*? AsyncWindowContext.app(self) => self.cx.app();
// Pinned AsyncWindowContext::update (async_context.rs:316): App gone ->
// APP_CLOSED, window gone -> STALE_WINDOW; the body never runs then.
macro void? AsyncWindowContext.@update(self; @body(Context window))
{
    gpui::App* app = self.cx.app()!;
    AnyWindowHandle target = self.window;
    if (gpui::window_tasks_retiring(app, window_route(target))) return STALE_WINDOW~;
    target.@update(app; Context window) { @body(window); }!;
}
// Bound routes stay valid: window removal retires bound tasks first and a
// registry cannot close while it owns windows.
fn AnyWindowHandle? bound_window(gpui::App* app, gpui::WindowRoute route) @private
{
    if (!route.owner || route.app != app.identity) return STALE_WINDOW~;
    AnyWindowHandle handle = {.registry = route.owner, .id = {route.registry, route.generation, route.slot}};
    Record* record = access(handle, app)!;
    handle.state_type = record.root.entity_type()!;
    return handle;
}
fn bool AsyncWindowContext.is_open(self)
{
    if (catch self.cx.app()) return false;
    if (catch access(self.window)) return false;
    // Closed once removal starts retiring the window's tasks.
    return !gpui::window_tasks_retiring(self.cx.app()!!, window_route(self.window));
}

// Pinned Window::spawn / spawn_with_priority (window.rs:2965-2996). The C3
// task is bound to its window: closing the window cancels it (TASK_CANCELLED),
// so no poll runs after close. Pinned keeps polling and fails each update;
// cancellation is the C3 contract for explicit poll callbacks.
module gpui::window_future <StateType, ResultType>;
import gpui @public, gpui::future @public, gpui::tasks @public, ui::windows @public;
alias windows = module ui::windows;
alias Task = tasks::Task{ResultType};
alias Context = future::Context{StateType, ResultType};
alias PollFn = future::PollFn{StateType, ResultType};

fn Task? adopt(windows::Context window, StateType* source, PollFn poll, gpui::Priority priority = gpui::Priority.MEDIUM)
{
    (void)windows::context_data(window)!;
    gpui::validate_background_priority(priority)!;
    gpui::App* app = window.handle.registry.app;
    gpui::WindowRoute route = windows::window_route(window.handle);
    Task task = future::adopt{StateType, ResultType}(app, source, poll)!;
    gpui::configure_task(task.token, ResultType, false, &route)!!;
    return task;
}
macro Task? spawn(windows::Context window, StateType state, PollFn poll)
{
    $assert !$defined(StateType.dispose) : "Disposable future state requires explicit adopt or typed operations";
    return adopt(window, &state, poll);
}
// Foreground priority is accepted and ignored, as pinned (executor.rs:385-396).
macro Task? spawn_with_priority(windows::Context window, gpui::Priority priority, StateType state, PollFn poll)
{
    $assert !$defined(StateType.dispose) : "Disposable future state requires explicit adopt or typed operations";
    return adopt(window, &state, poll, priority);
}
// The bound window of the polling task (pinned passes &mut AsyncWindowContext).
fn windows::AsyncWindowContext? window(Context context)
{
    gpui::App* app = context.app()!;
    gpui::TaskSlot* slot = gpui::waker_slot(context.waker()!)!;
    if (!slot.window_bound) return windows::STALE_WINDOW~;
    return {app.to_async()!, windows::bound_window(app, slot.window)!};
}

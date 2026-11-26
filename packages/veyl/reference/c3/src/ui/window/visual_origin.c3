// Selected VisualContext/Window contracts: Zed GPUI, Apache-2.0. Original C3
// checked registration lookup and explicit scoped authority/ownership.
module ui::windows;
import gpui @public, ui::views @public, ui::elements @public;
struct VisualOrigin { gpui::App* owner; ulong app_identity; uint registration; WindowId associated; }
struct AssociatedScope @private { Context context; gpui::WindowRouteScope route; bool owns; }
excuse { NO_CURRENT_WINDOW }

// App storage must outlive this non-owning value. A saved Registry pointer is
// never dereferenced: resolve its still-live App registration first.
fn gpui::App*? VisualOrigin.app(self)
{
    gpui::validate_app(self.owner)!;
    if (self.owner.identity!=self.app_identity) return gpui::WRONG_APP~;
    return self.owner;
}
fn AnyWindowHandle? VisualOrigin.window_handle(self)
{
    gpui::App* app=self.app()!;
    if (self.registration>=app.window_sinks.len) return STALE_WINDOW~;
    gpui::InvalidationSink sink=app.window_sinks[self.registration];
    if (!sink.state || sink.invalidate!=&invalidate) return STALE_WINDOW~;
    Registry* registry=sink.state;
    if (registry.identity!=self.associated.registry || registry.app!=app || registry.sink!=self.registration) return STALE_WINDOW~;
    AnyWindowHandle handle={registry,self.associated,{}};
    Record* record=access(handle,app)!;
    handle.state_type=record.root.entity_type()!;
    return handle;
}
fn VisualOrigin? visual_origin(gpui::App* app,AnyWindowHandle handle)
{
    gpui::validate_app(app)!;
    foreach (i,sink : app.window_sinks)
    {
        if (sink.state!=handle.registry || sink.invalidate!=&invalidate) continue;
        VisualOrigin result={app,app.identity,(uint)i,handle.id};
        (void)result.window_handle()!; return result;
    }
    return STALE_WINDOW~;
}
fn AnyWindowHandle? Context.window_handle(self)
{
    Record* record=context_data(self)!; AnyWindowHandle result=self.handle;
    result.state_type=record.root.entity_type()!; return result;
}
fn VisualOrigin? Context.visual_origin(self)
{ return visual_origin(self.app()!,self.window_handle()!); }
fn AssociatedScope? open_associated_scope(VisualOrigin origin) @private
{
    gpui::App* app=origin.app()!;
    return {.context=begin_context(origin.window_handle()!,app)!,.owns=true};
}
fn AssociatedScope? reuse_associated_scope(Context origin) @private
{
    Record* record=context_data(origin)!;
    if (record.desktop_busy || origin.handle.registry.mutating) return WINDOW_BUSY~;
    // Authority comes from this checked context, not from a matching active ID.
    gpui::WindowRouteScope route=gpui::push_window_route(origin.app()!,window_route(origin.handle))!;
    return {.context=origin,.route=route};
}
fn void end_associated_scope(AssociatedScope* scope) @private
{
    if (scope.route.app) gpui::pop_window_route(scope.route);
    if (scope.owns) end_context(scope.context);
    *scope={};
}
fn views::Registry*? root_stage_registry(Context context) @private
{
    Record* record=context_data(context)!;
    if (context.handle.registry.mutating || record.desktop_busy) return WINDOW_BUSY~;
    (void)record.root.info()!;
    return record.root.registry;
}
// Caller pre-admits the entity, typed view and erased owner before publication.
// The owned context guarantees the record remains alive through this swap.
fn void install_staged_root(Context context,views::AnyView* source) @private
{
    Record* record=context_data(context)!!;
    views::AnyView old=record.root; record.root=source.take();
    record.dirty=true; context.handle.registry.app.dirty=true;
    context.handle.registry.mutating=true; defer context.handle.registry.mutating=false;
    old.release()!!;
}
fn void? focus_associated(Context context,gpui::FocusHandle handle) @private
{
    Record* record=context_data(context)!;
    if (context.handle.registry.mutating || record.desktop_busy) return WINDOW_BUSY~;
    handle.focus(&record.tree)!;
    context.refresh()!;
}

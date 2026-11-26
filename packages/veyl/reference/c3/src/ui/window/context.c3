module ui::windows;
import gpui @public, ui::views @public, ui::elements @public, ui, gpu, input,image;
alias views=module ui::views;
alias el=module ui::elements;
fn Context? begin_context(AnyWindowHandle handle, gpui::App* app=null) @private
{
    Record* record=access(handle,app)!;
    if (record.access != Access.NONE || (record.desktop_busy && !modal_updates_allowed(record)) || handle.registry.mutating) return WINDOW_BUSY~;
    if (record.serial == ulong::max) return gpui::GENERATION_EXHAUSTED~;
    record.route_scope=gpui::push_window_route(handle.registry.app,window_route(handle))!;
    record.access=Access.UPDATE; record.serial++;
    return {handle,record.serial};
}
fn Record*? context_data(Context context) @private
{
    Record* record=access(context.handle)!;
    if (record.access != Access.UPDATE || record.serial != context.serial) return STALE_WINDOW_SCOPE~;
    return record;
}
fn void end_context(Context context) @private
{
    Record* record=context_data(context)!!;
    gpui::pop_window_route(record.route_scope); record.route_scope={}; record.access=Access.NONE;
    if (record.remove_requested && !record.desktop_busy && !record.focus_dispatching && !(record.next_frames&&record.next_frames.delivering)) context.handle.remove()!!;
}
macro void? AnyWindowHandle.@update(self, gpui::App* app; @body(Context window))
{
    Context context=begin_context(self,app)!; defer end_context(context);
    @body(context);
}
fn Info? Context.info(self) { (void)context_data(self)!; return self.handle.info(); }
fn gpui::App*? Context.app(self) { (void)context_data(self)!; return self.handle.registry.app; }
fn views::AnyView? Context.root_clone(self) => context_data(self)!.root.clone();
fn void? Context.refresh(self) { (void)context_data(self)!; self.handle.refresh()!; }
fn void? Context.remove_window(self) { context_data(self)!.remove_requested=true; }
fn bool? render_window_body(AnyWindowHandle self,ModalAccess* permit=null) @private
{
    Record* record=access(self)!; gpui::App* app=self.registry.app;
    if (record.access != Access.NONE || (record.desktop_busy && !valid_modal_access(permit,self)) || self.registry.mutating || app.capture.active) return WINDOW_BUSY~;
    if (!record.dirty) return false;
    if (app.global_mutating) return gpui::GLOBAL_BUSY~;
    if (app.active_scopes || app.flushing) return gpui::BORROW_CONFLICT~;
    gpui::WindowRouteScope route_scope=gpui::push_window_route(app,window_route(self))!;
    record.access=Access.RENDER;
    defer { gpui::pop_window_route(route_scope); record.access=Access.NONE; }
    record.dirty=false; defer catch record.dirty=true;
    app.capture={.active=true,.recording=true}; defer app.capture={};
    gpui::WindowRouteBatch* routes; defer gpui::discard_render_window_routes(app,routes);
    record.tree.@frame(record.bounds,el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        (void)record.root.mount(frame,frame.root()!,el::box((el::Key)2,record.bounds.height).width(el::px(record.bounds.width)).column(0,0))!;
        (void)frame.mount_drag_preview(frame.root()!,(el::Key)3)!;
        frame.layout()!; frame.prepaint()!; frame.paint()!;
        if (app.capture.failed) return gpui::CAPACITY~;
        // Cleanup is not a rendered read, but changes to captured values during
        // commit must still schedule another frame.
        app.capture.recording=false;
        routes=gpui::prepare_render_window_routes(app,window_route(self))!;
        frame.commit()!;
    }!;
    gpui::publish_render_window_routes(app,routes);
    record.dependencies=app.capture.reads;
    record.dirty=record.dirty || app.capture.changed;
    return true;
}
// Pinned AnimationElement calls window.request_animation_frame (or a max_fps
// timer) while it runs; pinned's request cannot fail. The committed tree
// request becomes the Window's single reserved refresh deadline: no App timer
// or next-frame slot, so no capacity fault, retry or cancel path. A sooner
// request replaces a later one; App.wait_ms and flush see it via the sink.
fn void? schedule_animation_frame(AnyWindowHandle self,Record* record) @private
{
    el::AnimationFrameRequest request=record.tree.animation_frame_request()!;
    // A frame without a running animation retires any pending refresh.
    if(!request.requested){record.animation_pending=false;return;}
    ulong now=self.registry.app.now()!;
    ulong deadline=now>ulong::max-request.wait_ms?ulong::max:now+request.wait_ms;
    if(record.animation_pending&&record.animation_deadline<=deadline)return;
    record.animation_deadline=deadline;record.animation_pending=true;
}
fn bool? render_window(AnyWindowHandle self,ModalAccess* permit=null) @private
{
    Record* record=access(self)!;if(record.focus_dispatching)return WINDOW_BUSY~;
    gpui::FocusSnapshot previous=record.tree.state.committed_focus_snapshot;
    bool rendered=render_window_body(self,permit)!;if(!rendered)return false;
    // A callback fault is postcommit. Preserve actual Scene/pending presentation.
    record.desktop.needs_present=true;
    fault callback_error;if(catch error=schedule_animation_frame(self,record))callback_error=error;
    if(catch error=deliver_committed_focus(self,previous))callback_error=callback_error?callback_error:error;
    if(record.remove_requested&&!record.desktop.target&&!record.desktop_busy)self.remove()!;
    if(callback_error)return callback_error~;
    return true;
}
fn bool? AnyWindowHandle.render(self)=>render_window(self);
// Borrowed scene data expires at successful render or explicit window removal.
fn gpu::Quad[]? AnyWindowHandle.quads(self) => access(self)!.tree.quads();
fn char[]? AnyWindowHandle.text_pixels(self) => access(self)!.tree.text_pixels();
fn char[]? AnyWindowHandle.image_pixels(self) => access(self)!.tree.image_pixels();
fn image::Page[]? AnyWindowHandle.image_pages(self) => access(self)!.tree.image_pages();
fn el::ElementId? AnyWindowHandle.find(self, el::Key[] keys) => access(self)!.tree.find(keys);
fn el::Hit? AnyWindowHandle.hit(self, float x, float y) => access(self)!.tree.hit(x,y);
fn ui::Action? AnyWindowHandle.dispatch(self,input::Event event) => self.dispatch_event(event)!.action;
fn el::EventResult? AnyWindowHandle.dispatch_event(self, input::Event event)
{
    Context context=begin_context(self)!;defer end_context(context);
    Record* record=context_data(context)!;
    gpui::WindowNoticePlan notices;
    if(event.kind==input::Kind.FOCUS_IN || event.kind==input::Kind.FOCUS_OUT)
    {
        if(!event.valid())return input::INVALID_EVENT~;bool active=event.kind==input::Kind.FOCUS_IN;
        // Host windows share one announced activation state with the Host
        // producer: skip a state already announced, record the dispatched one.
        bool announce=true;
        if(record.desktop.target)
        {
            WindowPropertyStore* store=property_store(record);
            bool announced=store.lifecycle_published.known ? store.lifecycle_published.active : record.tree.state.window_active;
            announce=announced!=active;if(store.lifecycle_published.known)store.lifecycle_published.active=active;
        }
        if(announce)notices=prepare_activation_notice(self,active)!;
    }
    // Host has already applied queried final native geometry and reflowed.
    // Older queued RESIZE packets still traverse routing, but cannot dirty
    // that fresh layout before following logical pointer events in the batch.
    bool resize_applied=event.kind==input::Kind.RESIZE && record.desktop.target && record.dpi_known && !record.tree.state.layout_dirty;
    el::EventResult result=el::dispatch_tree_event(&record.tree,event,resize_applied)!;
    if(result.propagate&&!result.default_prevented&&el::provider_event(event)&&el::input_handler_node(record.tree.state,true))
    {bool handled=record.tree.dispatch_input_handler(event,result.token)!;result.consumed|=handled;result.token={};}
    self.refresh()!;gpui::publish_window_notices(self.registry.app,notices);
    return result;
}

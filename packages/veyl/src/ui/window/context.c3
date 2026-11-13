module ui::windows;
import gpui @public, ui::views @public, ui::elements @public, ui, gpu, input,image,ui::window_frame,gpui::deferred_app,gpui::deferred_values;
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
// timer) while it runs. The committed tree request becomes at most one pending
// refresh per Window; a running delivery may schedule its successor.
fn void? schedule_animation_frame(AnyWindowHandle self,Record* record) @private
{
    el::AnimationFrameRequest request=record.tree.animation_frame_request()!;
    if(!request.requested)return;
    gpui::App* app=self.registry.app;
    if(catch error=request_animation_refresh(self,record,app,request.wait_ms))
    {
        if(error!=gpui::CAPACITY&&error!=gpui::GLOBAL_BUSY)return error~;
        schedule_animation_retry(self,record,app,request.wait_ms);
    }
}
struct AnimationRetry @private { AnyWindowHandle window; }
fn void? retry_animation_frame(deferred_values::View{AnimationRetry} capture,gpui::App* app) @private
{
    AnimationRetry retry=capture.read()!;
    if(catch error=retry.window.refresh()){if(error==STALE_WINDOW||error==REGISTRY_CLOSED)return;return error~;}
}
// Frame slots full or globals busy: refresh again once the paced interval
// passes rather than re-rendering every host turn.
fn void schedule_animation_retry(AnyWindowHandle self,Record* record,gpui::App* app,uint wait_ms) @private
{
    if(record.animation_retry.app)
    {
        if(try status=record.animation_retry.status())
        {if(status.phase==gpui::DeferredPhase.PENDING||status.phase==gpui::DeferredPhase.WAITING)return;}
    }
    uint delay=wait_ms<gpui::DEFAULT_FRAME_INTERVAL_MS?gpui::DEFAULT_FRAME_INTERVAL_MS:wait_ms;
    gpui::Deferred? retry=deferred_app::after{AnimationRetry}(app,delay,{self},&retry_animation_frame);
    // Each pending next frame holds an App timer, so full frame slots usually
    // mean no timer either. Never wake the App now (that re-renders every host
    // turn): the window is starved until one of its next frames is delivered
    // or cancelled, which wakes it, or until any other invalidation.
    if(catch retry){record.animation_starved=true;return;}
    record.animation_retry=retry;
}
fn void? request_animation_refresh(AnyWindowHandle self,Record* record,gpui::App* app,uint wait_ms) @private
{
    ulong now=app.now()!;
    ulong deadline=now>ulong::max-wait_ms?ulong::max:now+wait_ms;
    if(record.animation_frame.origin.owner)
    {
        if(try status=record.animation_frame.status())
        {
            if(status.phase==gpui::FramePhase.READY)return;
            if(status.phase==gpui::FramePhase.WAITING)
            {
                // Keep one pending refresh; replace it only when due later.
                if(record.animation_deadline<=deadline)return;
                record.animation_frame.cancel()!;
            }
        }
    }
    record.animation_frame=window_frame::schedule{NextFrameRefresh}(self.frame_scheduler()!,{},&refresh_next_frame,wait_ms)!;
    record.animation_deadline=deadline;record.animation_starved=false;
}
fn void wake_starved_animation(Record* record,gpui::App* app) @private
{
    if(!record.animation_starved)return;
    record.animation_starved=false;record.dirty=true;app.dirty=true;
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
    {if(!event.valid())return input::INVALID_EVENT~;notices=prepare_activation_notice(self,event.kind==input::Kind.FOCUS_IN)!;}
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

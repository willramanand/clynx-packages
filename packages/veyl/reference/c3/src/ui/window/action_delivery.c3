// Deferred focus-captured typed action ownership, pinned Zed window.rs:2761-2775,
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
module ui::windows;
import gpui::action_transport,gpui::deferred_app,gpui::deferred_values,gpui @public,ui::elements @public;
struct TypedActionRequest @private {AnyWindowHandle window;gpui::WeakFocusHandle focus;gpui::ActionOwner action;}
fn void TypedActionRequest.dispose(&self){self.action.release()!!;*self={};}
fn TypedActionRequest? TypedActionRequest.clone(self)
{return {self.window,self.focus,action_transport::pin(self.action)!};}
fn void? deliver_typed_request(Context window,gpui::ActionOwner action,gpui::WeakFocusHandle focus) @private
{
    Record* record=context_data(window)!;gpui::App* app=window.handle.registry.app;
    if(record.remove_requested)return;
    if(record.key_dispatch || record.action_dispatch)return ACTION_CONSUMER_BUSY~;
    if(gpui::app_action_running(app))return gpui::APP_ACTION_BUSY~;
    typeid concrete=action.concrete_type()!;
    uint guard=elements::enter_listener_tree(&record.tree)!;defer elements::leave_listener_tree(guard);
    elements::ActionRoute route=record.tree.typed_action_route(concrete,captured_action_origin(record,focus))!;
    if(route.count && !record.typed_action_consumer)return MISSING_ACTION_CONSUMER~;
    while(true)
    {
        elements::ActionStep step=record.tree.next_action(&route)!;if(!step.present)break;
        bool propagate=deliver_element_action(window,step.entry,action)!;
        if(record.remove_requested || !propagate)return;
        route.propagate();
    }
    gpui::AppActionFrame global={.app=app,.window=window,.typed=true,.concrete=concrete,.value=action};
    (void)gpui::dispatch_app_actions(&global)!;
}
fn void? run_typed_request(deferred_values::View{TypedActionRequest} capture,gpui::App* app) @private
{
    TypedActionRequest request=capture.clone_owned()!;defer request.dispose();
    if(catch error=access(request.window,app))
    {if(error==STALE_WINDOW || error==REGISTRY_CLOSED)return;return error~;}
    Context window=begin_context(request.window,app)!;defer end_context(window);
    deliver_typed_request(window,request.action,request.focus)!;
}
fn gpui::Deferred? Context.adopt_typed_action(self,gpui::ActionOwner* action)
{
    Record* record=context_data(self)!;gpui::App* app=self.handle.registry.app;
    if(!action)return gpui::INVALID_CALLBACK~;
    gpui::ActionType type=action.action_type()!;if(type.app!=app)return gpui::WRONG_APP~;
    gpui::WeakFocusHandle focus=record.tree.state.logical_focus;
    elements::ActionRoute route=record.tree.typed_action_route(type.concrete,captured_action_origin(record,focus))!;
    if(route.count && !record.typed_action_consumer)return MISSING_ACTION_CONSUMER~;
    // Copy is an unretained alias until deferred admission succeeds; the source
    // is cleared only after that infallible ownership publication.
    TypedActionRequest request={self.handle,focus,*action};
    gpui::Deferred result=deferred_app::adopt{TypedActionRequest}(app,&request,&run_typed_request)!;
    *action={};return result;
}
fn gpui::Deferred? Context.dispatch_typed_action(self,gpui::ActionOwner action)
{
    (void)context_data(self)!;
    gpui::ActionType type=action.action_type()!;if(type.app!=self.handle.registry.app)return gpui::WRONG_APP~;
    gpui::ActionOwner copy=action.clone()!;defer if(copy.app)copy.release()!!;
    return self.adopt_typed_action(&copy);
}
fn gpui::Deferred? AnyWindowHandle.dispatch_typed_action(self,gpui::ActionOwner action)
{Context window=begin_context(self)!;defer end_context(window);return window.dispatch_typed_action(action);}
fn gpui::Deferred? AnyWindowHandle.adopt_typed_action(self,gpui::ActionOwner* action)
{Context window=begin_context(self)!;defer end_context(window);return window.adopt_typed_action(action);}
fn bool? Context.is_typed_action_available(self,typeid concrete)
{
    Record* record=context_data(self)!;
    elements::ActionRoute route=record.tree.typed_action_route(concrete,captured_action_origin(record,record.tree.state.logical_focus))!;
    return route.count!=0 || self.handle.registry.app.has_global_typed_action(concrete)!;
}
fn bool? AnyWindowHandle.is_typed_action_available(self,typeid concrete)
{Context window=begin_context(self)!;defer end_context(window);return window.is_typed_action_available(concrete);}

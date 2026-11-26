// Deferred focus identity semantics adapted from pinned Zed window.rs:2761,
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
module ui::windows;
import gpui @public,gpui::deferred_app,gpui::deferred_values,ui,ui::elements @public;
struct ProgrammaticAction @private {AnyWindowHandle window;gpui::WeakFocusHandle focus;ui::Action action;}
fn void? deliver_programmatic_action(deferred_values::View{ProgrammaticAction} capture,gpui::App* app) @private
{
    ProgrammaticAction request=capture.read()!;
    // A removed generation is cancelled, including its App bubble.
    if(catch error=access(request.window,app))
    {if(error==STALE_WINDOW || error==REGISTRY_CLOSED)return;return error~;}
    Context window=begin_context(request.window,app)!;defer end_context(window);
    Record* record=context_data(window)!;
    if(record.remove_requested)return;
    if(record.key_dispatch || record.action_dispatch)return ACTION_CONSUMER_BUSY~;
    if(gpui::app_action_running(app))return gpui::APP_ACTION_BUSY~;
    uint guard=elements::enter_listener_tree(&record.tree)!;defer elements::leave_listener_tree(guard);
    elements::ActionRoute route=record.tree.action_route(request.action,captured_action_origin(record,request.focus))!;
    if(route.count && !record.action_consumer)return MISSING_ACTION_CONSUMER~;
    while(true)
    {
        elements::ActionStep step=record.tree.next_action(&route)!;if(!step.present)break;
        bool propagate=deliver_element_action(window,step.entry)!;
        if(record.remove_requested || !propagate)return;
        route.propagate();
    }
    gpui::AppActionFrame global={.app=app,.window=window,.action=request.action};
    (void)gpui::dispatch_app_actions(&global)!;
}
fn gpui::Deferred? Context.dispatch_action(self,ui::Action action)
{
    Record* record=context_data(self)!;gpui::App* app=self.handle.registry.app;
    gpui::WeakFocusHandle focus=record.tree.state.logical_focus;
    elements::ActionRoute route=record.tree.action_route(action,captured_action_origin(record,focus))!;
    if(route.count && !record.action_consumer)return MISSING_ACTION_CONSUMER~;
    return deferred_app::schedule{ProgrammaticAction}(app,{self.handle,focus,action},&deliver_programmatic_action);
}
fn gpui::Deferred? AnyWindowHandle.dispatch_action(self,ui::Action action)
{Context window=begin_context(self)!;defer end_context(window);return window.dispatch_action(action);}

// Same generic-before-model-borrow route as retained input. No stored model,
// editor pointer, native window handle, or implicit callback lifetime.
module ui::accessibility::window <Type>;
import ui::accessibility,ui::windows @public,ui::window @public,ui::elements @public,gpui::entity @public,accessibility,ui,input,gpui;
alias sem=module ui::accessibility;alias windows=module ui::windows;alias entity=module gpui::entity;alias el=module ui::elements;
alias InputHandler=fn void?(entity::Context{Type} model,el::Tree* tree,input::Event event,ui::Action action);
struct Result {bool delivered;uint input_events;ui::Action action;accessibility::Builtin fallback;}
fn Result? dispatch(ui::window::WindowHandle{Type} window,accessibility::ActionRequest request,InputHandler handler)
{
    if(!handler)return gpui::INVALID_CALLBACK~;
    (void)window.info()!;
    windows::AnyWindowHandle handle=window.erase();sem::SemanticDispatch action=handle.dispatch_accessibility(request)!;
    Result result={.delivered=action.delivered,.fallback=action.fallback};
    if(action.delivered || action.fallback==accessibility::Builtin.NONE)return result;
    if(action.fallback==accessibility::Builtin.FOCUS || action.fallback==accessibility::Builtin.BLUR)
    {windows::apply_semantic_focus(handle,action)!;return result;}
    input::Event[2] events;uint count=action.source.copy_pointer_events(events[..])!;
    for(uint i=0;i<count;i++)
    {
        input::Event event=events[i];el::EventResult routed=handle.dispatch_event(event)!;ui::Action chosen=routed.action;
        defer catch
        {
            // Reacquire the checked Window; a scoped handler may request its
            // deferred removal. Never reuse a Tree pointer after that scope.
            if(try record=windows::access(handle))
            {if(routed.token.present()){if(catch record.tree.cancel_default(routed.token)){} }}
        }
        // Release Window/Tree listener scopes before acquiring the root model.
        window.@update(handle.registry.app;entity::Context{Type} model,windows::Context scope)
        {el::Tree* tree=&windows::context_data(scope)!.tree;handler(model,tree,event,chosen)!;scope.refresh()!;}!;
        result.input_events++;if(chosen)result.action=chosen;
    }
    return result;
}

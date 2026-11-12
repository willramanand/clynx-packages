// Private checked routing for observe_in/subscribe_in/observe_global_in.
// No saved Window Registry is dereferenced before live App registration lookup.
module ui::windows;
import gpui @public,ui::views @public;
struct ObserverWindowScope @private { Context context;bool available; }
fn gpui::WindowSeed? prepare_observer_window(gpui::App* app,VisualOrigin origin,gpui::EntityId target,bool associate) @private
{
    if(origin.app()! != app)return gpui::WRONG_APP~;
    AnyWindowHandle handle=origin.window_handle()!;
    if(!associate)return {};
    return gpui::prepare_observer_window_seed(app,target,window_route(handle));
}
fn ObserverWindowScope? enter_observer_window(gpui::App* app,gpui::EntityId target,VisualOrigin fixed_origin,bool fixed) @private
{
    gpui::validate_app(app)!;AnyWindowHandle selected;
    if(fixed)
    {
        AnyWindowHandle? handle=fixed_origin.window_handle();
        if(catch error=handle)
        {
            if(error==STALE_WINDOW || error==REGISTRY_CLOSED || error==REGISTRY_MOVED)return {};
            return error~;
        }
        selected=handle;
    }
    else
    {
        gpui::WindowRoute route=gpui::lookup_current_window(app,target)!;
        if(!route.owner || route.app!=app.identity)return {};
        foreach(sink : app.window_sinks)
        {
            if(sink.state!=route.owner || sink.invalidate!=&invalidate)continue;
            Registry* registry=sink.state;
            if(registry.identity!=route.registry || registry.app!=app || registry.app_identity!=app.identity)return {};
            selected=current_window_target(app,route);break;
        }
        if(!selected.registry)return {};
    }
    Record* record=access(selected,app)!;
    if(record.access!=Access.NONE || (record.desktop_busy&&!modal_updates_allowed(record)) || selected.registry.mutating)return {};
    return {begin_context(selected,app)!,true};
}
fn void leave_observer_window(ObserverWindowScope* scope) @private
{if(scope.available)end_context(scope.context);*scope={};}

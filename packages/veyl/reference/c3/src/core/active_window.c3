// App active-window/action selection adapted from pinned Zed app.rs:2886/2942,
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Native Host providers are explicit App resources; callbacks stay private.
module gpui;
import ui,ui::windows @public;
excuse {ACTIVE_WINDOW_BUSY,INVALID_ACTIVE_WINDOW,STALE_ACTIVE_PROVIDER}
struct ActiveWindow {bool present;ui::windows::AnyWindowHandle window;}
alias ActiveWindowQuery @private=fn ActiveWindow?(void* state,App* app);
struct ActiveWindowProvider @private {void* state;ActiveWindowQuery query;ulong generation;}
struct ActiveWindowProviderToken @private {App* app;ulong identity,generation;uint slot;}
fn void? active_provider_room(App* app) @private
{
    validate_app(app)!;WindowLifecycleState* state=lifecycle_state(app);
    if(state.active_window_query)return ACTIVE_WINDOW_BUSY~;
    if(state.active_provider_serial==ulong::max)return GENERATION_EXHAUSTED~;
    foreach(provider:state.active_providers)if(!provider.state)return;
    return CAPACITY~;
}
fn ActiveWindowProviderToken? attach_active_provider(App* app,void* payload,ActiveWindowQuery query) @private
{
    active_provider_room(app)!;if(!payload || !query)return INVALID_CALLBACK~;
    WindowLifecycleState* state=app.window_lifecycle;
    foreach(provider:state.active_providers)if(provider.state==payload)return ALREADY_INITIALIZED~;
    attach_resource(app)!;
    foreach(i,&provider:state.active_providers)if(!provider.state)
    {*provider={payload,query,++state.active_provider_serial};return {app,app.identity,provider.generation,(uint)i+1};}
    unreachable();
}
fn void? active_provider_detach_preflight(ActiveWindowProviderToken token) @private
{
    validate_app(token.app)!;
    if(token.identity!=token.app.identity || !token.slot || token.slot>LIFECYCLE_LIMIT || !token.app.window_lifecycle)return STALE_ACTIVE_PROVIDER~;
    WindowLifecycleState* state=token.app.window_lifecycle;
    if(state.active_window_query)return ACTIVE_WINDOW_BUSY~;
    ActiveWindowProvider* provider=&state.active_providers[token.slot-1];
    if(!provider.state || provider.generation!=token.generation)return STALE_ACTIVE_PROVIDER~;
}
fn void detach_active_provider(ActiveWindowProviderToken token) @private
{active_provider_detach_preflight(token)!!;token.app.window_lifecycle.active_providers[token.slot-1]={};detach_resource(token.app);}
fn ActiveWindow? App.active_window(&self)
{
    validate_app(self)!;ActiveWindow selected;if(!self.window_lifecycle)return selected;
    WindowLifecycleState* state=self.window_lifecycle;
    if(state.active_window_query)return ACTIVE_WINDOW_BUSY~;
    state.active_window_query=true;defer state.active_window_query=false;
    foreach(provider:state.active_providers)if(provider.state)
    {
        if(!provider.query || !provider.generation)return INVALID_ACTIVE_WINDOW~;
        ActiveWindow result=provider.query(provider.state,self)!;
        if(!result.present){if(result.window.registry)return INVALID_ACTIVE_WINDOW~;continue;}
        (void)ui::windows::access(result.window,self)!;
        if(selected.present)return INVALID_ACTIVE_WINDOW~;selected=result;
    }
    // Another provider callback may retire an earlier selected Window.
    if(selected.present)(void)ui::windows::access(selected.window,self)!;
    return selected;
}
fn void? App.dispatch_action(&self,ui::Action action)
{
    validate_app(self)!;if(!action)return INVALID_CALLBACK~;
    ActiveWindow active=self.active_window()!;
    if(active.present){(void)active.window.dispatch_action(action)!;return;}
    (void)self.dispatch_global_action(action)!;
}
fn bool? App.is_action_available(&self,ui::Action action)
{
    validate_app(self)!;if(!action)return INVALID_CALLBACK~;
    ActiveWindow? query=self.active_window();
    if(catch ignored=query){}else
    {
        ActiveWindow active=query;
        if(active.present)
        {
            bool? available=active.window.is_action_available(action);
            if(catch unavailable=available){}else if(available)return true;
        }
    }
    return self.has_global_action(action);
}

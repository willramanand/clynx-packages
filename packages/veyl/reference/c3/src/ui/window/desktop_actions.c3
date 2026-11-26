// Native activation is authoritative, independently of ambient Window scopes.
module gpui::desktop;
import gpui @public,ui::windows @public,platform::windowing @public;
alias windows=module ui::windows;alias controls=module platform::windowing;
fn gpui::ActiveWindow? query_active_window(void* payload,gpui::App* app) @private
{
    State* state=payload;windows::registry_ok(state.windows)!;
    if(state.windows.app!=app)return gpui::WRONG_APP~;
    gpui::ActiveWindow selected;
    // Preserve Host busy when called from a scoped native callback.
    bool busy=state.busy;state.busy=true;defer state.busy=busy;
    foreach(i,slot:state.windows.slots)
    {
        if(!slot.record || !slot.record.desktop.target)continue;
        if(!state.services.query)return controls::UNAVAILABLE~;
        windows::AnyWindowHandle handle=handle_for(state,(uint)i);
        windows::Record* record=target(state,handle)!;
        bool desktop_busy=record.desktop_busy;record.desktop_busy=true;defer record.desktop_busy=desktop_busy;
        controls::State native=state.services.query(state.driver.user,record.desktop.target)!;
        if(!native.valid())return controls::INVALID_STATE~;
        (void)target(state,handle)!;
        if(native.active)
        {if(selected.present)return gpui::INVALID_ACTIVE_WINDOW~;selected={true,handle};}
    }
    if(selected.present)(void)target(state,selected.window)!;
    return selected;
}

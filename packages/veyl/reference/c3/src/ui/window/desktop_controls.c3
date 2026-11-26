// Checked Host window controls over optional private native service hooks.
module gpui::desktop;
import gpui @public, ui::windows @public, ui::views, platform::windowing @public;
import ui::elements @public;
alias windows=module ui::windows;
alias controls=module platform::windowing;
fn windows::AnyWindowHandle? Host.open_options(&self,ui::views::AnyView* root,controls::Options options)
{
    State* state=host_state(self)!; options=options.canonical()!;
    if (!state.services.open) return controls::UNAVAILABLE~;
    if (!root) return INVALID_OPTIONS~;
    (void)root.id()!;
    if (root.registry.app!=state.windows.app) return gpui::WRONG_APP~;
    state.busy=true; defer state.busy=false;
    ui::views::AnyView copy=root.clone()!; defer copy.dispose();
    windows::AnyWindowHandle handle=state.windows.create(&copy,{0,0,(float)options.bounds.width,(float)options.bounds.height})!;
    defer catch handle.remove()!!;
    void* native=state.services.open(state.driver.user,options)!;
    if (!native) return controls::UNAVAILABLE~;
    windows::Record* record=windows::access(handle)!!;
    record.desktop={.driver=state.driver,.target=native,.needs_present=true};
    bind_property_source(state,handle);
    DpiSnapshot initial=capture_dpi(state,handle,{options.bounds.width,options.bounds.height})!;
    (void)prepare_dpi_layout(state,handle,initial,false)!;seed_native_lifecycle(handle);
    root.release()!; return handle;
}
fn windows::Record*? control_target(Host* host,windows::AnyWindowHandle handle,State** state_out) @private
{
    State* state=host_state(host)!; windows::Record* record=target(state,handle)!;
    if (record.access!=windows::Access.NONE || record.desktop_busy || state.windows.mutating) return windows::WINDOW_BUSY~;
    *state_out=state; return record;
}
fn controls::State? Host.window_state(&self,windows::AnyWindowHandle handle)
{
    State* state; windows::Record* record=control_target(self,handle,&state)!;
    if (!state.services.query) return controls::UNAVAILABLE~;
    state.busy=true; defer state.busy=false; record.desktop_busy=true; defer record.desktop_busy=false;
    controls::State result=state.services.query(state.driver.user,record.desktop.target)!;
    if (!result.valid()) return controls::INVALID_STATE~;
    record=target(state,handle)!;remember_property_sample(state,handle,&result,false);
    return result;
}
fn controls::WindowBounds? Host.window_bounds(&self,windows::AnyWindowHandle handle)=>self.window_state(handle)!.window_bounds();
fn void? Host.set_cursor(&self,windows::AnyWindowHandle handle,controls::CursorStyle style)
{
    State* state; windows::Record* record=control_target(self,handle,&state)!;
    if ((uint)style>20) return controls::INVALID_OPTIONS~;
    if (!state.services.cursor) return controls::UNAVAILABLE~;
    state.busy=true; defer state.busy=false; record.desktop_busy=true; defer record.desktop_busy=false;
    state.services.cursor(state.driver.user,record.desktop.target,style)!;
}
fn controls::CursorStyle? Host.cursor_style(&self,windows::AnyWindowHandle handle)
{
    State* state; windows::Record* record=control_target(self,handle,&state)!;
    if (!state.services.cursor_query) return controls::UNAVAILABLE~;
    state.busy=true; defer state.busy=false; record.desktop_busy=true; defer record.desktop_busy=false;
    controls::CursorStyle style=state.services.cursor_query(state.driver.user,record.desktop.target)!;
    if ((uint)style>20) return controls::INVALID_STATE~;
    return style;
}
fn void? Host.window_command(&self,windows::AnyWindowHandle handle,controls::Command command)
{
    State* state; windows::Record* record=control_target(self,handle,&state)!;
    if ((uint)command>6) return controls::INVALID_OPTIONS~;
    if (!state.services.command) return controls::UNAVAILABLE~;
    state.busy=true; defer state.busy=false; record.desktop_busy=true; defer record.desktop_busy=false;
    state.services.command(state.driver.user,record.desktop.target,command)!; record.desktop.needs_present=true;
    (void)target(state,handle)!;publish_host_properties(state,handle,false)!;
}
fn void? Host.set_window_title(&self,windows::AnyWindowHandle handle,String title)
{
    State* state; windows::Record* record=control_target(self,handle,&state)!; (void)controls::options(title,1,1)!;
    if (!state.services.title) return controls::UNAVAILABLE~;
    bool semantic=record.tree.state.semantics!=null;
    if(semantic)(void)ui::elements::semantic_title_admission(&record.tree,title)!;
    state.busy=true; defer state.busy=false; record.desktop_busy=true; defer record.desktop_busy=false;
    {
        uint guard=64;if(semantic)guard=ui::elements::enter_listener_tree(&record.tree)!;
        defer {if(guard<64)ui::elements::leave_listener_tree(guard);}
        state.services.title(state.driver.user,record.desktop.target,title)!;
    }
    record=target(state,handle)!;
    if(record.tree.state.semantics)record.tree.set_accessibility_title(title)!;
}
fn void? Host.resize_window(&self,windows::AnyWindowHandle handle,uint width,uint height)
{
    State* state; windows::Record* record=control_target(self,handle,&state)!; (void)controls::options("",width,height)!;
    if (!state.services.resize) return controls::UNAVAILABLE~;
    state.busy=true; defer state.busy=false; record.desktop_busy=true; defer record.desktop_busy=false;
    state.services.resize(state.driver.user,record.desktop.target,width,height)!;
    (void)target(state,handle)!;publish_host_properties(state,handle,false)!;
}
fn void? Host.decide_window_close(&self,windows::AnyWindowHandle handle,controls::CloseRequest request,bool accept)
{
    State* state; windows::Record* record=control_target(self,handle,&state)!;
    if (!request.present()) return controls::STALE_CLOSE_REQUEST~;
    if (!state.services.close) return controls::UNAVAILABLE~;
    state.busy=true; defer state.busy=false; record.desktop_busy=true; defer record.desktop_busy=false;
    state.services.close(state.driver.user,record.desktop.target,request,accept)!;
}

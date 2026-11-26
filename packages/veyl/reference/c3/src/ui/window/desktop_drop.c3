module gpui::desktop;
import ui::windows @public,ui::elements,platform::windowing,input;
fn windowing::FileDropStatus? Host.enable_file_drops(&self,ui::windows::AnyWindowHandle handle,bool enabled)
{
    State* state=host_state(self)!;ui::windows::Record* record=target(state,handle)!;
    if(record.access!=ui::windows::Access.NONE||record.desktop_busy||state.windows.mutating)return ui::windows::WINDOW_BUSY~;
    if(!state.services.file_drop)return windowing::UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    return state.services.file_drop(state.driver.user,record.desktop.target,enabled);
}
fn windowing::FileDropStatus? Host.file_drop_status(&self,ui::windows::AnyWindowHandle handle)
{
    State* state=host_state(self)!;ui::windows::Record* record=target(state,handle)!;
    if(record.access!=ui::windows::Access.NONE||record.desktop_busy||state.windows.mutating)return ui::windows::WINDOW_BUSY~;
    if(!state.services.file_drop_query)return windowing::UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    return state.services.file_drop_query(state.driver.user,record.desktop.target);
}
// FileSubmit activates the receiving window before the source-style bubbling
// mouse-up route. This runs after native poll; OLE never invokes application UI.
fn ui::elements::EventResult? Host.dispatch_batch_event(&self,ui::windows::AnyWindowHandle handle,input::Batch* batch,uint index)
{
    State* state=host_state(self)!;ui::windows::Record* record=target(state,handle)!;
    if(!batch||batch.count>input::CAPACITY||index>=batch.count||!batch.storage[index].valid())return input::INVALID_EVENT~;
    if(record.access!=ui::windows::Access.NONE||record.desktop_busy||state.windows.mutating)return ui::windows::WINDOW_BUSY~;
    state.busy=true;defer state.busy=false;
    if(batch.storage[index].kind==input::Kind.FILE_SUBMIT&&state.services.command){
        record.desktop_busy=true;defer record.desktop_busy=false;
        state.services.command(state.driver.user,record.desktop.target,windowing::Command.ACTIVATE)!;
    }
    return handle.dispatch_batch_event(batch,index);
}

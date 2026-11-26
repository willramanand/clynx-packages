// Copied provider boundaries. No Store/App pointer is retained by the backend.
module gpui::desktop;
import gpui @public, ui::windows @public, accessibility, libc;
import ui::elements @public;
alias windows=module ui::windows;
fn accessibility::ProviderStatus? Host.install_accessibility(&self,windows::AnyWindowHandle handle)
{
    State* state;windows::Record* record=control_target(self,handle,&state)!;
    if(!state.services.a11y_install)return accessibility::PROVIDER_UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    accessibility::ProviderStatus status=state.services.a11y_install(state.driver.user,record.desktop.target)!;
    if(!status.valid())return accessibility::PROVIDER_FAILED~;return status;
}
fn accessibility::ProviderStatus? Host.accessibility_status(&self,windows::AnyWindowHandle handle)
{
    State* state;windows::Record* record=control_target(self,handle,&state)!;
    if(!state.services.a11y_status)return accessibility::PROVIDER_UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    accessibility::ProviderStatus status=state.services.a11y_status(state.driver.user,record.desktop.target)!;
    if(!status.valid())return accessibility::PROVIDER_FAILED~;return status;
}
fn accessibility::ProviderStatus? Host.publish_accessibility(&self,windows::AnyWindowHandle handle,accessibility::Snapshot* snapshot)
{
    State* state;windows::Record* record=control_target(self,handle,&state)!;
    if(!snapshot || !snapshot.valid()!)return accessibility::INVALID_SNAPSHOT~;
    if(!state.services.a11y_publish)return accessibility::PROVIDER_UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    accessibility::ProviderStatus status=state.services.a11y_publish(state.driver.user,record.desktop.target,snapshot)!;
    if(!status.valid())return accessibility::PROVIDER_FAILED~;return status;
}
fn void? Host.clear_accessibility(&self,windows::AnyWindowHandle handle)
{
    State* state;windows::Record* record=control_target(self,handle,&state)!;
    if(!state.services.a11y_clear)return accessibility::PROVIDER_UNAVAILABLE~;
    clear_semantics_admission(record)!;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    {
        uint guard=64;
        if(record.tree.state.semantics && record.tree.state.semantics.host_enabled)guard=ui::elements::enter_listener_tree(&record.tree)!;
        defer {if(guard<64)ui::elements::leave_listener_tree(guard);}
        state.services.a11y_clear(state.driver.user,record.desktop.target)!;
    }
    record=target(state,handle)!;disable_host_semantics(record);
}
fn uint? Host.drain_accessibility_actions(&self,windows::AnyWindowHandle handle,accessibility::ActionRequest[] output)
{
    State* state;windows::Record* record=control_target(self,handle,&state)!;
    if(!state.services.a11y_drain)return accessibility::PROVIDER_UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    uint capacity=(uint)(output.len<accessibility::PROVIDER_QUEUE_LIMIT ? output.len:accessibility::PROVIDER_QUEUE_LIMIT);
    accessibility::ActionRequest* staged=libc::malloc(accessibility::ActionRequest::size*accessibility::PROVIDER_QUEUE_LIMIT);
    if(!staged)return accessibility::CAPACITY~;defer libc::free(staged);
    uint count=state.services.a11y_drain(state.driver.user,record.desktop.target,staged[:capacity])!;
    if(count>capacity)return accessibility::PROVIDER_FAILED~;
    for(uint i=0;i<count;i++)if(!staged[i].target.tree || !staged[i].target.revision || !staged[i].target.incarnation || !staged[i].data.valid(staged[i].action))return accessibility::INVALID_REQUEST~;
    for(uint i=0;i<count;i++)output[i]=staged[i];return count;
}

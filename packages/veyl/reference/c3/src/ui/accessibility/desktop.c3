// AT-first demand uses the existing native placeholder serial/wake transport.
// No Store/App callback or native ABI is added. Ordinary Host pump stays sole.
module gpui::desktop;
import gpui @public,ui::windows @public,ui::elements @public,ui::accessibility @public,accessibility @public,text::unicode;
alias windows=module ui::windows;alias el=module ui::elements;alias a11y=module accessibility;
fn void? apply_semantic_demand(windows::Record* record,a11y::ProviderStatus status) @private
{
    if(!status.valid() || status.faulted)return a11y::PROVIDER_FAILED~;
    el::SemanticTree* runtime=record.tree.state.semantics;
    if(status.published_tree && status.published_tree!=runtime.store.identity)return a11y::STALE_PUBLICATION~;
    if(status.published_revision>runtime.store.state.revision)return a11y::STALE_PUBLICATION~;
    if(runtime.provider_generation!=status.generation || runtime.demand_serial!=status.demand_serial)
    {
        (void)record.tree.request_accessibility(status.installed && status.active)!;
        runtime.provider_generation=status.generation;runtime.demand_serial=status.demand_serial;
    }
    if(!status.installed)
    {
        // Explicit native clear disables this opt-in. It must not silently
        // recreate a provider the caller just cleared. No AT-detach inference.
        if(runtime.store.status()!.requested)(void)record.tree.request_accessibility(false)!;
        runtime.host_enabled=false;
        runtime.host_retired=true;
    }
    runtime.provider_revision=status.published_revision;
}
fn a11y::ProviderStatus? Host.enable_semantics(&self,windows::AnyWindowHandle handle,String title="",bool force_disabled=false)
{
    State* state;windows::Record* record=control_target(self,handle,&state)!;
    if(!state.services.a11y_install || !state.services.a11y_status || !state.services.a11y_publish)return a11y::PROVIDER_UNAVAILABLE~;
    if(title.len>a11y::PROPERTY_TEXT_LIMIT || !unicode::valid_utf8(title))return a11y::INVALID_PROPERTY~;
    if(record.tree.state.active || el::listener_tree_busy(&record.tree))return windows::WINDOW_BUSY~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    bool created=!record.tree.state.semantics;
    if(created){record.tree.enable_accessibility(title,force_disabled)!;}
    else
    {
        if(record.tree.state.semantics.store.state.forced_disabled!=force_disabled)return gpui::ALREADY_INITIALIZED~;
        (void)el::semantic_title_admission(&record.tree,title)!;
    }
    defer catch {if(created)el::close_semantics(record.tree.state)!!;}
    a11y::ProviderStatus status;
    {uint guard=el::enter_listener_tree(&record.tree)!;defer el::leave_listener_tree(guard);status=state.services.a11y_install(state.driver.user,record.desktop.target)!;}
    // UIA-capable adapter calls may reenter native retirement. Reacquire the
    // checked C3 record and use only returned copied status after mutation.
    record=target(state,handle)!;apply_semantic_demand(record,status)!;
    record.tree.set_accessibility_title(title)!;
    record.tree.state.semantics.host_enabled=true;record.tree.state.semantics.host_retired=false;return status;
}
fn void? clear_semantics_admission(windows::Record* record) @private
{
    if(!record.tree.state.semantics || !record.tree.state.semantics.host_enabled)return;
    if(record.tree.state.active || el::listener_tree_busy(&record.tree) || record.tree.app.global_mutating)return windows::WINDOW_BUSY~;
}
fn void disable_host_semantics(windows::Record* record) @private
{
    el::SemanticTree* runtime=record.tree.state.semantics;
    if(!runtime || !runtime.host_enabled)return;
    (void)record.tree.request_accessibility(false)!!;
    runtime.host_enabled=false;runtime.host_retired=true;runtime.provider_revision=0;
}
fn void? prepare_accessibility_demand(State* state,windows::AnyWindowHandle handle) @private
{
    windows::Record* record=target(state,handle)!;
    if(!record.tree.state.semantics || !record.tree.state.semantics.host_enabled)return;
    if(!state.services.a11y_status)return a11y::PROVIDER_UNAVAILABLE~;
    record.desktop_busy=true;defer record.desktop_busy=false;
    a11y::ProviderStatus status;
    {uint guard=el::enter_listener_tree(&record.tree)!;defer el::leave_listener_tree(guard);status=state.services.a11y_status(state.driver.user,record.desktop.target)!;}
    record=target(state,handle)!;apply_semantic_demand(record,status)!;
}
fn void? publish_committed_accessibility(State* state,windows::AnyWindowHandle handle) @private
{
    windows::Record* record=target(state,handle)!;el::SemanticTree* runtime=record.tree.state.semantics;
    if(!runtime || !runtime.host_enabled || !runtime.store.status()!.active || runtime.store.status()!.needs_initial)return;
    if(!runtime.published_epoch || runtime.published_epoch!=record.tree.state.committed_epoch || record.tree.state.layout_dirty)return;
    if(runtime.provider_revision==runtime.store.state.revision)return;
    if(!state.services.a11y_publish)return a11y::PROVIDER_UNAVAILABLE~;
    a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);defer mem::free(snapshot);runtime.store.copy_snapshot(snapshot)!;
    if(!snapshot.valid()!)return a11y::INVALID_SNAPSHOT~;
    uint guard=el::enter_listener_tree(&record.tree)!;defer el::leave_listener_tree(guard);
    record.desktop_busy=true;defer record.desktop_busy=false;
    a11y::ProviderStatus status=state.services.a11y_publish(state.driver.user,record.desktop.target,snapshot)!;
    record=target(state,handle)!;
    if(!status.valid() || status.faulted || !status.installed || status.published_tree!=snapshot.tree || status.published_revision!=snapshot.revision)return a11y::PROVIDER_FAILED~;
    record.tree.state.semantics.provider_revision=status.published_revision;
}

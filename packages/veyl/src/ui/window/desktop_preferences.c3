module gpui::desktop;
import gpui @public,gpui::globals,ui::windows @public,platform::preferences @public,platform::windowing,input;
alias desktop_preferences=module platform::preferences;alias prefs_windows=module ui::windows;
fn void mark_preferences(State* state,input::Batch* batch) @private
{foreach(event:batch.storage[:batch.count])if(event.kind==input::Kind.PREFERENCES_CHANGED)state.preferences_dirty=true;}
fn bool preferences_followed(State* state) @private
{
    gpui::App* app=state.windows.app;
    if(app.frames&&app.frames.motion_policy==desktop_preferences::FollowPolicy.FOLLOW_SYSTEM)return true;
    if(globals::has{desktop_preferences::Snapshot}(app)!!)return true;
    foreach(slot:state.windows.slots)if(slot.record && slot.record.frame_preferences.policy==desktop_preferences::FollowPolicy.FOLLOW_SYSTEM)return true;
    return false;
}
fn bool preferences_watched(State* state) @private
{
    if(preferences_followed(state))return true;
    foreach(i,slot:state.windows.slots)if(slot.record && (ui::windows::property_interest(handle_for(state,(uint)i))&2))return true;
    return false;
}
fn desktop_preferences::FramePreferenceStatus? frame_preference_status(State* state,prefs_windows::Record* record) @private
{
    if(!state.services.frame_query)return platform::windowing::UNAVAILABLE~;
    bool busy=record.desktop_busy;record.desktop_busy=true;defer record.desktop_busy=busy;
    platform::windowing::FrameAppearanceStatus current=state.services.frame_query(state.driver.user,record.desktop.target)!;
    if(!current.valid())return platform::windowing::INVALID_STATE~;
    desktop_preferences::FrameBinding* binding=&record.frame_preferences;
    return{binding.policy,binding.known,binding.snapshot,binding.manual,current};
}
fn void? apply_window_preferences(State* state,prefs_windows::Record* record,desktop_preferences::Snapshot snapshot) @private
{
    if(!snapshot.valid())return desktop_preferences::INVALID_SNAPSHOT~;
    desktop_preferences::FrameBinding* binding=&record.frame_preferences;
    if(binding.policy==desktop_preferences::FollowPolicy.FOLLOW_SYSTEM){
        if(!state.services.frame_set)return platform::windowing::UNAVAILABLE~;
        platform::windowing::FrameAppearance desired=desktop_preferences::frame_appearance(binding.manual,snapshot)!;
        desktop_preferences::FramePreferenceStatus current=frame_preference_status(state,record)!;
        if(!current.applied.configured||!desktop_preferences::same_frame(current.applied.requested,desired)){
            bool busy=record.desktop_busy;record.desktop_busy=true;defer record.desktop_busy=busy;
            (void)state.services.frame_set(state.driver.user,record.desktop.target,desired)!;
        }
    }
    binding.snapshot=snapshot;binding.known=true;binding.dirty=false;
}
fn void? apply_preferences(State* state,desktop_preferences::Snapshot snapshot) @private
{
    (void)state.windows.app.apply_system_preferences(snapshot)!;
    foreach(i,slot:state.windows.slots)if(slot.record&&slot.record.desktop.target){
        prefs_windows::Record* record=slot.record;
        if(record.access!=prefs_windows::Access.NONE||record.desktop_busy||state.windows.mutating)return prefs_windows::WINDOW_BUSY~;
        apply_window_preferences(state,record,snapshot)!;
        publish_property_appearance(state,handle_for(state,(uint)i),snapshot)!;
    }
}
fn void? apply_pending_preferences(State* state) @private
{
    if(!state.preferences_dirty)return;
    if(!preferences_watched(state)){state.preferences_dirty=false;return;}
    desktop_preferences::Snapshot snapshot=desktop_preferences::snapshot()!;
    if(preferences_followed(state)){apply_preferences(state,snapshot)!;}
    else
    {
        // A property subscription demands only readonly source classification;
        // it does not create a persistent App-global/manual-frame consumer.
        foreach(i,slot:state.windows.slots)if(slot.record && slot.record.desktop.target)publish_property_appearance(state,handle_for(state,(uint)i),snapshot)!;
    }
    state.preferences_dirty=false;
}
fn desktop_preferences::Snapshot? Host.refresh_system_preferences(&self)
{
    State* state=host_state(self)!;gpui::App* app=state.windows.app;
    if(app.active_scopes||app.flushing||app.global_mutating)return gpui::BORROW_CONFLICT~;
    state.busy=true;defer state.busy=false;desktop_preferences::Snapshot snapshot=desktop_preferences::snapshot()!;
    apply_preferences(state,snapshot)!;state.preferences_dirty=false;return snapshot;
}
fn void? Host.apply_system_preferences(&self,desktop_preferences::Snapshot snapshot)
{
    State* state=host_state(self)!;gpui::App* app=state.windows.app;
    if(app.active_scopes||app.flushing||app.global_mutating)return gpui::BORROW_CONFLICT~;
    state.busy=true;defer state.busy=false;apply_preferences(state,snapshot)!;state.preferences_dirty=false;
}
fn desktop_preferences::FramePreferenceStatus? Host.frame_preferences(&self,prefs_windows::AnyWindowHandle handle)
{
    State* state;prefs_windows::Record* record=control_target(self,handle,&state)!;
    state.busy=true;defer state.busy=false;return frame_preference_status(state,record);
}
fn desktop_preferences::FramePreferenceStatus? Host.follow_frame_appearance(&self,prefs_windows::AnyWindowHandle handle,desktop_preferences::FollowPolicy policy)
{
    State* state;prefs_windows::Record* record=control_target(self,handle,&state)!;
    if((uint)policy>1)return desktop_preferences::INVALID_SNAPSHOT~;if(!state.services.frame_set||!state.services.frame_query)return platform::windowing::UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;desktop_preferences::FrameBinding* binding=&record.frame_preferences;
    if(binding.policy==policy)return frame_preference_status(state,record);
    if(policy==desktop_preferences::FollowPolicy.MANUAL){
        (void)state.services.frame_set(state.driver.user,record.desktop.target,binding.manual)!;binding.policy=policy;binding.dirty=false;return frame_preference_status(state,record);
    }
    desktop_preferences::Snapshot snapshot=desktop_preferences::snapshot()!;desktop_preferences::FramePreferenceStatus current=frame_preference_status(state,record)!;
    platform::windowing::FrameAppearance desired=desktop_preferences::frame_appearance(current.applied.requested,snapshot)!;
    (void)state.services.frame_set(state.driver.user,record.desktop.target,desired)!;
    *binding={policy,snapshot,current.applied.requested,true,false};return frame_preference_status(state,record);
}

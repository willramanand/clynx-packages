// Native preferences are copied App globals. Window render reads participate
// in existing typed global dependencies/observers; native messages run no App
// callback. Motion following is an explicit C3 extension, MANUAL by default.
module gpui;
import gpui::globals,platform::preferences @public;
alias system_preferences=module platform::preferences;
fn system_preferences::Snapshot? App.system_preferences(&self)=>globals::get{system_preferences::Snapshot}(self);
fn bool? App.apply_system_preferences(&self,system_preferences::Snapshot value)
{
    validate_app(self)!;if(!value.valid())return system_preferences::INVALID_SNAPSHOT~;
    system_preferences::Snapshot prior;bool known=globals::try_get{system_preferences::Snapshot}(self,&prior)!;
    bool changed=!known||!prior.equals(value);
    if(changed)globals::set{system_preferences::Snapshot}(self,value)!;
    if(self.frames&&self.frames.motion_policy==system_preferences::FollowPolicy.FOLLOW_SYSTEM&&self.frames.reduce_motion!=value.reduce_motion){self.frames.reduce_motion=value.reduce_motion;self.invalidate()!;}
    return changed;
}
fn system_preferences::Snapshot? App.refresh_system_preferences(&self)
{validate_app(self)!;system_preferences::Snapshot value=system_preferences::snapshot()!;(void)self.apply_system_preferences(value)!;return value;}
fn system_preferences::FollowPolicy? FrameScheduler.motion_policy(self)
{FrameState* state=frame_state(frame_scheduler_app(self)!,false)!;return state ? state.motion_policy:system_preferences::FollowPolicy.MANUAL;}
fn void? FrameScheduler.set_motion_policy(self,system_preferences::FollowPolicy policy)
{
    App* app=frame_scheduler_app(self)!;if((uint)policy>1)return system_preferences::INVALID_SNAPSHOT~;
    FrameState* state=frame_state(app,false)!;
    if((state?state.motion_policy:system_preferences::FollowPolicy.MANUAL)==policy)return;
    bool next;
    if(policy==system_preferences::FollowPolicy.FOLLOW_SYSTEM){system_preferences::Snapshot value=app.refresh_system_preferences()!;next=value.reduce_motion;state=frame_state(app)!;}
    else {if(!state)return;next=state.manual_reduce_motion;}
    state.motion_policy=policy;bool changed=state.reduce_motion!=next;state.reduce_motion=next;if(changed)app.invalidate()!;
}

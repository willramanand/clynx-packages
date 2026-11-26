// Opt-in copied frame preference policy. The normal rendering/input owners
// remain unchanged; no native/WinRT application callback is retained.
module gpu;
import platform::preferences @public,platform::window @public,platform::windowing,input;
alias prefs=module platform::preferences;alias prefs_window=module platform::window;
alias PreferenceFrameGet @private=fn platform::windowing::FrameAppearanceStatus?(prefs_window::Window window);
alias PreferenceFrameSet @private=fn platform::windowing::FrameAccepted?(prefs_window::Window window,platform::windowing::FrameAppearance value);
struct PreferenceFrameApi @private {PreferenceFrameGet get;PreferenceFrameSet set;}
PreferenceFrameApi preference_frame_api @private={&prefs_window::frame_appearance,&prefs_window::set_frame_appearance};
fn void mark_preferences(State* state,input::Batch* batch) @private
{foreach(event:batch.storage[:batch.count])if(event.kind==input::Kind.PREFERENCES_CHANGED)state.frame_preferences.dirty=true;}
fn prefs::FramePreferenceStatus? preferences_status(State* state) @private
{prefs::FrameBinding* binding=&state.frame_preferences;platform::windowing::FrameAppearanceStatus current=preference_frame_api.get(state.window)!;if(!current.valid())return platform::windowing::INVALID_STATE~;return{binding.policy,binding.known,binding.snapshot,binding.manual,current};}
fn prefs::FramePreferenceStatus? frame_preferences(RendererOwner owner)
{RendererOwner pin=owner.clone()!;defer pin.release()!!;return preferences_status(state_for(pin)!);}
fn void? apply_frame_preferences(State* state,prefs::Snapshot value) @private
{
    if(!value.valid())return prefs::INVALID_SNAPSHOT~;
    prefs::FrameBinding* binding=&state.frame_preferences;
    if(binding.policy==prefs::FollowPolicy.FOLLOW_SYSTEM){
        platform::windowing::FrameAppearance desired=prefs::frame_appearance(binding.manual,value)!;
        platform::windowing::FrameAppearanceStatus current=preference_frame_api.get(state.window)!;if(!current.valid())return platform::windowing::INVALID_STATE~;
        if(!current.configured||!prefs::same_frame(current.requested,desired))(void)preference_frame_api.set(state.window,desired)!;
    }
    binding.snapshot=value;binding.known=true;binding.dirty=false;
}
fn prefs::FramePreferenceStatus? apply_system_preferences(RendererOwner owner,prefs::Snapshot value)
{RendererOwner pin=owner.clone()!;defer pin.release()!!;State* state=state_for(pin)!;apply_frame_preferences(state,value)!;return preferences_status(state);}
fn prefs::FramePreferenceStatus? refresh_system_preferences(RendererOwner owner)
{RendererOwner pin=owner.clone()!;defer pin.release()!!;State* state=state_for(pin)!;apply_frame_preferences(state,prefs::snapshot()!)!;return preferences_status(state);}
fn prefs::FramePreferenceStatus? follow_frame_appearance(RendererOwner owner,prefs::FollowPolicy policy)
{
    RendererOwner pin=owner.clone()!;defer pin.release()!!;State* state=state_for(pin)!;if((uint)policy>1)return prefs::INVALID_SNAPSHOT~;
    prefs::FrameBinding* binding=&state.frame_preferences;if(binding.policy==policy)return preferences_status(state);
    if(policy==prefs::FollowPolicy.MANUAL){(void)preference_frame_api.set(state.window,binding.manual)!;binding.policy=policy;binding.dirty=false;return preferences_status(state);}
    prefs::Snapshot value=prefs::snapshot()!;platform::windowing::FrameAppearanceStatus current=preference_frame_api.get(state.window)!;if(!current.valid())return platform::windowing::INVALID_STATE~;
    platform::windowing::FrameAppearance desired=prefs::frame_appearance(current.requested,value)!;
    (void)preference_frame_api.set(state.window,desired)!;
    *binding={policy,value,current.requested,true,false};return preferences_status(state);
}
fn void? refresh_frame_preferences(State* state) @private
{if(state.frame_preferences.policy==prefs::FollowPolicy.FOLLOW_SYSTEM&&state.frame_preferences.dirty)apply_frame_preferences(state,prefs::snapshot()!)!;}

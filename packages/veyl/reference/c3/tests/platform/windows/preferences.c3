// Private codec and copied Renderer policy. No native window or GPU created.
module platform::preferences;
import platform::windows::preferences @public,preferences_checks;
alias packet_native=module platform::windows::preferences;
packet_native::Packet test_packet;int test_result=1;uint test_queries;bool test_bad_fact;
fn uint pref_fact(uint index)=>test_bad_fact&&index==0?2:packet_native::fact(index);
fn int pref_query(uint abi,packet_native::Packet* output){test_queries++;*output=test_packet;return test_result;}
fn void packet_checks()
{
    packet_native::Api prior=packet_native::api;defer packet_native::api=prior;packet_native::api={&pref_query,&pref_fact};
    preferences_checks::check(packet_native::verify_abi(),"Actual private C/C3 preferences ABI versions/sizes/offsets/SDK constants agree");
    test_packet={.abi=1,.appearance=1,.flags=3,.foreground=0x123456,.background=0xabcdef,.accent=0x778899,.contrast_foreground=0xffff00,.contrast_background=0,.highlight=0x456789,.highlight_text=0xffffff,.disabled_text=0x888888};
    Snapshot value=read_snapshot()!!;preferences_checks::check(value.appearance==Appearance.DARK&&value.high_contrast&&value.reduce_motion&&value.contrast_foreground_rgb==0xffff00&&value.foreground_rgb==0x123456,"Native copied codec preserves exact theme/contrast/motion/colors");
    test_bad_fact=true;uint count=test_queries;preferences_checks::check(preferences_checks::@fault_is(read_snapshot(),INVALID_SNAPSHOT)&&count==test_queries,"Wrong ABI rejects before native preferences read");test_bad_fact=false;
    test_packet.flags=4;preferences_checks::check(preferences_checks::@fault_is(read_snapshot(),INVALID_SNAPSHOT),"Unknown native flags reject");test_packet.flags=0;
    test_packet.foreground=0x1000000;preferences_checks::check(preferences_checks::@fault_is(read_snapshot(),INVALID_SNAPSHOT),"Native RGB checked before public return");test_packet.foreground=0;
    test_packet.appearance=2;preferences_checks::check(preferences_checks::@fault_is(read_snapshot(),INVALID_SNAPSHOT),"Native appearance enum checked before cast");test_packet.appearance=0;
    test_packet.abi=2;preferences_checks::check(preferences_checks::@fault_is(read_snapshot(),INVALID_SNAPSHOT),"Malformed result ABI rejects");test_packet.abi=1;
    test_result=-1;preferences_checks::check(preferences_checks::@fault_is(read_snapshot(),READ_FAILED),"SDK failure remains checked");test_result=-2;preferences_checks::check(preferences_checks::@fault_is(read_snapshot(),APARTMENT_MISMATCH),"Apartment mismatch remains distinct");test_result=-3;preferences_checks::check(preferences_checks::@fault_is(read_snapshot(),UNAVAILABLE),"Unavailable UISettings remains distinct");test_result=-4;preferences_checks::check(preferences_checks::@fault_is(read_snapshot(),BUSY),"Native nested read remains checked");test_result=1;
}

module gpu;
import platform::preferences @public,platform::window @public,platform::windowing,preferences_checks,platform,ownership,ownership::lease,input,std::io;
alias preference_checks=module preferences_checks;alias pref=module platform::preferences;alias pref_wc=module platform::windowing;
pref_wc::FrameAppearanceStatus test_frame;pref::Snapshot test_snapshot;uint preference_gets,preference_sets,preference_reads;bool preference_failure,preference_drop;
RendererOwner* preference_original;lease::Weak{Renderer} preference_weak;
excuse {EXPECTED_PREFERENCE_FAILURE}
fn void preference_check_pin()
{if(preference_drop){preference_drop=false;preference_original.release()!!;RendererOwner check=preference_weak.upgrade()!!;check.release()!!;}}
fn pref_wc::FrameAppearanceStatus? preference_get(platform::window::Window window){preference_gets++;preference_check_pin();if(preference_failure)return EXPECTED_PREFERENCE_FAILURE~;return test_frame;}
fn pref_wc::FrameAccepted? preference_set(platform::window::Window window,pref_wc::FrameAppearance value){preference_sets++;preference_check_pin();if(preference_failure)return EXPECTED_PREFERENCE_FAILURE~;test_frame={value,{.dark=true,.text=true},true};return test_frame.accepted;}
fn pref::Snapshot? preference_read(){preference_reads++;preference_check_pin();if(preference_failure)return EXPECTED_PREFERENCE_FAILURE~;return test_snapshot;}
fn void preferences_renderer_checks()
{
    PreferenceFrameApi saved=preference_frame_api;defer preference_frame_api=saved;preference_frame_api={&preference_get,&preference_set};
    pref::SnapshotReadFn old=pref::snapshot_reader;defer pref::snapshot_reader=old;pref::snapshot_reader=&preference_read;
    pref::packet_checks();preference_reads=preference_sets=preference_gets=0;preference_failure=false;test_snapshot=preference_checks::sample();
    RendererRegistry registry;State* state=mem::new(State);state.thread=platform::thread_id();RendererOwner owner=registry.new({state})!!;preference_original=&owner;preference_weak=owner.downgrade()!!;
    pref_wc::FrameAppearance base={.corners=pref_wc::CornerStyle.ROUND,.caption={pref_wc::FrameColorMode.CUSTOM,0x336699},.text={pref_wc::FrameColorMode.CUSTOM,0xffffff}};
    (void)set_frame_appearance(owner,base)!!;(void)frame_preferences(owner)!!;preference_checks::check(!preference_reads,"Manual renderer frame API does not query preferences");
    test_snapshot=preference_checks::sample(true,true,true);pref::FramePreferenceStatus status=follow_frame_appearance(owner,pref::FollowPolicy.FOLLOW_SYSTEM)!!;
    preference_checks::check(status.policy==pref::FollowPolicy.FOLLOW_SYSTEM&&status.manual.caption.rgb==base.caption.rgb&&status.applied.requested.dark&&status.applied.requested.caption.mode==pref_wc::FrameColorMode.DEFAULT,"Renderer saves manual palette and follows exact dark/HC defaults with partial acceptance");
    uint sets=preference_sets;(void)apply_system_preferences(owner,test_snapshot)!!;preference_checks::check(preference_sets==sets,"Identical effective frame attributes avoid repeated native setters");
    input::Batch* batch=mem::new(input::Batch);batch.count=2;batch.storage[0]={.kind=input::Kind.PREFERENCES_CHANGED};batch.storage[1]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={9,4}};
    uint reads=preference_reads;mark_preferences(state,batch);preference_checks::check(state.frame_preferences.dirty&&reads==preference_reads&&batch.storage[1].key_ticket.sequence==4,"Captured renderer marker only dirties policy and leaves key ticket intact");mem::free(batch);
    preference_failure=true;preference_checks::check(preference_checks::@fault_is(refresh_frame_preferences(state),EXPECTED_PREFERENCE_FAILURE)&&state.frame_preferences.dirty,"Late renderer read failure retains retry authority");preference_failure=false;
    test_snapshot=preference_checks::sample(false,false,false);refresh_frame_preferences(state)!!;preference_checks::check(!state.frame_preferences.dirty&&!test_frame.requested.dark&&test_frame.requested.caption.rgb==base.caption.rgb,"Leaving contrast restores saved custom colors while following theme");
    (void)follow_frame_appearance(owner,pref::FollowPolicy.MANUAL)!!;preference_checks::check(pref::same_frame(test_frame.requested,base),"Explicit manual policy restores full saved frame");
    (void)follow_frame_appearance(owner,pref::FollowPolicy.FOLLOW_SYSTEM)!!;(void)set_frame_appearance(owner,base)!!;preference_checks::check(state.frame_preferences.policy==pref::FollowPolicy.MANUAL,"Explicit renderer frame setter stops following");
    uint gets=preference_gets;state.thread++;preference_checks::check(preference_checks::@fault_is(frame_preferences(owner),WRONG_THREAD)&&gets==preference_gets,"Optimized thread guard precedes frame callback");state.thread--;
    (void)follow_frame_appearance(owner,pref::FollowPolicy.FOLLOW_SYSTEM)!!;preference_drop=true;(void)refresh_system_preferences(owner)!!;
    preference_checks::check(preference_checks::@fault_is(preference_weak.upgrade(),ownership::STALE_HANDLE),"Explicit scoped renderer clone survives reader releasing caller lease and cleans up before return");
    state=mem::new(State);state.thread=platform::thread_id();owner=registry.new({state})!!;preference_weak=owner.downgrade()!!;preference_drop=true;(void)follow_frame_appearance(owner,pref::FollowPolicy.FOLLOW_SYSTEM)!!;
    preference_checks::check(preference_checks::@fault_is(preference_weak.upgrade(),ownership::STALE_HANDLE),"Follow-mode transition owns explicit pin through SDK and frame callbacks");
    state=mem::new(State);state.thread=platform::thread_id();owner=registry.new({state})!!;preference_weak=owner.downgrade()!!;preference_drop=true;(void)set_frame_appearance(owner,base)!!;
    preference_checks::check(preference_checks::@fault_is(preference_weak.upgrade(),ownership::STALE_HANDLE),"Manual setter owns explicit pin through late native/frame callback publication");
    registry.close()!!;io::printn("Preferences native codec/renderer passed: ABI admission, exact copied values, partial frame acceptance, manual/HC restore, dirty-only batch capture, retry, explicit lease pins and optimized thread/stale guards; no window/GPU");
}

module native_preferences_checks;
import gpu @public;
fn void run()=>gpu::preferences_renderer_checks();

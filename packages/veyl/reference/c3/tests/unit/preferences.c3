module preferences_checks;
import gpui @public,gpui::globals,gpui::entity,gpui::global_observation,gpui::frame,platform::preferences @public,platform::windowing,std::io,libc;
alias prefs=module platform::preferences;alias policy=module platform::windowing;
uint reads,callbacks;bool fail_read; prefs::Snapshot supplied;
excuse {EXPECTED_READ_ERROR}
fn void check(bool value,String message){if(!value){io::eprintfn("PREFERENCES FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn prefs::Snapshot sample(bool dark=false,bool contrast=false,bool reduced=false)
{return{.appearance=dark?prefs::Appearance.DARK:prefs::Appearance.LIGHT,.high_contrast=contrast,.reduce_motion=reduced,.foreground_rgb=0x111111,.background_rgb=0xeeeeee,.accent_rgb=0x123456,.contrast_foreground_rgb=0xffff00,.contrast_background_rgb=0,.highlight_rgb=0x778899,.highlight_text_rgb=0xffffff,.disabled_text_rgb=0x888888};}
fn prefs::Snapshot? read_snapshot(){reads++;if(fail_read)return EXPECTED_READ_ERROR~;return supplied;}
struct Watch {uint count;}
fn void? observed(entity::Context{Watch} target){Watch value=target.read()!;value.count++;target.set(value)!;}
fn void? frame(frame::View{uint} value,gpui::App* app,gpui::FrameTick tick){callbacks++;check(tick.reduce_motion,"Frame tick copies the effective opted-in motion preference");}
fn void run() @noinline
{
    prefs::SnapshotReadFn prior=prefs::snapshot_reader;defer prefs::snapshot_reader=prior;prefs::snapshot_reader=&read_snapshot;reads=callbacks=0;fail_read=false;supplied=sample();
    gpui::App app;app.init()!!;gpui::FrameScheduler scheduler=app.frame_scheduler()!!;
    check(scheduler.motion_policy()!!==prefs::FollowPolicy.MANUAL&&!scheduler.reduce_motion()!!&&!reads,"Default policy is manual and never reads native preferences");
    entity::Store{Watch} targets;targets.init(&app)!!;entity::Entity{Watch} target=targets.new({})!!;
    gpui::Subscription subscription=global_observation::observe{prefs::Snapshot,Watch}(&app,target,&observed)!!;(void)app.flush()!!;
    scheduler.set_reduce_motion(true)!!;scheduler.set_motion_policy(prefs::FollowPolicy.FOLLOW_SYSTEM)!!;
    check(!scheduler.reduce_motion()!!&&scheduler.motion_policy()!!==prefs::FollowPolicy.FOLLOW_SYSTEM&&reads==1&&app.system_preferences()!!.equals(supplied),"Explicit following queries/caches copied snapshot and adopts system motion");
    (void)app.flush()!!;check(target.read(&app)!!.count==1,"Existing typed global observation receives copied preference change at App.flush");
    check(!app.apply_system_preferences(supplied)!!,"Identical snapshots do not enqueue duplicate updates");(void)app.flush()!!;check(target.read(&app)!!.count==1,"Equivalent system reads do not manufacture observer changes");
    scheduler.set_motion_policy(prefs::FollowPolicy.FOLLOW_SYSTEM)!!;check(reads==1,"Already-following policy is idempotent");
    scheduler.set_motion_policy(prefs::FollowPolicy.MANUAL)!!;check(scheduler.reduce_motion()!!,"Manual policy restores the saved explicit preference");
    scheduler.set_motion_policy(prefs::FollowPolicy.FOLLOW_SYSTEM)!!;scheduler.set_reduce_motion(false)!!;
    check(scheduler.motion_policy()!!==prefs::FollowPolicy.MANUAL,"Explicit setter stops following even when the effective value was already equal");
    supplied=sample(true,true,true);(void)app.apply_system_preferences(supplied)!!;check(!scheduler.reduce_motion()!!,"Manual value is not overwritten by system changes");
    fail_read=true;check(@fault_is(scheduler.set_motion_policy(prefs::FollowPolicy.FOLLOW_SYSTEM),EXPECTED_READ_ERROR)&&scheduler.motion_policy()!!==prefs::FollowPolicy.MANUAL&&!scheduler.reduce_motion()!!,"Failed native query preserves current policy/effective motion");fail_read=false;
    uint calls=reads;check(@fault_is(scheduler.set_motion_policy(bitcast(2U,prefs::FollowPolicy)),prefs::INVALID_SNAPSHOT)&&reads==calls,"Unknown policy rejects before any SDK call");
    prefs::Snapshot bad=supplied;bad.accent_rgb=0x1000000;
    check(@fault_is(app.apply_system_preferences(bad),prefs::INVALID_SNAPSHOT)&&app.system_preferences()!!.equals(supplied),"Invalid copied color cannot replace App snapshot");
    scheduler.set_motion_policy(prefs::FollowPolicy.FOLLOW_SYSTEM)!!;
    gpui::FrameHandle request=frame::schedule{uint}(scheduler,7,&frame,0)!!;(void)app.flush()!!;
    check(!callbacks,"Preference updates never directly invoke frame callbacks");(void)app.take_redraw()!!;check(scheduler.presented()!!==1&&callbacks==1,"Successful explicit presentation boundary copies reduced-motion state into tick");request.dispose();
    (void)app.flush()!!;(void)app.take_redraw()!!;check(app.wait_ms()!!==uint::max&&!app.needs_work()!!,"Settled preferences schedule no periodic frame or native polling");
    policy::FrameAppearance manual={.dark=false,.corners=policy::CornerStyle.ROUND,.caption=policy::frame_rgb(0xabcdef),.text=policy::frame_rgb(0x123456),.border=policy::frame_color_none()};
    policy::FrameAppearance effective=prefs::frame_appearance(manual,supplied)!!;
    check(effective.dark&&effective.corners==manual.corners&&effective.caption.mode==policy::FrameColorMode.DEFAULT&&effective.text.mode==policy::FrameColorMode.DEFAULT&&effective.border.mode==policy::FrameColorMode.DEFAULT,"Contrast following defers all native frame colors to system defaults");
    supplied.high_contrast=false;effective=prefs::frame_appearance(manual,supplied)!!;
    check(effective.caption.rgb==manual.caption.rgb&&effective.text.rgb==manual.text.rgb&&effective.border.mode==policy::FrameColorMode.NONE,"Leaving contrast restores saved manual frame colors while still following theme");
    uint thread=app.thread;app.thread++;check(@fault_is(app.refresh_system_preferences(),gpui::WRONG_THREAD),"App owning-thread validation remains active");app.thread=thread;
    subscription.cancel()!!;target.release()!!;targets.close()!!;app.close()!!;
    gpui::App pressure;pressure.init()!!;gpui::FrameScheduler guard=pressure.frame_scheduler()!!;pressure.frames.motion_policy=prefs::FollowPolicy.FOLLOW_SYSTEM;
    pressure.pending_globals_count=gpui::LIMIT;foreach(&item:pressure.pending_globals)*item=uint;
    check(@fault_is(pressure.apply_system_preferences(sample(false,false,true)),gpui::CAPACITY)&&!guard.reduce_motion()!!&&!globals::has{prefs::Snapshot}(&pressure)!!,"Queue admission failure publishes neither snapshot nor changed motion state");
    pressure.pending_globals_count=0;pressure.pending_globals={};pressure.close()!!;
    io::printn("Preferences core passed: explicit manual/follow policies, copied typed globals/observers, effective frame ticks, HC color restore, idempotence, admission/invalid/thread guards and idle cleanup");
}

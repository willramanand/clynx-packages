module preferences_host_checks;
import gpui @public,gpui::desktop @public,gpui::entity,gpui::frame,ui::windows @public,ui::view,ui::views;
import platform::desktop @public,platform::preferences @public,platform::windowing,input,desktop_checks @public,preferences_checks,std::io;
alias host=module gpui::desktop;alias prefs=module platform::preferences;alias wc=module platform::windowing;alias windows=module ui::windows;alias fake=module desktop_checks;alias checks=module preferences_checks;
struct Fixture {gpui::App app;entity::Store{fake::Model} store;ui::views::Registry views;host::Host desktop;fake::Trace trace;windows::AnyWindowHandle window;host::RoutedBatch batch;wc::FrameAppearanceStatus frame;uint reads,sets,delivered;bool fail_read,fail_frame;}
Fixture* current;
prefs::Snapshot supplied;
excuse {EXPECTED_READ_ERROR,EXPECTED_FRAME_ERROR}
fn prefs::Snapshot? read_snapshot()
{
    current.reads++;
    if(current.desktop.state.busy)checks::check(checks::@fault_is(current.desktop.close(),host::HOST_BUSY),"Snapshot read cannot reenter Host ownership");
    if(windows::access(current.window)!!.desktop_busy)checks::check(checks::@fault_is(current.window.remove(),windows::WINDOW_BUSY),"Targeted frame preference read pins target authority under busy guard");
    if(current.fail_read)return EXPECTED_READ_ERROR~;return supplied;
}
fn wc::FrameAccepted? set_frame(void* user,void* native,wc::FrameAppearance value)
{
    checks::check(checks::@fault_is(current.desktop.close(),host::HOST_BUSY)&&checks::@fault_is(current.window.remove(),windows::WINDOW_BUSY),"Existing frame callback retains strict Host/window guards");
    if(current.fail_frame)return EXPECTED_FRAME_ERROR~;current.sets++;wc::FrameAccepted accepted={.dark=true,.caption=true};current.frame={value,accepted,true};return accepted;
}
fn wc::FrameAppearanceStatus? query_frame(void* user,void* native)=>current.frame;
fn void? after_present(frame::View{uint} value,gpui::App* app,gpui::FrameTick tick)
{checks::check(tick.reduce_motion,"Successful presentation tick sees refreshed effective system motion");current.delivered++;}
fn void marker(Fixture* f,bool key=false)
{
    f.trace.terminals[0].events[0]={.kind=input::Kind.PREFERENCES_CHANGED};f.trace.terminals[0].count=1;
    if(key){f.trace.terminals[0].events[1]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={7,1}};f.trace.terminals[0].count=2;}
    checks::check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT,"Preference marker uses ordinary captured native input route");
}
fn void run() @noinline
{
    Fixture* f=mem::new(Fixture);current=f;defer mem::free(f);prefs::SnapshotReadFn previous=prefs::snapshot_reader;defer prefs::snapshot_reader=previous;prefs::snapshot_reader=&read_snapshot;supplied=checks::sample();
    f.app.init()!!;f.store.init(&f.app)!!;f.views.init(&f.app)!!;entity::Entity{fake::Model} model=f.store.new({12})!!;
    ui::view::View{fake::Model} typed=ui::view::adopt{fake::Model}(&f.app,&model,&fake::render)!!;ui::views::AnyView erased=ui::view::erase{fake::Model}(&f.views,&typed)!!;
    f.trace.host=&f.desktop;host::init_driver(&f.desktop,&f.app,fake::ops(&f.trace),{.frame_set=&set_frame,.frame_query=&query_frame})!!;
    f.window=f.desktop.open(&erased,"Preference fake",100,80)!!;f.trace.current=f.window;(void)f.desktop.draw()!!;
    checks::check(!f.reads&&f.desktop.frame_preferences(f.window)!!.policy==prefs::FollowPolicy.MANUAL,"Default Host/manual frame does not query SDK preferences");
    wc::FrameAppearance manual={.dark=true,.corners=wc::CornerStyle.ROUND,.border=wc::frame_rgb(0x112233),.caption=wc::frame_rgb(0x445566),.text=wc::frame_rgb(0xaabbcc)};
    (void)f.desktop.set_frame_appearance(f.window,manual)!!;
    prefs::FramePreferenceStatus status=f.desktop.follow_frame_appearance(f.window,prefs::FollowPolicy.FOLLOW_SYSTEM)!!;
    checks::check(status.policy==prefs::FollowPolicy.FOLLOW_SYSTEM&&!status.applied.requested.dark&&status.applied.requested.caption.rgb==manual.caption.rgb&&status.manual.dark,"Opt-in follows source light theme while saving manual base");
    uint reads=f.reads;supplied=checks::sample(true,true,true);marker(f,true);
    checks::check(f.reads==reads&&f.batch.input.storage[1].key_ticket.present(),"Poll marks dirty only; it cannot query away or discard a captured key ticket");
    f.fail_read=true;checks::check(checks::@fault_is(f.desktop.draw(),EXPECTED_READ_ERROR)&&f.desktop.state.preferences_dirty&&f.app.dirty,"Query fault preserves dirty retry without any input poll");f.fail_read=false;
    uint polls=f.trace.terminals[0].polls;f.fail_frame=true;
    checks::check(checks::@fault_is(f.desktop.draw(),EXPECTED_FRAME_ERROR)&&f.desktop.state.preferences_dirty&&f.trace.terminals[0].polls==polls,"Frame failure retains preference retry and original captured input");f.fail_frame=false;
    (void)f.desktop.draw()!!;status=f.desktop.frame_preferences(f.window)!!;
    checks::check(status.snapshot.high_contrast&&status.applied.requested.dark&&status.applied.requested.border.mode==wc::FrameColorMode.DEFAULT&&status.applied.requested.caption.mode==wc::FrameColorMode.DEFAULT&&status.applied.requested.text.mode==wc::FrameColorMode.DEFAULT&&status.applied.accepted.dark&&!status.applied.accepted.border,"Contrast follows system defaults while partial DWM acceptance stays copied and explicit");
    checks::check(f.batch.input.storage[1].key_ticket.sequence==1&&f.trace.terminals[0].polls==polls,"Successful refresh preserves already published batch/ticket ownership");f.desktop.key_decision(f.window,{7,1},true)!!;
    supplied.high_contrast=false;f.desktop.apply_system_preferences(supplied)!!;status=f.desktop.frame_preferences(f.window)!!;
    checks::check(status.applied.requested.caption.rgb==manual.caption.rgb&&status.applied.requested.text.rgb==manual.text.rgb&&status.applied.requested.dark,"Contrast exit restores saved colors and continues source dark following");
    (void)f.desktop.follow_frame_appearance(f.window,prefs::FollowPolicy.MANUAL)!!;checks::check(f.frame.requested.dark&&f.frame.requested.caption.rgb==manual.caption.rgb,"Manual mode restores the entire saved native frame request");
    (void)f.desktop.follow_frame_appearance(f.window,prefs::FollowPolicy.FOLLOW_SYSTEM)!!;
    wc::FrameAppearance replacement={.dark=false,.text=wc::frame_rgb(0x010203)};(void)f.desktop.set_frame_appearance(f.window,replacement)!!;
    checks::check(f.desktop.frame_preferences(f.window)!!.policy==prefs::FollowPolicy.MANUAL,"Explicit manual frame setter stops following");uint sets=f.sets;
    supplied=checks::sample(false,false,false);marker(f);(void)f.desktop.draw()!!;
    checks::check(f.sets==sets&&f.frame.requested.text.rgb==replacement.text.rgb,"Later system notifications cannot overwrite manual frame colors");
    gpui::FrameScheduler scheduler=f.app.frame_scheduler()!!;scheduler.set_motion_policy(prefs::FollowPolicy.FOLLOW_SYSTEM)!!;
    gpui::FrameHandle request=frame::schedule{uint}(scheduler,1,&after_present,0)!!;(void)f.app.flush()!!;
    supplied.reduce_motion=true;marker(f);f.trace.terminals[0].skip_draw=true;(void)f.desktop.draw()!!;
    checks::check(scheduler.reduce_motion()!!&&!f.delivered,"Preference refresh updates motion state but a false present cannot deliver frame callbacks");
    f.trace.terminals[0].skip_draw=false;(void)f.desktop.draw()!!;checks::check(f.delivered==1,"Actual successful driver presentation delivers the refreshed motion tick");request.dispose();
    (void)f.app.flush()!!;(void)f.desktop.draw()!!;reads=f.reads;checks::check(!f.desktop.draw()!!&&f.reads==reads&&f.app.wait_ms()!!==uint::max,"Idle Host has no periodic native preference reads or frame demand");
    f.desktop.close()!!;f.views.close()!!;f.store.close()!!;f.app.close()!!;checks::check(f.trace.opened==f.trace.closed,"Preference bindings retain no native/COM/window owner after Host cleanup");current=null;
    io::printn("Preferences Host passed: explicit follow/manual/HC restore, no poll queries or lost tickets, query/frame failure retry, success-only motion callbacks and idle teardown");
}

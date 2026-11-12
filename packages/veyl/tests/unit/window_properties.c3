// Actual retained Window scopes and copied property effects; no OS windows.
module window_property_checks;
import gpui @public,gpui::entity @public,gpui::window_property_observation,gpui::lifecycle_values;
import ui::windows @public,window_observation_checks @public,platform::displays,ownership,std::io,libc;
import gpui::desktop @public,desktop_checks @public,platform::desktop,platform::windowing,platform::preferences @public,ui::views,ui::view,input;
alias windows=module ui::windows;alias fakes=module window_observation_checks;alias entity=module gpui::entity;
struct Trace {uint count,drops,clones,owners;uint[256] tags;windows::WindowPropertyChange[16] changes;bool fail,cancel,remove,check_current,current_checked;}
struct Payload {Trace* trace;uint tag;}
alias Capture=lifecycle_values::View{Payload};
Capture escaped;gpui::Subscription current;
excuse {EXPECTED_PROPERTY_FAULT}
fn void check(bool value,String message){if(!value){io::eprintfn("WINDOW PROPERTY V241 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn windows::WindowDisplay display(uint marker=0)
{
    windows::WindowDisplay result={.present=true,.awareness=platform::displays::DpiAwareness.PER_MONITOR};
    result.info={.bounds={0,0,1920,1080},.work_area={0,0,1920,1040},.name_length=2,.preferred_scale_percent=100,.primary=true,.refresh_interval_known=true,.refresh_interval_ns=16666667};
    result.info.name_storage[0]='D';result.info.name_storage[1]=(char)('0'+marker);return result;
}
fn void? changed(Capture capture,windows::WindowPropertyChange change,entity::Context{fakes::TargetState} target,windows::Context window)
{
    Payload value=capture.read()!;uint index=value.trace.count++;
    value.trace.tags[index]=value.tag;if(index<16)value.trace.changes[index]=change;escaped=capture;
    fakes::TargetState model=target.read()!;model.window=window.info()!.id;model.last=(uint)change.kind;target.set(model)!;
    check(change.state.valid() && change.serial,"Copied property callback carries independently valid state and serial");
    check(@fault_is(target.app()!.flush(),gpui::REENTRANT_FLUSH),"Property callbacks remain inside checked App flush");
    if(value.trace.cancel){current.cancel()!;check(capture.read()!.tag==value.tag,"Self cancellation keeps adopted capture until callback exits");}
    if(value.trace.check_current && change.kind==windows::WindowPropertyKind.VISIBILITY)
    {
        check(change.state.visibility==windows::WindowVisibility.HIDDEN && window.window_visibility()! ==windows::WindowVisibility.VISIBLE &&
            windows::access(window.handle)!.properties.value.visibility==windows::WindowVisibility.HIDDEN,
            "Fresh current getter may differ from immutable copied notice without overwriting observer publication baseline");value.trace.current_checked=true;
    }
    if(value.trace.remove)window.remove_window()!;
    if(value.trace.fail)return EXPECTED_PROPERTY_FAULT~;
}
fn gpui::Subscription watch(fakes::Fixture* f,Trace* trace,windows::WindowPropertyKind kind,uint tag)
{
    switch(kind)
    {
        case VISIBILITY:return window_property_observation::observe_visibility{fakes::TargetState,Payload}(&f.app,f.target,f.origin,{trace,tag},&changed)!!;
        case APPEARANCE:return window_property_observation::observe_appearance{fakes::TargetState,Payload}(&f.app,f.target,f.origin,{trace,tag},&changed)!!;
        case DISPLAY:return window_property_observation::observe_display{fakes::TargetState,Payload}(&f.app,f.target,f.origin,{trace,tag},&changed)!!;
        case BUTTON_LAYOUT:return window_property_observation::observe_button_layout{fakes::TargetState,Payload}(&f.app,f.target,f.origin,{trace,tag},&changed)!!;
    }
}
fn void copied_and_queued()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);f.init();Trace* trace=mem::new(Trace);defer mem::free(trace);
    check((uint)windows::WindowAppearance.LIGHT==0 && (uint)windows::WindowAppearance.VIBRANT_LIGHT==1 &&
        (uint)windows::WindowAppearance.DARK==2 && (uint)windows::WindowAppearance.VIBRANT_DARK==3,"Pinned appearance enum ordering stays independent of Windows light/dark classifier");
    check(@fault_is(f.a.window_visibility(),windows::PROPERTY_UNAVAILABLE) && !f.a.window_properties()!!.visibility_known,"Detached portable Window has explicit unknown presentation state");
    f.a.visibility_changed(windows::WindowVisibility.VISIBLE)!!;
    gpui::Subscription[4] tokens;for(uint i=0;i<4;i++)tokens[i]=watch(f,trace,(windows::WindowPropertyKind)i,i+1);
    check(tokens[0].status()!!.phase==gpui::SubscriptionPhase.ACTIVE && !f.app.effect_count,"Property subscription is immediately active without synthetic initial event");
    f.a.visibility_changed(windows::WindowVisibility.HIDDEN)!!;f.a.appearance_changed(windows::WindowAppearance.DARK)!!;
    windows::WindowDisplay original=display();f.a.display_changed(original)!!;original.info.name_storage[0]='X';f.a.button_layout_changed()!!;
    f.a.appearance_changed(windows::WindowAppearance.DARK)!!;f.a.display_changed(display())!!;
    gpui::Subscription late=watch(f,trace,windows::WindowPropertyKind.VISIBILITY,8);
    check(!trace.count && f.app.window_lifecycle.property_packets==4 && f.a.window_visibility()!!==windows::WindowVisibility.HIDDEN &&
        f.a.window_display()!!.info.name_storage[0]=='D',"Copied current property state publishes before callbacks and duplicate values do not queue");
    check(f.app.flush()!!==4 && trace.count==4 && trace.tags[0]==1 && trace.tags[1]==2 && trace.tags[2]==3 && trace.tags[3]==4 &&
        !f.app.window_lifecycle.property_packets && f.target.read(&f.app)!!.window.equals(f.a.id),"Ordered fixed-window delivery excludes later registrations and drops every packet");
    check(@fault_is(escaped.read(),gpui::STALE_CONTEXT),"Copied typed capture view expires after callback");
    (void)f.app.flush()!!;
    f.a.visibility_changed(windows::WindowVisibility.VISIBLE)!!;f.a.visibility_changed(windows::WindowVisibility.HIDDEN)!!;
    check(!f.app.effect_count && !f.app.window_lifecycle.property_packets && !f.app.flush()!! && trace.count==4,"Visibility bursts returning to baseline coalesce to no source presentation change");
    f.a.visibility_changed(windows::WindowVisibility.VISIBLE)!!;check(f.app.flush()!!==2 && trace.count==6,"Later visibility change includes both now-active registrations");
    windows::WindowDisplay rate=display();rate.info.refresh_interval_ns=8333333;f.a.display_changed(rate)!!;
    check(f.app.flush()!!==1 && trace.count==7 && trace.changes[6].state.display.info.refresh_interval_ns==8333333,
        "Same display identity with a changed optional refresh interval delivers its new value");
    (void)f.app.flush()!!;windows::WindowDisplay malformed=display();malformed.info.name_storage[0]=0xff;
    check(@fault_is(f.a.display_changed(malformed),windows::INVALID_WINDOW_PROPERTY) && f.a.window_display()!!.info.name_storage[0]=='D' && !f.app.window_lifecycle.property_packets,
        "Malformed copied UTF8 descriptor rejects before state or packet publication");
    check(@fault_is(f.a.appearance_changed(bitcast((uint)4,windows::WindowAppearance)),windows::INVALID_WINDOW_PROPERTY) &&
        @fault_is(f.a.visibility_changed(bitcast((uint)2,windows::WindowVisibility)),windows::INVALID_WINDOW_PROPERTY),"Unknown copied property enums reject before mutation");
    uint thread=f.app.thread;f.app.thread++;
    check(@fault_is(f.a.window_visibility(),gpui::WRONG_THREAD) && @fault_is(f.a.button_layout_changed(),gpui::WRONG_THREAD),"Copied queries and explicit notifications preserve optimized main-thread ownership");f.app.thread=thread;
    windows::Registry* moved=mem::new(windows::Registry);*moved=f.windows;windows::AnyWindowHandle copied=f.a;copied.registry=moved;
    check(@fault_is(copied.window_display(),windows::REGISTRY_MOVED),"Address-moved registry cannot reach retained property sidecar");mem::free(moved);
    f.close();mem::free(f);
}
fn void faults_capacity_and_retirement()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);f.init();Trace* trace=mem::new(Trace);defer mem::free(trace);
    gpui::Subscription first=watch(f,trace,windows::WindowPropertyKind.APPEARANCE,1);
    gpui::Subscription second=watch(f,trace,windows::WindowPropertyKind.APPEARANCE,2);
    trace.fail=true;f.a.appearance_changed(windows::WindowAppearance.DARK)!!;
    check(@fault_is(f.app.flush(),EXPECTED_PROPERTY_FAULT) && trace.count==2 && !f.app.window_lifecycle.property_packets && !f.app.flushing && !f.app.active_scopes &&
        f.a.window_appearance()!!==windows::WindowAppearance.DARK,"Callback faults preserve committed state, continue listeners and drop the whole batch once");
    trace.fail=false;(void)f.app.flush()!!;
    for(uint i=0;i<64;i++)f.a.appearance_changed((i&1)?windows::WindowAppearance.DARK:windows::WindowAppearance.LIGHT)!!;
    check(@fault_is(f.a.appearance_changed(windows::WindowAppearance.LIGHT),gpui::CAPACITY) && f.app.window_lifecycle.property_packets==64 &&
        f.a.window_appearance()!!==windows::WindowAppearance.DARK,"Later queue exhaustion rejects before changing copied property state");
    f.app.discard_window_notices()!!;check(!f.app.window_lifecycle.property_packets && !f.app.effect_count,"Explicit discard releases every queued heap packet");
    ulong serial=f.app.window_lifecycle.serial;f.app.window_lifecycle.serial=ulong::max;
    check(@fault_is(f.a.appearance_changed(windows::WindowAppearance.LIGHT),gpui::GENERATION_EXHAUSTED) && f.a.window_appearance()!!==windows::WindowAppearance.DARK,"Serial exhaustion preserves old copied properties");f.app.window_lifecycle.serial=serial;
    f.a.appearance_changed(windows::WindowAppearance.LIGHT)!!;first.cancel()!!;second.cancel()!!;
    check(!f.app.flush()!! && !f.app.window_lifecycle.property_packets,"Cancelled delivery still drops pending packet exactly once");
    first=watch(f,trace,windows::WindowPropertyKind.DISPLAY,3);f.a.display_changed(display())!!;f.a.remove()!!;
    check(first.status()!!.phase==gpui::SubscriptionPhase.CANCELLED && !f.app.window_lifecycle.property_packets && !f.app.effect_count &&
        @fault_is(f.a.window_display(),windows::STALE_WINDOW),"Retirement cancels fixed subscriptions and immediately drops queued property sidecars");
    f.close();mem::free(f);
}
struct OwnedCapture {Trace* trace;bool live;}
alias OwnedView=lifecycle_values::View{OwnedCapture};
OwnedView escaped_owned;
fn void OwnedCapture.dispose(&self){if(self.live){self.trace.drops++;self.trace.owners--;*self={};}}
fn OwnedCapture? OwnedCapture.clone(self){if(!self.live)return EXPECTED_PROPERTY_FAULT~;self.trace.clones++;self.trace.owners++;return self;}
fn void? owned_changed(OwnedView capture,windows::WindowPropertyChange change,entity::Context{fakes::TargetState} target,windows::Context window)
{OwnedCapture clone=capture.clone_owned()!;clone.trace.count++;escaped_owned=capture;clone.dispose();}
fn void captures_and_callback_retirement()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);f.init();Trace* trace=mem::new(Trace);defer mem::free(trace);
    trace.owners=1;OwnedCapture source={trace,true};ulong order=f.app.observer_order;f.app.observer_order=ulong::max;
    check(@fault_is(window_property_observation::adopt_appearance{fakes::TargetState,OwnedCapture}(&f.app,f.target,f.origin,&source,&owned_changed),gpui::GENERATION_EXHAUSTED) &&
        source.live && trace.owners==1 && !trace.drops,"Failed adopted capture admission preserves caller ownership");f.app.observer_order=order;
    gpui::App* foreign=mem::new(gpui::App);foreign.init()!!;entity::Store{fakes::TargetState}* foreign_store=mem::new(entity::Store{fakes::TargetState});foreign_store.init(foreign)!!;
    entity::Entity{fakes::TargetState} foreign_target=foreign_store.new((fakes::TargetState){})!!;
    check(@fault_is(window_property_observation::adopt_appearance{fakes::TargetState,OwnedCapture}(&f.app,foreign_target,f.origin,&source,&owned_changed),gpui::WRONG_APP) &&
        source.live && trace.owners==1,"Foreign-App target admission leaves owned capture untouched");
    foreign_target.release()!!;foreign_store.close()!!;mem::free(foreign_store);foreign.close()!!;mem::free(foreign);
    gpui::Subscription first=window_property_observation::adopt_appearance{fakes::TargetState,OwnedCapture}(&f.app,f.target,f.origin,&source,&owned_changed)!!;
    check(!source.live && trace.owners==1,"Successful typed property capture adopts and clears caller source explicitly");
    OwnedCapture keeper={trace,true};trace.owners++;
    gpui::Subscription second=window_property_observation::clone_appearance{fakes::TargetState,OwnedCapture}(&f.app,f.target,f.origin,keeper,&owned_changed)!!;
    f.a.appearance_changed(windows::WindowAppearance.DARK)!!;check(f.app.flush()!!==2 && trace.count==2,"Cloned/adopted resources deliver through actual weak typed update scopes");
    first.cancel()!!;second.cancel()!!;keeper.dispose();
    check(!trace.owners && trace.clones==3 && trace.drops==5 && @fault_is(escaped_owned.clone_owned(),gpui::STALE_CONTEXT),"Owned capture/callback clones drop exactly once and copied views expire");
    trace.count=0;trace.cancel=true;current=watch(f,trace,windows::WindowPropertyKind.APPEARANCE,9);
    gpui::Subscription cancelled=current;
    f.a.appearance_changed(windows::WindowAppearance.LIGHT)!!;check(f.app.flush()!!==1 && !current.app && cancelled.status()!!.phase==gpui::SubscriptionPhase.CANCELLED && !f.app.window_lifecycle.property_packets,
        "Self cancellation safely releases capture after delivery and packet after batch");
    trace.cancel=false;trace.remove=true;trace.count=0;
    first=watch(f,trace,windows::WindowPropertyKind.APPEARANCE,1);second=watch(f,trace,windows::WindowPropertyKind.APPEARANCE,2);
    f.a.appearance_changed(windows::WindowAppearance.DARK)!!;
    check(f.app.flush()!!==1 && trace.count==1 && !f.app.window_lifecycle.property_packets && @fault_is(f.a.window_appearance(),windows::STALE_WINDOW) &&
        second.status()!!.phase==gpui::SubscriptionPhase.CANCELLED,"Callback retirement skips later fixed-window listeners without freeing in-flight copied payload early");
    f.close();mem::free(f);
}
alias desktop=module gpui::desktop;alias fake_driver=module desktop_checks;
alias controls=module platform::windowing;alias preferences=module platform::preferences;alias displays=module platform::displays;
struct HostFixture
{
    gpui::App app;entity::Store{fake_driver::Model} roots;entity::Store{fakes::TargetState} targets;
    entity::Entity{fakes::TargetState} target;ui::views::Registry views;desktop::Host host;fake_driver::Trace driver;
    windows::AnyWindowHandle window;desktop::RoutedBatch batch;Trace trace;
    uint queries,display_reads,preference_reads,display_index;bool visible,minimized,dark,fail_display,fail_query,reenter;
}
HostFixture* host_fixture;
fn controls::State? native_query(void* user,void* target)
{
    HostFixture* f=host_fixture;f.queries++;if(f.fail_query)return EXPECTED_PROPERTY_FAULT~;
    fake_driver::Terminal* terminal=target;
    if(f.reenter)
    {check(@fault_is(f.window.remove(),windows::WINDOW_BUSY) && @fault_is(f.host.close(),desktop::HOST_BUSY),"Native readonly source cannot retire checked Window/Host during property read");}
    controls::State value={.bounds={0,0,terminal.width,terminal.height},.restore_bounds={0,0,terminal.width,terminal.height},.dpi=96,.scale=1,
        .awareness=controls::DpiAwareness.PER_MONITOR_V2,.visible=f.visible,.minimized=f.minimized,.display_length=2};
    value.display_storage[0]='D';value.display_storage[1]=(char)('0'+f.display_index);return value;
}
fn preferences::Snapshot? native_preferences()
{HostFixture* f=host_fixture;f.preference_reads++;return {.appearance=f.dark?preferences::Appearance.DARK:preferences::Appearance.LIGHT};}
fn void? native_displays(displays::Snapshot* output)
{
    HostFixture* f=host_fixture;f.display_reads++;if(f.fail_display)return EXPECTED_PROPERTY_FAULT~;
    displays::Snapshot value={.identity=27,.awareness=displays::DpiAwareness.PER_MONITOR,.length=2};
    value.entries[0]=display().info;value.entries[1]=display(1).info;value.entries[1].primary=false;value.entries[1].bounds.x=1920;value.entries[1].work_area.x=1920;
    value.entries[1].refresh_interval_ns=6944444;*output=value;
}
fn void HostFixture.init(&self)
{
    host_fixture=self;self.visible=true;self.app.init()!!;self.roots.init(&self.app)!!;self.targets.init(&self.app)!!;
    self.target=self.targets.new((fakes::TargetState){})!!;self.views.init(&self.app)!!;
    entity::Entity{fake_driver::Model} model=self.roots.new({12})!!;
    ui::view::View{fake_driver::Model} typed=ui::view::adopt{fake_driver::Model}(&self.app,&model,&fake_driver::render)!!;
    ui::views::AnyView root=ui::view::erase{fake_driver::Model}(&self.views,&typed)!!;
    self.driver.host=&self.host;desktop::init_driver(&self.host,&self.app,fake_driver::ops(&self.driver),{.query=&native_query})!!;
    self.window=self.host.open(&root,"Property fake",100,80)!!;
    check(self.host.next(&self.batch,false)!!==desktop::Step.INPUT && self.host.draw()!!==1 && !self.display_reads && !self.preference_reads,
        "Uninterested Host preserves legacy flow without new preference/display queries");
}
fn void HostFixture.close(&self)
{self.app.cancel_subscriptions()!!;self.host.close()!!;self.views.close()!!;self.target.release()!!;self.targets.close()!!;self.roots.close()!!;self.app.close()!!;host_fixture=null;}
fn void held_native_properties()
{
    HostFixture* f=mem::new(HostFixture);defer mem::free(f);
    preferences::SnapshotReadFn saved_preferences=preferences::snapshot_reader;preferences::snapshot_reader=&native_preferences;defer preferences::snapshot_reader=saved_preferences;
    desktop::CaptureDisplays saved_displays=desktop::property_displays_reader;desktop::property_displays_reader=&native_displays;defer desktop::property_displays_reader=saved_displays;
    f.init();windows::VisualOrigin origin=windows::visual_origin(&f.app,f.window)!!;
    gpui::Subscription visible=window_property_observation::observe_visibility{fakes::TargetState,Payload}(&f.app,f.target,origin,{&f.trace,1},&changed)!!;
    gpui::Subscription appearance=window_property_observation::observe_appearance{fakes::TargetState,Payload}(&f.app,f.target,origin,{&f.trace,2},&changed)!!;
    gpui::Subscription screen=window_property_observation::observe_display{fakes::TargetState,Payload}(&f.app,f.target,origin,{&f.trace,3},&changed)!!;
    gpui::Subscription buttons=window_property_observation::observe_button_layout{fakes::TargetState,Payload}(&f.app,f.target,origin,{&f.trace,4},&changed)!!;
    check(!f.trace.count && !f.app.effect_count && f.display_reads==1 && f.preference_reads==1 && windows::access(f.window)!!.frame_preferences.policy==preferences::FollowPolicy.MANUAL,
        "Explicit interests baseline without callback or changing manual native frame policy");
    fake_driver::Terminal* terminal=&f.driver.terminals[0];f.minimized=true;f.display_index=1;f.dark=true;f.fail_display=true;
    terminal.events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={1,50}};terminal.events[1]={.kind=input::Kind.PREFERENCES_CHANGED};terminal.count=2;terminal.dirty=true;
    uint polls=terminal.polls;f.batch.window={};
    check(@fault_is(f.host.next(&f.batch,false),EXPECTED_PROPERTY_FAULT) && f.host.state.pending_poll && f.host.state.pending_dpi_valid &&
        terminal.pending.present() && !windows::access(f.window)!!.desktop.pending.present() && !f.batch.window.registry && !f.app.window_lifecycle.property_packets,
        "Later display read failure preserves raw native batch/ticket and old observer publication without publishing output");
    f.fail_display=false;f.minimized=false;f.display_index=0;
    check(f.window.window_visibility()!!==windows::WindowVisibility.VISIBLE && f.window.window_display()!!.info.name_storage[1]=='0' &&
        f.window.window_appearance()!!==windows::WindowAppearance.DARK && windows::access(f.window)!!.properties.value.appearance==windows::WindowAppearance.LIGHT,
        "Fresh explicit queries do not overwrite failed held-batch publication baseline");
    controls::State current_native=f.host.window_state(f.window)!!;
    check(!current_native.minimized && windows::access(f.window)!!.properties.held_sample.minimized && !f.app.window_lifecycle.property_packets,
        "Explicit native State query cannot replace held final-state sample or publish property effects early");
    for(uint i=0;i<62;i++)f.window.appearance_changed((i&1)?windows::WindowAppearance.LIGHT:windows::WindowAppearance.DARK)!!;
    uint before_capacity_queries=f.queries;
    check(@fault_is(f.host.next(&f.batch,false),gpui::CAPACITY) && f.queries==before_capacity_queries && terminal.polls==polls+1 &&
        f.host.state.pending_poll && f.app.window_lifecycle.property_packets==62 && !windows::access(f.window)!!.desktop.pending.present() &&
        windows::access(f.window)!!.properties.value.visibility==windows::WindowVisibility.VISIBLE && windows::access(f.window)!!.properties.value.display.info.name_storage[1]=='0' &&
        windows::access(f.window)!!.properties.value.appearance==windows::WindowAppearance.LIGHT,
        "Three-property late queue failure cannot partially publish state/notices or lose held input/key authority");
    f.app.discard_window_notices()!!;
    uint queries=f.queries;f.trace.check_current=true;
    check(f.host.next(&f.batch,false)!!==desktop::Step.INPUT && terminal.polls==polls+1 && f.queries==queries && f.batch.input.size.width==0 &&
        f.batch.input.storage[0].key_ticket.sequence==50 && windows::access(f.window)!!.desktop.pending.sequence==50,
        "Retry publishes exact held minimized geometry and key once without another native poll/query");
    check(f.app.flush()!!==3 && f.trace.count==3 && f.trace.current_checked && f.trace.changes[2].state.display.info.name_storage[1]=='1' &&
        f.trace.changes[2].state.display.info.refresh_interval_ns==6944444 && !f.app.window_lifecycle.property_packets,
        "Held presentation/display plus current appearance publish before source-ordered observers; Windows invents no button-layout signal");
    f.host.key_decision(f.window,{1,50},false)!!;(void)f.host.draw()!!;
    check(@fault_is(f.app.system_preferences(),gpui::MISSING_GLOBAL) && windows::access(f.window)!!.frame_preferences.policy==preferences::FollowPolicy.MANUAL && !windows::access(f.window)!!.frame_preferences.known,
        "Appearance-only native preference marker does not create a permanent App consumer or alter manual frame binding");
    visible.cancel()!!;appearance.cancel()!!;screen.cancel()!!;buttons.cancel()!!;(void)f.app.flush()!!;
    uint display_reads=f.display_reads;uint preference_reads=f.preference_reads;
    (void)f.host.next(&f.batch,false)!!;(void)f.host.draw()!!;
    check(f.display_reads==display_reads && f.preference_reads==preference_reads,"Unsubscribe restores no unsolicited readonly property reads");
    f.reenter=true;check(f.window.window_visibility()!!==windows::WindowVisibility.VISIBLE,"Explicit source sample uses checked Window/Host lifetime guards");f.reenter=false;
    f.fail_query=true;check(@fault_is(f.window.window_visibility(),EXPECTED_PROPERTY_FAULT) && !windows::access(f.window)!!.properties.reading && !windows::access(f.window)!!.desktop_busy && !f.host.state.busy,
        "Query faults unwind property, Window and Host guards");f.fail_query=false;
    windows::AnyWindowHandle closed=f.window;f.close();
    check(@fault_is(closed.window_visibility(),windows::REGISTRY_CLOSED),"Closed Host tombstone rejects before freed source reader/target access");
}
fn void run(){copied_and_queued();faults_capacity_and_retirement();captures_and_callback_retirement();held_native_properties();io::printn("Window property V241 portable checks passed");}

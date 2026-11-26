module pending_observation_checks;
import gpui @public,gpui::entity @public,gpui::window_pending_observation,gpui::window_lifecycle_observation,gpui::lifecycle_values;
import ui,ui::windows @public,ui::elements @public,ui::elements::timeout,input,input::bindings;
import window_observation_checks @public,tree_chord_checks,ownership,std::io,libc;
alias fakes=module window_observation_checks;alias windows=module ui::windows;alias el=module ui::elements;alias b=module input::bindings;
struct Trace {uint count,drops,clones,owners,bounds;uint[128] tags;windows::PendingInputChange[128] changes;bool fail,cancel,remove;}
struct Payload {Trace* trace;uint tag;}
struct Owned {Trace* trace;bool live;}
alias View=lifecycle_values::View{Payload};
View escaped;gpui::Subscription current;ulong now;
excuse {EXPECTED_PENDING_FAULT,EXPECTED_CLONE_FAULT}
fn ulong ticks()=>now;
fn void check(bool value,String message){if(!value){io::eprintfn("PENDING OBSERVATION FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Owned.dispose(&self){if(self.live){self.trace.drops++;self.trace.owners--;*self={};}}
fn Owned? Owned.clone(self){if(self.trace.fail)return EXPECTED_CLONE_FAULT~;self.trace.clones++;self.trace.owners++;return self;}
fn fakes::Fixture* fixture()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);f.init();f.app.clock=&ticks;now=0;
    tree_chord_checks::build(&windows::access(f.a)!!.tree);tree_chord_checks::build(&windows::access(f.b)!!.tree);return f;
}
fn void? changed(View capture,windows::PendingInputChange change,entity::Context{fakes::TargetState} model,windows::Context window)
{
    Payload value=capture.read()!;uint index=value.trace.count++;value.trace.tags[index]=value.tag;value.trace.changes[index]=change;escaped=capture;
    check(change.serial && change.value.valid() && window.info()!.id.equals(window.handle.id),"Callback receives copied valid snapshot and real Window context");
    fakes::TargetState state=model.read()!;state.last=change.value.count;state.window=window.info()!.id;model.set(state)!;
    check(@fault_is(model.app()!.flush(),gpui::REENTRANT_FLUSH),"Delivery forbids recursive flush");
    if(value.trace.cancel){current.cancel()!;check(capture.read()!.tag==value.tag,"Self cancellation retains capture until callback exits");}
    if(value.trace.remove)window.remove_window()!;
    if(value.trace.fail)return EXPECTED_PENDING_FAULT~;
}
fn void? owned_changed(lifecycle_values::View{Owned} capture,windows::PendingInputChange change,entity::Context{fakes::TargetState} model,windows::Context window)
{Owned copy=capture.clone_owned()!;copy.trace.count++;copy.dispose();}
fn void? bounds_changed(View capture,windows::LifecycleChange change,entity::Context{fakes::TargetState} model,windows::Context window)
{capture.read()!.trace.bounds++;}
fn gpui::Subscription watch(fakes::Fixture* f,Trace* trace,uint tag=1)
{return window_pending_observation::observe{fakes::TargetState,Payload}(&f.app,f.target,f.origin,{trace,tag},&changed)!!;}
fn b::Keymap* keymap()
{
    b::Keymap* map=mem::new(b::Keymap);b::Stroke[3] keys={{input::Key.K,input::CONTROL},{input::Key.R,input::CONTROL},{input::Key.J,input::CONTROL}};
    (void)map.bind_sequence(keys[..],(ui::Action)1)!!;return map;
}
fn void key(fakes::Fixture* f,b::Keymap* map,input::Key key,ulong time,el::ChordResult* output,input::Kind kind=input::Kind.KEY_DOWN)
{now=time;windows::access(f.a)!!.tree.key_chords(map,{.kind=kind,.key=key,.modifiers=input::CONTROL},now,output)!!;}
fn void copied_and_lifecycle()
{
    fakes::Fixture* f=fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);
    b::Keymap* map=keymap();defer mem::free(map);el::ChordResult* output=mem::new(el::ChordResult);defer mem::free(output);
    current=watch(f,trace);check(current.status()!!.phase==gpui::SubscriptionPhase.ACTIVE && !f.app.effect_count && !f.app.window_lifecycle.pending_reserved,"Registration is active without a fabricated initial notice");
    key(f,map,input::Key.K,0,output);check(output.pending && !trace.count && f.app.window_lifecycle.pending_reserved==1 && f.app.window_lifecycle.pending_packets==1,"Starting a prefix queues copied value and reserves its future cancellation");
    gpui::Subscription late=watch(f,trace,2);
    key(f,map,input::Key.K,1,output,input::Kind.KEY_UP);
    check(f.app.flush()!!==1 && trace.count==1 && trace.tags[0]==1 && trace.changes[0].value.count==1 && trace.changes[0].value.keystrokes[0].key.value()!!=="k","Key-up/countdown do not create changes and registration cutoff excludes late observer");
    check(@fault_is(escaped.read(),gpui::STALE_CONTEXT),"Capture scope expires after callback");(void)f.app.flush()!!;
    key(f,map,input::Key.R,10,output);key(f,map,input::Key.J,20,output);
    check(!f.app.window_lifecycle.pending_reserved && f.app.window_lifecycle.pending_packets==2,"Completion spends preallocated cancellation and preserves separate copied continuation");
    check(f.app.flush()!!==4 && trace.count==5 && trace.changes[1].value.count==2 && !trace.changes[3].value.count && trace.tags[1]==1 && trace.tags[2]==2,"Both registrations see ordered continuation then cancellation snapshots");
    check(trace.changes[0].value.count==1,"Later resolver changes do not overwrite already copied values");(void)f.app.flush()!!;
    key(f,map,input::Key.K,30,output);f.a.activation_changed(false)!!;
    check(f.app.flush()!!==4 && !trace.changes[7].value.count,"Blur emits reserved empty snapshot after pending value");(void)f.app.flush()!!;
    f.a.activation_changed(true)!!;
    current.cancel()!!;late.cancel()!!;check(!f.app.window_lifecycle.pending_reserved,"Last cancellation frees unused reservation");f.close();mem::free(f);
}
fn void pause_and_release()
{
    fakes::Fixture* f=fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);
    b::Keymap* map=keymap();defer mem::free(map);el::ChordResult* output=mem::new(el::ChordResult);defer mem::free(output);
    gpui::Subscription token=watch(f,trace);key(f,map,input::Key.K,0,output);(void)f.app.flush()!!;(void)f.app.flush()!!;
    now=100;(void)timeout::set_paused{fakes::SourceState}(&windows::access(f.a)!!.tree,f.source,true,now)!!;
    now=200;f.source.release()!!;windows::PendingInputSnapshot value;f.a.pending_input(250,&value)!!;
    check(!value.paused && value.remaining_ms==850 && f.app.flush()!!==2 && trace.changes[1].value.paused && trace.changes[1].value.remaining_ms==900 && !trace.changes[2].value.paused && trace.changes[2].value.remaining_ms==850,"Pause and disposal-time resume publish actual captured timing");
    (void)f.app.flush()!!;now=1100;windows::access(f.a)!!.tree.expire_chords(map,now,output)!!;
    check(f.app.flush()!!==1 && !trace.changes[3].value.count && !f.app.window_lifecycle.pending_reserved,"Real expiry publishes reserved cancellation");
    f.close();mem::free(f);
}
fn void capacity_and_serial()
{
    fakes::Fixture* f=fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);
    b::Keymap* map=keymap();defer mem::free(map);el::ChordResult* output=mem::new(el::ChordResult);defer mem::free(output);
    gpui::Subscription token=watch(f,trace);gpui::Subscription bounds=window_lifecycle_observation::observe_bounds{fakes::TargetState,Payload}(&f.app,f.target,f.origin,{trace,4},&bounds_changed)!!;
    key(f,map,input::Key.K,0,output);(void)f.app.flush()!!;(void)f.app.flush()!!;
    for(uint i=0;i<gpui::LIFECYCLE_LIMIT-1;i++)f.a.bounds_changed()!!;
    output.count=4242;
    check(@fault_is(windows::access(f.a)!!.tree.key_chords(map,{.kind=input::Kind.KEY_DOWN,.key=input::Key.R,.modifiers=input::CONTROL},10,output),gpui::CAPACITY) && output.count==4242 && windows::access(f.a)!!.tree.chord_status(10)!!.count==1,"Notice pressure rejects continuation before output/resolver mutation");
    check(@fault_is(f.a.bounds_changed(),gpui::CAPACITY),"Bounds notices cannot take promised cancellation storage");
    (void)windows::access(f.a)!!.tree.cancel_chords()!!;
    check(f.app.window_lifecycle.notice_count==64 && !f.app.window_lifecycle.pending_reserved && f.app.flush()!!==64 && trace.bounds==63 && !trace.changes[1].value.count,"Void cancellation succeeds with all ordinary notice capacity occupied");(void)f.app.flush()!!;
    key(f,map,input::Key.K,20,output);(void)f.app.flush()!!;(void)f.app.flush()!!;
    uint effect_count=f.app.effect_count;f.app.effect_count=gpui::EFFECT_LIMIT-1;
    check(@fault_is(gpui::effect_room(&f.app),gpui::CAPACITY),"Effect capacity also excludes promised cancellation");f.app.effect_count=effect_count;
    f.app.window_lifecycle.serial=ulong::max-1;
    check(@fault_is(f.a.bounds_changed(),gpui::GENERATION_EXHAUSTED),"Serial budget preserves one future cancellation");
    windows::access(f.a)!!.tree.window_focus(false)!!;
    check(f.app.window_lifecycle.serial==ulong::max && !f.app.window_lifecycle.pending_reserved && f.app.flush()!!==1,"Reserved cancellation still publishes at final serial");
    f.close();mem::free(f);
}
fn void ownership_faults_and_retirement()
{
    fakes::Fixture* f=fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);
    b::Keymap* map=keymap();defer mem::free(map);el::ChordResult* output=mem::new(el::ChordResult);defer mem::free(output);
    current=watch(f,trace);key(f,map,input::Key.K,0,output);trace.fail=true;
    check(@fault_is(f.app.flush(),EXPECTED_PENDING_FAULT) && !f.app.window_lifecycle.pending_packets && f.app.window_lifecycle.pending_reserved==1,"Callback faults release delivered packet while keeping real pending cancellation promise");trace.fail=false;(void)f.app.flush()!!;
    trace.cancel=true;key(f,map,input::Key.R,10,output);(void)f.app.flush()!!;trace.cancel=false;(void)f.app.flush()!!;
    check(!f.app.window_lifecycle.pending_reserved && !current.app,"Self cancellation clears token and releases unused promise");
    gpui::Subscription owned;Owned payload={trace,true};trace.owners=1;
    owned=window_pending_observation::adopt{fakes::TargetState,Owned}(&f.app,f.target,f.origin,&payload,&owned_changed)!!;
    check(!payload.live && f.app.window_lifecycle.pending_reserved==1,"Adopt during live prefix transfers capture and reserves cancellation without initial notice");
    trace.fail=true;
    check(@fault_is(window_pending_observation::clone{fakes::TargetState,Owned}(&f.app,f.target,f.origin,(Owned){trace,true},&owned_changed),EXPECTED_CLONE_FAULT) && trace.owners==1,"Clone faults preserve capture accounting");trace.fail=false;
    key(f,map,input::Key.J,20,output);(void)f.app.flush()!!;(void)f.app.flush()!!;owned.cancel()!!;
    check(!trace.owners && trace.drops==2 && trace.clones==1,"Callback clone and adopted capture each release exactly once");
    current=watch(f,trace);key(f,map,input::Key.K,30,output);f.a.remove()!!;
    check(!f.app.window_lifecycle.pending_reserved && !f.app.window_lifecycle.pending_packets && current.status()!!.phase==gpui::SubscriptionPhase.CANCELLED,"Window retirement cancels fixed subscription, reserved and queued packets");(void)f.app.flush()!!;
    f.close();mem::free(f);
}
fn void run(){copied_and_lifecycle();pause_and_release();capacity_and_serial();ownership_faults_and_retirement();io::printn("Pending input observation checks passed");}

module key_consumer_checks;
import gpui @public,gpui::entity @public,ui,ui::windows @public,ui::window::keys,ui::elements @public;
import input,input::bindings,platform,ui::text_input,text,text::editing;
import input::listeners,input::listeners::capture;
import window_observation_checks @public,tree_chord_checks,element_listeners_checks @public,std::io,libc,ownership;
alias windows=module ui::windows;alias el=module ui::elements;alias fakes=module window_observation_checks;alias b=module input::bindings;
enum Mode {NORMAL,PROPAGATE,STOP_INTERCEPT,STOP_RAW,PREVENT,FAULT,RETIRE,EDIT,REENTER,DROP_TARGET,RETIRE_ACTION}
struct Trace {uint intercepts,actions,raw;ui::Action[128] seen;input::Key[128] action_keys;ui::text_input::Controller* editor;text::editing::Buffer* buffer;}
windows::KeyControl escaped;excuse {EXPECTED_KEY_FAULT}
struct RawPayload {uint delta;}
struct ModifierPayload {uint delta;bool stop;}
fn void? same_model_raw(capture::View{fakes::TargetState,RawPayload} capture,entity::Context{fakes::TargetState} model,listeners::Control control,listeners::Event event)
{fakes::TargetState value=model.read()!;value.last+=capture.read()!.delta;model.set(value)!;}
fn void? modifier_raw(capture::View{fakes::TargetState,ModifierPayload} capture,entity::Context{fakes::TargetState} model,listeners::Control control,listeners::Event event)
{
    check(event.kind==listeners::Kind.MODIFIERS_CHANGED && event.phase==listeners::Phase.BUBBLE && (event.input.kind==input::Kind.MODIFIERS_CHANGED || event.input.kind==input::Kind.MODIFIERS_SYNC),"V257 raw modifier callback receives copied notification rather than synthetic key");
    ModifierPayload payload=capture.read()!;fakes::TargetState value=model.read()!;value.last+=payload.delta;value.notifications++;model.set(value)!;
    if(payload.stop)control.stop_propagation()!;
}
fn void check(bool value,String message){if(!value){io::eprintfn("KEY CONSUMER FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn fakes::Fixture* fixture()
{fakes::Fixture* f=mem::new(fakes::Fixture);f.init();tree_chord_checks::build(&windows::access(f.a)!!.tree);return f;}
fn input::Event down(input::Key key,input::Modifiers modifiers=(input::Modifiers)0)=>{.kind=input::Kind.KEY_DOWN,.key=key,.modifiers=modifiers};
fn windows::KeyDispatchResult? dispatch(fakes::Fixture* f,b::Keymap* map,input::Event event,ulong now,Trace* trace,Mode mode=Mode.NORMAL)
{
    return keys::@dispatch{fakes::TargetState}(f.a,f.target,map,event,now;windows::KeyStep step,windows::KeyControl control,entity::Context{fakes::TargetState} model,windows::Context window)
    {
        if(escaped.window.serial==window.serial && escaped.window.handle.id.equals(window.handle.id) && escaped.model.app==control.model.app &&
            escaped.model.app_identity==control.model.app_identity && escaped.model.slot==control.model.slot && escaped.model.generation==control.model.generation && escaped.step!=control.step)
        {check(@fault_is(escaped.propagate(),windows::STALE_KEY_CONTROL),"Control from an earlier stage cannot control the next stage in the same scope");}
        escaped=control;
        windows::PendingInputSnapshot pending;window.pending_input(now,&pending)!;check(pending.valid(),"Pending input remains inspectable inside the consumer's checked Window scope");
        switch(step.phase)
        {
            case windows::KeyPhase.INTERCEPT:
                trace.intercepts++;if(mode==Mode.STOP_INTERCEPT)control.stop_propagation()!;
            case windows::KeyPhase.ACTION:
                trace.action_keys[trace.actions]=step.event.key;trace.seen[trace.actions++]=step.action.action;
                fakes::TargetState value=model.read()!;value.last=(uint)step.action.action;model.set(value)!;
                if(mode==Mode.PROPAGATE)control.propagate()!;
                if(mode==Mode.RETIRE_ACTION)window.remove_window()!;
                if(mode==Mode.FAULT)return EXPECTED_KEY_FAULT~;
            case windows::KeyPhase.RAW:
                trace.raw++;
                if(mode==Mode.STOP_RAW)control.stop_propagation()!;
                if(mode==Mode.PREVENT)control.prevent_default()!;
                if(mode==Mode.FAULT)return EXPECTED_KEY_FAULT~;
                if(mode==Mode.RETIRE)window.remove_window()!;
                if(mode==Mode.DROP_TARGET){f.target.release()!;(void)model.read()!;}
                if(mode==Mode.EDIT)
                {
                    el::ElementId target=windows::context_data(window)!.tree.focused()!;
                    (void)control.edit(trace.editor,target,trace.buffer)!;
                    check(@fault_is(control.edit(trace.editor,target,trace.buffer),windows::INVALID_KEY_CONSUMER),"Editor can spend dispatch authority only once");
                }
                if(mode==Mode.REENTER)
                {
                    el::Tree* tree=&windows::context_data(window)!.tree;
                    check(@fault_is(tree.close(),el::FRAME_BUSY) && @fault_is(element_listeners_checks::attempted_frame(tree),el::FRAME_BUSY),"Scoped body cannot free or rebuild its dispatch Tree");
                    check(@fault_is(tree.dispatch(event),el::FRAME_BUSY) && @fault_is(window.handle.dispatch(event),windows::WINDOW_BUSY),"Same Window/Tree dispatch cannot reenter");
                }
        }
    };
}
fn windows::KeyDispatchResult? dispatch_named(fakes::Fixture* f,b::NamedKeymap* map,input::Event event,ulong now,Trace* trace)
{
    return keys::@dispatch_when{fakes::TargetState}(f.a,f.target,map,event,now;windows::KeyStep step,windows::KeyControl control,entity::Context{fakes::TargetState} model,windows::Context window)
    {
        if(step.phase==windows::KeyPhase.ACTION){trace.seen[trace.actions++]=step.action.action;if(step.action.action==(ui::Action)2)control.propagate()!;}
        if(step.phase==windows::KeyPhase.RAW)trace.raw++;
    };
}
fn void numeric_and_defaults()
{
    fakes::Fixture* f=fixture();b::Keymap* map=mem::new(b::Keymap);defer mem::free(map);Trace trace;
    windows::KeyDispatchResult result=dispatch(f,map,down(input::Key.F8),0,&trace)!!;
    check(!result.consumed && result.raw_steps==1 && trace.intercepts==1 && trace.raw==1,"Unbound key executes interceptor and actual raw/default route");
    check(@fault_is(escaped.propagate(),gpui::STALE_CONTEXT),"Escaped key control expires with its target scope");
    (void)map.bind({input::Key.F5,input::CONTROL},(ui::Action)1)!!;
    result=dispatch(f,map,down(input::Key.F5,input::CONTROL),1,&trace)!!;
    check(result.consumed && result.commands==1 && !result.raw_steps && f.target.read(&f.app)!!.last==1,"Accepted binding runs actual model action before raw input");
    uint raw=trace.raw;result=dispatch(f,map,down(input::Key.F5,input::CONTROL),2,&trace,Mode.PROPAGATE)!!;
    check(!result.consumed && !result.commands && trace.raw==raw+1,"Propagated numeric command replays original input when no handler accepts it");
    (void)map.bind({input::Key.F6,input::CONTROL},(ui::Action)99)!!;
    result=dispatch(f,map,down(input::Key.F6,input::CONTROL),3,&trace)!!;
    check(!result.consumed && result.raw_steps==1,"Missing numeric action handler falls back to real original input");
    el::Tree* tree=&windows::access(f.a)!!.tree;tree.focus(tree_chord_checks::target(tree,(el::Key)2))!!;
    result=dispatch(f,map,down(input::Key.SPACE),4,&trace,Mode.PREVENT)!!;
    check(result.consumed && !tree.key_outcome(input::Key.SPACE,false)!!.handled,"Scoped prevention blocks actual default arming");
    result=dispatch(f,map,down(input::Key.SPACE),5,&trace)!!;
    check(result.consumed && !result.commands,"Default arm is consumed without a fabricated action");
    result=dispatch(f,map,{.kind=input::Kind.KEY_UP,.key=input::Key.SPACE},6,&trace)!!;
    check(result.consumed && result.commands==1 && f.target.read(&f.app)!!.last==1,"Default release routes its actual activation action");
    result=dispatch(f,map,down(input::Key.F8),7,&trace,Mode.STOP_INTERCEPT)!!;
    check(result.consumed && result.raw_steps==1 && !result.commands,"Interceptor stop enters raw routing without restoring defaults");
    result=dispatch(f,map,down(input::Key.F8),8,&trace,Mode.STOP_RAW)!!;check(result.consumed,"Raw stop is actual consumption");
    (void)dispatch(f,map,down(input::Key.F8),9,&trace,Mode.REENTER)!!;
    (void)map.bind({input::Key.MODIFIER_SHIFT,(input::Modifiers)0},(ui::Action)1)!!;
    uint intercepts=trace.intercepts;
    (void)dispatch(f,map,{.kind=input::Kind.MODIFIERS_CHANGED,.modifiers=input::SHIFT},10,&trace)!!;
    result=dispatch(f,map,{.kind=input::Kind.MODIFIERS_CHANGED},11,&trace)!!;
    check(result.consumed && result.commands==1 && trace.intercepts==intercepts+1,"Clean modifier release runs a real interceptor and binding once");
    (void)dispatch(f,map,{.kind=input::Kind.MODIFIERS_CHANGED,.modifiers=input::SHIFT},12,&trace)!!;
    (void)dispatch(f,map,down(input::Key.F8,input::SHIFT),13,&trace,Mode.STOP_INTERCEPT)!!;
    result=dispatch(f,map,{.kind=input::Kind.MODIFIERS_CHANGED},14,&trace)!!;
    check(!result.commands,"Intercepted ordinary key still dirties held-modifier recognition and cannot create a phantom standalone release");
    f.close();mem::free(f);
}
fn void chords_replay_and_expiry()
{
    fakes::Fixture* f=fixture();b::Keymap* map=mem::new(b::Keymap);defer mem::free(map);Trace trace;
    b::Stroke[2] sequence={{input::Key.TAB,(input::Modifiers)0},{input::Key.F5,(input::Modifiers)0}};
    (void)map.bind_sequence(sequence[..],(ui::Action)1)!!;
    el::Tree* tree=&windows::access(f.a)!!.tree;tree.focus(tree_chord_checks::target(tree,(el::Key)2))!!;
    windows::KeyDispatchResult result=dispatch(f,map,down(input::Key.TAB),0,&trace)!!;
    check(result.pending && result.consumed && !result.raw_steps,"Prefix is retained by the actual resolver");
    result=dispatch(f,map,down(input::Key.ENTER),1,&trace)!!;
    check(result.consumed && !result.pending && tree.focused()!!.equals(tree_chord_checks::target(tree,(el::Key)3)) && result.raw_steps==2,"Failed prefix replays Tab focus change before retrying fresh Enter");
    result=dispatch(f,map,{.kind=input::Kind.KEY_UP,.key=input::Key.ENTER},2,&trace)!!;
    check(result.consumed && f.target.read(&f.app)!!.last==2,"Fresh key default activates the focus selected by replay");
    result=dispatch(f,map,down(input::Key.TAB),3,&trace)!!;
    result=keys::@expire{fakes::TargetState}(f.a,f.target,map,1003;windows::KeyStep step,windows::KeyControl control,entity::Context{fakes::TargetState} model,windows::Context window)
    {if(step.phase==windows::KeyPhase.RAW)trace.raw++;}!!;
    check(!result.pending && result.raw_steps==1,"Expiry replays actual buffered input without a fresh native event");
    f.close();mem::free(f);
}
fn void named_candidates()
{
    fakes::Fixture* f=fixture();b::NamedKeymap* map=mem::new(b::NamedKeymap);defer mem::free(map);Trace trace;
    b::Stroke[1] keys={{input::Key.F5,input::CONTROL}};
    (void)map.add_binding(keys[..],{.action=(ui::Action)1})!!;(void)map.add_binding(keys[..],{.action=(ui::Action)2})!!;
    windows::KeyDispatchResult result=dispatch_named(f,map,down(input::Key.F5,input::CONTROL),0,&trace)!!;
    check(result.consumed && result.commands==1 && trace.actions==2 && trace.seen[0]==(ui::Action)2 && trace.seen[1]==(ui::Action)1 && !trace.raw,"Named ordered candidates propagate to the next actual action route before raw fallback");
    result=keys::@expire_when{fakes::TargetState}(f.a,f.target,map,1;windows::KeyStep step,windows::KeyControl control,entity::Context{fakes::TargetState} model,windows::Context window){}!!;
    check(!result.pending && !result.raw_steps,"Named empty expiry fabricates no key event");f.close();mem::free(f);
}
fn void fallback_cause()
{
    fakes::Fixture* f=fixture();b::Keymap map;Trace trace;
    b::Stroke[2] sequence={{input::Key.K,input::CONTROL},{input::Key.R,input::CONTROL}};
    (void)map.bind(sequence[0],(ui::Action)1)!!;(void)map.bind_sequence(sequence[..],(ui::Action)2)!!;
    (void)dispatch(f,&map,down(input::Key.K,input::CONTROL),0,&trace)!!;
    windows::KeyDispatchResult result=dispatch(f,&map,down(input::Key.F8),1,&trace)!!;
    check(result.commands==1 && !result.consumed && trace.action_keys[0]==input::Key.K,"Fallback action identifies its buffered cause while fresh input remains independently unconsumed");
    f.close();mem::free(f);
}
fn void target_pin()
{
    fakes::Fixture* f=fixture();b::Keymap map;Trace trace;entity::WeakEntity{fakes::TargetState} weak=f.target.downgrade()!!;
    (void)dispatch(f,&map,down(input::Key.F8),0,&trace,Mode.DROP_TARGET)!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Explicit consumer pin permits final caller-owner release and then retires target after callback scope");
    f.close();mem::free(f);
}
fn void shared_raw_target()
{
    fakes::Fixture* f=fixture();listeners::Registry registry;registry.init(&f.app)!!;
    RawPayload payload={1};listeners::Listener listener=capture::adopt{fakes::TargetState,RawPayload}(&registry,listeners::key_down(),f.target.downgrade()!!,&payload,&same_model_raw)!!;
    el::Tree* tree=&windows::access(f.a)!!.tree;
    tree.@frame({0,0,100,70},el::box((el::Key)1,0).column(0,0).listen(listener)!!;el::Frame frame)
    {(void)frame.add(frame.root()!!,el::box((el::Key)2,30).on_click((ui::Action)1))!!;frame.finish()!!;}!!;
    listener.dispose();tree.focus(tree.find({(el::Key)1,(el::Key)2})!!)!!;
    b::Keymap map;Trace trace;(void)dispatch(f,&map,down(input::Key.F8),0,&trace)!!;
    check(f.target.read(&f.app)!!.last==1,"Raw listener and lexical consumer body can update the same pinned entity in sequential scopes");
    f.a.remove()!!;registry.close()!!;f.close();mem::free(f);
}
fn void accepted_action_retirement()
{
    fakes::Fixture* f=fixture();b::Keymap map;Trace trace;
    (void)map.bind({input::Key.F5,input::CONTROL},(ui::Action)1)!!;
    windows::KeyDispatchResult result=dispatch(f,&map,down(input::Key.F5,input::CONTROL),0,&trace,Mode.RETIRE_ACTION)!!;
    check(result.retired && result.commands==1 && result.consumed,"Retirement preserves actual accepted-action consumption while skipping remaining work");
    f.close();mem::free(f);
}
fn void editor_fault_and_retirement()
{
    fakes::Fixture* f=fixture();b::Keymap* map=mem::new(b::Keymap);defer mem::free(map);Trace trace;
    text::editing::Buffer buffer=text::editing::buffer("A")!!;
    ui::text_input::Controller* editor=mem::new(ui::text_input::Controller);defer mem::free(editor);trace.editor=editor;trace.buffer=&buffer;
    el::Tree* tree=&windows::access(f.a)!!.tree;
    text::Font font=platform::capabilities().shaped_text?(text::Font){}:text::font("GPUI-C3-MetricsProbe")!!;
    tree.@frame({0,0,100,70},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {(void)frame.add(frame.root()!!,el::box((el::Key)2,30).text_field((ui::Action)8,buffer.value()!!,16,buffer.selection()!!,ui::rgb(0xffffff)).font(font))!!;frame.finish()!!;}!!;
    tree.focus(tree.find({(el::Key)1,(el::Key)2})!!)!!;
    windows::KeyDispatchResult result=dispatch(f,map,down(input::Key.LEFT),0,&trace,Mode.EDIT)!!;
    check(result.consumed && buffer.selection()!!.caret==0,"Control.edit records only the actual editor outcome");
    result=dispatch(f,map,down(input::Key.LEFT),1,&trace,Mode.EDIT)!!;
    check(result.consumed && buffer.selection()!!.caret==0,"Recognized editor boundary no-op still consumes without inferring a buffer difference");
    check(@fault_is(dispatch(f,map,down(input::Key.F8),2,&trace,Mode.FAULT),EXPECTED_KEY_FAULT) && !tree.state.key_consumer && !windows::access(f.a)!!.key_dispatch,"Faults unwind consumer, model and Window scopes");
    result=dispatch(f,map,down(input::Key.F8),3,&trace)!!;check(!result.consumed,"Subsequent input works after a callback fault");
    tree_chord_checks::build(tree);tree.focus(tree_chord_checks::target(tree,(el::Key)2))!!;
    (void)dispatch(f,map,down(input::Key.SPACE),4,&trace)!!;
    result=dispatch(f,map,{.kind=input::Kind.KEY_UP,.key=input::Key.SPACE},5,&trace,Mode.RETIRE)!!;
    check(result.retired && !result.consumed && @fault_is(f.a.info(),windows::STALE_WINDOW),"Requested retirement skips remaining defaults and removes Window after consumer scopes release");f.close();mem::free(f);
}
fn void v256_resolved_numeric_candidates()
{
    fakes::Fixture* f=fixture();b::NamedKeymap* named=mem::new(b::NamedKeymap);defer mem::free(named);
    b::ResolvedKeymap* resolved=mem::new(b::ResolvedKeymap);defer mem::free(resolved);
    b::ScopePath* scopes=mem::new(b::ScopePath);defer mem::free(scopes);
    b::Stroke[1] keys={{input::Key.F5,input::CONTROL}};
    (void)named.add_binding(keys[..],{.action=(ui::Action)1})!!;(void)named.add_binding(keys[..],{.action=(ui::Action)2})!!;
    el::Tree* tree=&windows::access(f.a)!!.tree;tree.key_scopes(tree.state.action_root,scopes)!!;named.resolve(scopes,resolved)!!;
    uint calls;ui::Action[4] seen;
    windows::KeyDispatchResult result=keys::@dispatch{fakes::TargetState}(f.a,f.target,&resolved.map,down(input::Key.F5,input::CONTROL),0;windows::KeyStep step,windows::KeyControl control,entity::Context{fakes::TargetState} model,windows::Context window)
    {
        if(step.phase==windows::KeyPhase.ACTION){seen[calls++]=step.action.action;if(step.action.action==(ui::Action)2)control.propagate()!!;}
    }!!;
    check(resolved.map.ordered && calls==2 && seen[0]==(ui::Action)2 && seen[1]==(ui::Action)1 && result.commands==1 && !result.raw_steps,"V256 resolved numeric Keymap propagates through ordered candidates before raw fallback");
    Trace trace;result=dispatch(f,&resolved.map,down(input::Key.F5,input::CONTROL),1,&trace,Mode.PROPAGATE)!!;
    check(trace.actions==2 && trace.seen[0]==(ui::Action)2 && trace.seen[1]==(ui::Action)1 && !result.commands && result.raw_steps==1 && !result.consumed,"V256 all propagated resolved candidates replay original input exactly once");
    f.close();mem::free(f);
}
fn void run(){numeric_and_defaults();chords_replay_and_expiry();named_candidates();fallback_cause();target_pin();shared_raw_target();accepted_action_retirement();editor_fault_and_retirement();v256_resolved_numeric_candidates();io::printn("Scoped key consumer checks passed");}

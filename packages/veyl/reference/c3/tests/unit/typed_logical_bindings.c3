module typed_logical_binding_checks;
import window_typed_named_key_checks @public,window_observation_checks @public;
import gpui @public,gpui::typed_action,gpui::entity,ui,ui::windows @public,ui::window::keys,ui::window::typed_actions;
import input,input::bindings,input::typed_bindings,input::typed_named_bindings @public,input::keyboard,platform,ownership,std::io,libc;
alias old=module window_typed_named_key_checks;alias fake=module window_observation_checks;
alias n=module input::typed_named_bindings;alias b=module input::bindings;alias t=module input::typed_bindings;alias kb=module input::keyboard;alias w=module ui::windows;
input::Event[64] raw;uint raw_count;ulong tickets;
fn void check(bool value,String message){if(!value){io::eprintfn("TYPED LOGICAL FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void layout(kb::Snapshot* output,bool french=true)
{
    kb::Entry[1] entries={{.key=input::Key.DIGIT_2,.plain=kb::label(french?"é":"2")!!,.shifted=kb::label(french?"2":"@")!!}};
    kb::snapshot(french?"0000040c":"00000409",entries[..],output)!!;
}
fn input::Event stroke(input::Key key,input::Modifiers modifiers=input::CONTROL,input::Kind kind=input::Kind.KEY_DOWN)
{
    input::Event result={.kind=kind,.key=key,.modifiers=modifiers};
    if(kind==input::Kind.KEY_DOWN){result.key_text=input::key_text(input::KeyTextMode.PREVIEW,"")!!;result.key_ticket={1,++tickets};}
    return result;
}
n::NamedKeymap* capturing;
fn void? unavailable(kb::Snapshot* output){return kb::UNAVAILABLE~;}
fn void? guarded_capture(kb::Snapshot* output)
{check(@fault_is(capturing.clear(),b::INVALID_MAP),"Capture callback cannot mutate the source map reentrantly");layout(output);}
fn w::KeyDispatchResult? dispatch(fake::Fixture* fixture,n::NamedKeymap* map,input::Event event,ulong now)
{
    return ui::window::keys::@dispatch_typed_when{fake::TargetState}(fixture.a,fixture.target,map,event,now;w::KeyStep step,w::KeyControl control,gpui::entity::Context{fake::TargetState} model,w::Context window)
    {if(step.phase==w::KeyPhase.RAW)raw[raw_count++]=step.event;}!;
}
fn w::KeyDispatchResult? expire(fake::Fixture* fixture,n::NamedKeymap* map,ulong now)
{
    return ui::window::keys::@expire_typed_when{fake::TargetState}(fixture.a,fixture.target,map,now;w::KeyStep step,w::KeyControl control,gpui::entity::Context{fake::TargetState} model,w::Context window)
    {if(step.phase==w::KeyPhase.RAW)raw[raw_count++]=step.event;}!;
}
fn void run()
{
    fake::Fixture* f=mem::new(fake::Fixture);defer mem::free(f);f.init();old::build(f.a);old::Trace trace;
    gpui::ActionType type=gpui::typed_action::declare{old::Payload}(&f.app,{.name="Payload",.namespace_name="editor",.no_json=true})!!;
    t::Value one=old::make(type,&trace,1);t::Value two=old::make(type,&trace,2);
    n::NamedKeymap* map=mem::new(n::NamedKeymap);defer mem::free(map);trace.map=map;
    w::ActionBinding handler=ui::window::typed_actions::on_typed_action{fake::TargetState,old::Trace*}(f.a,f.target,&trace,&old::callback)!!;
    kb::Snapshot* snapshot=mem::new(kb::Snapshot);defer mem::free(snapshot);layout(snapshot);
    check(map.set_keyboard(snapshot)!!,"Copied layout initializes checked owning-map authority");
    ulong revision=map.routing.revision;uint clones=trace.clones;
    check(!map.set_keyboard(snapshot)!! && map.routing.revision==revision && trace.clones==clones,"Same-layout refresh is neutral and never clones payloads");
    uint first=map.add_logical_binding("ctrl-2",{.action=one,.condition="Editor"},platform::OperatingSystem.WINDOWS)!!;
    b::BindingDisplay display;map.binding_display(first,&display)!!;
    check(display.count==1 && display.storage[0].native.key==input::Key.DIGIT_2 && display.storage[0].display_modifiers==(input::CONTROL|input::SHIFT),"French digit display retains required Shift");
    n::Inspection* inspection=mem::new(n::Inspection);defer mem::free(inspection);map.bindings_for_action(one,inspection)!!;
    check(inspection.count==1 && inspection.storage[0].logical.count==1 && !inspection.storage[0].keys.count,"Owned inspection preserves logical pattern instead of empty physical metadata");
    b::ScopePath* scopes=mem::new(b::ScopePath);defer mem::free(scopes);w::access(f.a)!!.tree.key_scopes(w::access(f.a)!!.tree.focused()!!,scopes)!!;
    n::ResolvedKeymap* resolved=mem::new(n::ResolvedKeymap);defer mem::free(resolved);map.resolve(scopes,resolved)!!;
    check(resolved.map.routing.has_keyboard && resolved.map.routing.keyboard.same(snapshot)!! && resolved.map.bindings_for_action(one)!!.storage[0].logical.count==1,"Typed resolved transport and inspection carry the complete copied layout");resolved.release()!!;
    check(dispatch(f,map,stroke(input::Key.DIGIT_2,input::CONTROL|input::SHIFT),1)!!.commands==1 && trace.values[trace.calls-1]==1,"Typed Window action follows French shifted digit");
    uint calls=trace.calls;check(!dispatch(f,map,stroke(input::Key.DIGIT_2),2)!!.commands && trace.calls==calls,"Unshifted physical digit cannot impersonate logical digit");
    (void)map.add_logical_no_action("ctrl-shift-é",platform::OperatingSystem.WINDOWS,"Editor")!!;
    map.bindings_for_action(one,inspection)!!;check(!inspection.count && !dispatch(f,map,stroke(input::Key.DIGIT_2,input::CONTROL|input::SHIFT),3)!!.commands,"Normalized logical NO_ACTION covers inspection and dispatch consistently");
    (void)map.clear()!!;
    (void)map.add_logical_binding("ctrl-2",{.action=one,.condition="Editor"},platform::OperatingSystem.WINDOWS)!!;
    (void)map.add_logical_binding("ctrl-@",{.action=two,.condition="Editor"},platform::OperatingSystem.WINDOWS,kb::Policy.US_EQUIVALENTS)!!;
    (void)map.add_logical_unbind("ctrl-shift-é","editor::Payload",platform::OperatingSystem.WINDOWS,"Editor")!!;
    map.bindings_for_action(two,inspection)!!;check(!inspection.count && !dispatch(f,map,stroke(input::Key.DIGIT_2,input::CONTROL|input::SHIFT),4)!!.commands,"Canonical Unbind covers unequal payloads and mapped aliases");
    (void)map.clear()!!;first=map.add_logical_binding("ctrl-2",{.action=one,.condition="Editor"},platform::OperatingSystem.WINDOWS)!!;
    revision=map.routing.revision;trace.fail_clone=true;
    check(@fault_is(map.replace_logical_at(first,"ctrl-3",{.action=two},platform::OperatingSystem.WINDOWS),old::CLONE_FAILED) && map.routing.revision==revision,"Clone failure leaves logical replacement unpublished");trace.fail_clone=false;
    check(dispatch(f,map,stroke(input::Key.DIGIT_2,input::CONTROL|input::SHIFT),5)!!.commands==1 && trace.values[trace.calls-1]==1,"Failed replacement preserves original payload and mapping");
    b::Stroke[1] physical={{input::Key.F5,input::CONTROL}};(void)map.add_binding(physical[..],{.action=two})!!;
    (void)map.suspend_keyboard()!!;
    check(!dispatch(f,map,stroke(input::Key.DIGIT_2,input::CONTROL|input::SHIFT),6)!!.commands && dispatch(f,map,stroke(input::Key.F5),7)!!.commands==1,"Suspension disables logical matching while physical shortcuts remain usable");
    check(@fault_is(map.binding_display(first,&display),kb::UNAVAILABLE),"Suspended logical display never presents stale layout as current");
    (void)map.set_keyboard(snapshot)!!;
    revision=map.routing.revision;clones=trace.clones;
    check(@fault_is(n::refresh_keyboard_from(map,&unavailable),kb::UNAVAILABLE) && !map.routing.keyboard_enabled && map.routing.revision==revision+1 && trace.clones==clones,"Failed capture suspends logical matching without cloning/dropping payloads");
    capturing=map;check(n::refresh_keyboard_from(map,&guarded_capture)!! && map.routing.keyboard_enabled && trace.clones==clones,"Successful guarded capture recovers the original registrations without cloning");capturing=null;
    revision=map.routing.revision;
    check(@fault_is(map.add_logical_binding("ctrl-2",{.action=one},platform::OperatingSystem.WINDOWS,bitcast(9U,kb::Policy)),b::INVALID_BINDING) && map.routing.revision==revision && trace.clones==clones,"Invalid policy rejects before clone or source mutation");
    n::NamedKeymap* assigned=mem::new(n::NamedKeymap);*assigned=*map;
    check(@fault_is(assigned.suspend_keyboard(),gpui::STORE_MOVED),"Assigned map cannot acquire owning layout authority");mem::free(assigned);
    (void)map.clear()!!;
    (void)map.add_logical_binding("ctrl-2",{.action=one,.condition="Editor"},platform::OperatingSystem.WINDOWS)!!;
    (void)map.add_logical_binding("ctrl-2 ctrl-h",{.action=two,.condition="Editor"},platform::OperatingSystem.WINDOWS)!!;
    raw_count=0;check(dispatch(f,map,stroke(input::Key.DIGIT_2,input::CONTROL|input::SHIFT),100)!!.consumed && w::access(f.a)!!.tree.state.chords.resolver.buffered.count==1,"Logical ambiguity captures original physical stroke and layout");
    ulong deadline=w::access(f.a)!!.tree.state.chords.resolver.deadline;
    layout(snapshot,false);(void)map.set_keyboard(snapshot)!!;
    (void)expire(f,map,101)!!;
    check(!raw_count && w::access(f.a)!!.tree.state.chords.resolver.deadline==deadline,"Early expiry preserves original deadline and old payload/layout pins");
    calls=trace.calls;(void)dispatch(f,map,stroke(input::Key.H),102)!!;
    check(trace.calls==calls && raw_count==2 && raw[0].key==input::Key.DIGIT_2 && raw[0].modifiers==(input::CONTROL|input::SHIFT) && raw[1].key==input::Key.H,"Layout rematch replays saved and fresh keys in original order without stale action");
    check(dispatch(f,map,stroke(input::Key.DIGIT_2),103)!!.consumed,"New US digit begins the current logical chord");
    check(dispatch(f,map,stroke(input::Key.H),104)!!.commands==1 && trace.values[trace.calls-1]==2,"Current layout completes the same typed chord");
    kb::Snapshot invalid=*snapshot;invalid.count=kb::LIMIT+1;revision=map.routing.revision;
    check(@fault_is(map.set_keyboard(&invalid),kb::INVALID_LAYOUT) && map.routing.revision==revision,"Invalid snapshot leaves registrations/layout/revision unchanged");
    n::NamedKeymap* copy=mem::new(n::NamedKeymap);defer mem::free(copy);map.clone(copy)!!;
    map.release()!!;trace.map=copy;
    check(copy.routing.has_keyboard && copy.routing.keyboard.same(snapshot)!! && dispatch(f,copy,stroke(input::Key.DIGIT_2),200)!!.consumed,"Explicit clone retains copied layout and owners after original release");
    (void)dispatch(f,copy,stroke(input::Key.H),201)!!;
    copy.release()!!;one.release()!!;two.release()!!;handler.cancel()!!;f.close();
    io::printn("Typed logical checks passed: copied layouts, typed ownership/display/controls, suspension, rematch/deadline/replay and clone rollback");
}

module pending_input_checks;
import gpui, input, input::bindings, input::keyboard, ui, ui::elements, ui::windows;
import tree_chord_checks, paused_timeout_checks, window_observation_checks;
import gpui::entity, ui::elements::timeout;
import std::io, libc;
alias b = module input::bindings;
alias el = module ui::elements;
alias windows = module ui::windows;
fn void check(bool value, String message)
{ if (!value) { io::eprintfn("PENDING INPUT FAILED: %s", message); libc::exit(1); } }
macro bool @fault_is(#expression, fault expected)
{ if (catch error = #expression) return error == expected; return false; }
fn void resolver_values()
{
    b::Resolver* resolver = mem::new(b::Resolver); defer mem::free(resolver);
    b::Keymap* map = mem::new(b::Keymap); defer mem::free(map);
    b::PendingInputSnapshot* value = mem::new(b::PendingInputSnapshot); defer mem::free(value);
    *resolver = b::resolver(10)!!;
    resolver.pending_input(0, value)!!;
    check(value.valid() && !value.count && !value.duration_ms && !value.remaining_ms, "Empty snapshots have one canonical state");
    b::Stroke[3] keys = {{input::Key.K,input::CONTROL},{input::Key.H,input::CONTROL},{input::Key.J,input::CONTROL}};
    (void)map.bind_sequence(keys[..], (ui::Action)1)!!;
    input::Event event = {.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.modifiers=input::CONTROL,
        .key_text=input::key_text(input::KeyTextMode.PREVIEW,"K")!!,.key_ticket={1,1}};
    (void)resolver.step_event(map,event,{},0)!!;
    resolver.pending_input(4,value)!!;
    check(value.valid() && value.count==1 && value.duration_ms==10 && value.remaining_ms==6 && value.has_timeout &&
        value.keystrokes[0].key.value()!!=="k" && value.keystrokes[0].modifiers==input::CONTROL &&
        value.keystrokes[0].input.value()!!=="K", "Snapshot copies received logical key, modifiers and preview without changing them to a binding label");
    value.keystrokes[0].key.storage[0]='x';value.keystrokes[0].input.storage[0]='x';
    resolver.pending_input(5,value)!!;
    check(value.keystrokes[0].key.value()!!=="k" && value.keystrokes[0].input.value()!!=="K" && value.remaining_ms==5,
        "Caller mutations cannot alter resolver evidence and queries do not advance its clock");
    (void)resolver.pause_timeout(7)!!;resolver.pending_input(100,value)!!;
    check(value.paused && value.remaining_ms==3 && resolver.last_time==7,"Paused snapshot preserves remainder across elapsed time");
    (void)resolver.resume_timeout(100)!!;resolver.pending_input(103,value)!!;
    check(!value.paused && !value.remaining_ms && value.count==1 && resolver.buffered.count==1,"Due query does not resolve or replay the pending key");
    value.count=42;
    check(@fault_is(resolver.pending_input(99,value),b::INVALID_CLOCK) && value.count==42,"Backward clock leaves output untouched");
    check(@fault_is(resolver.pending_input(103,null),b::INVALID_RESOLVER),"Null output is rejected");
    (void)resolver.cancel();resolver.pending_input(103,value)!!;check(value.valid() && !value.count,"Cancellation clears all public timeout state");
    *map={};map.timeout_policy=b::TimeoutPolicy.NEEDED;
    (void)map.bind_sequence(keys[..],(ui::Action)1)!!;*resolver=b::resolver(10)!!;
    (void)resolver.step(map,keys[0],{},0)!!;resolver.pending_input(999,value)!!;
    check(value.count==1 && !value.has_timeout && !value.paused && value.remaining_ms==uint::max,"Untimed prefixes retain explicit indefinite wait");
    value.paused=true;check(!value.valid(),"Forged paused state requires a timer");
}
fn void layout_values()
{
    b::Resolver* resolver=mem::new(b::Resolver);defer mem::free(resolver);*resolver=b::resolver(10)!!;
    b::Keymap* map=mem::new(b::Keymap);defer mem::free(map);
    b::PendingInputSnapshot* value=mem::new(b::PendingInputSnapshot);defer mem::free(value);
    b::Stroke[2] keys={{input::Key.OEM_1,input::CONTROL|input::SHIFT},{input::Key.F5,(input::Modifiers)0}};
    (void)map.bind_sequence(keys[..],(ui::Action)1)!!;
    (void)resolver.step(map,keys[0],{},0)!!;value.count=42;
    check(@fault_is(resolver.pending_input(1,value),input::keyboard::UNAVAILABLE) && value.count==42,
        "Layout-sensitive logical names cannot be invented from a physical key position");
    input::keyboard::Entry[1] entries={{input::Key.OEM_1,input::keyboard::label("oe")!!,input::keyboard::label("ae")!!,false,false}};
    input::keyboard::snapshot("copied-test-layout",entries[..],&map.keyboard)!!;map.has_keyboard=true;
    *resolver=b::resolver(10)!!;(void)resolver.step(map,keys[0],{},0)!!;
    map.keyboard.storage[0].shifted=input::keyboard::label("changed")!!;
    resolver.pending_input(1,value)!!;
    check(value.keystrokes[0].key.value()!!=="ae" && value.keystrokes[0].modifiers==input::CONTROL,
        "Use captured layout rather than a subsequently replaced map, consume Shift only into its layout label");
}
fn void tree_values()
{
    gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;tree_chord_checks::build(&tree);
    b::Keymap* map=mem::new(b::Keymap);defer mem::free(map);
    el::ChordResult* result=mem::new(el::ChordResult);defer mem::free(result);
    windows::PendingInputSnapshot* value=mem::new(windows::PendingInputSnapshot);defer mem::free(value);
    b::Stroke[2] keys={{input::Key.K,input::CONTROL},{input::Key.R,input::CONTROL}};
    (void)map.bind_sequence(keys[..],(ui::Action)1)!!;
    tree.key_chords(map,{.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.modifiers=input::CONTROL},0,result)!!;
    tree.pending_input(25,value)!!;
    check(value.count==1 && value.remaining_ms==975,"Tree snapshots read actual chord state");
    tree.key_chords(map,{.kind=input::Kind.KEY_UP,.key=input::Key.K,.modifiers=input::CONTROL},30,result)!!;
    tree.pending_input(31,value)!!;check(value.count==1 && value.remaining_ms==969,"Key-up remains packet evidence without becoming a second pending keystroke");
    tree.window_focus(false)!!;tree.pending_input(32,value)!!;check(!value.count && value.valid(),"Blur clears pending inspection");
    tree.close()!!;value.count=42;
    check(@fault_is(tree.pending_input(32,value),el::TREE_CLOSED) && value.count==42,"Closed Tree rejects before touching output");app.close()!!;
}
fn void released_timeout()
{
    gpui::App app;app.init(&paused_timeout_checks::ticks)!!;
    entity::Store{paused_timeout_checks::Owner} store;store.init(&app)!!;
    entity::Entity{paused_timeout_checks::Owner} owner=store.new({1})!!;
    el::Tree tree;tree.init(&app)!!;tree_chord_checks::build(&tree);
    b::Keymap* map=mem::new(b::Keymap);defer mem::free(map);
    el::ChordResult* result=mem::new(el::ChordResult);defer mem::free(result);
    b::PendingInputSnapshot* value=mem::new(b::PendingInputSnapshot);defer mem::free(value);
    b::Stroke[2] keys={{input::Key.K,input::CONTROL},{input::Key.R,input::CONTROL}};
    (void)map.bind_sequence(keys[..],(ui::Action)1)!!;
    paused_timeout_checks::now=0;
    tree.key_chords(map,{.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.modifiers=input::CONTROL},0,result)!!;
    paused_timeout_checks::now=100;(void)timeout::set_paused{paused_timeout_checks::Owner}(&tree,owner,true,100)!!;
    tree.pending_input(150,value)!!;check(value.paused && value.remaining_ms==900,"Tree exposes real paused remainder");
    paused_timeout_checks::now=200;owner.release()!!;
    tree.pending_input(250,value)!!;
    check(!value.paused && value.remaining_ms==850 && value.count==1,"Snapshot reconciles final owner release using disposal time rather than query time");
    tree.pending_input(1100,value)!!;check(!value.remaining_ms && value.count==1,"Owner release resumes deadline without expiring prefix during inspection");
    tree.close()!!;store.close()!!;app.close()!!;
}
fn void window_values()
{
    window_observation_checks::Fixture* f=mem::new(window_observation_checks::Fixture);f.init();
    (void)f.a.render()!!;
    windows::PendingInputSnapshot value;f.a.pending_input(0,&value)!!;check(value.valid() && !value.count,"Retained Window forwards checked copied inspection");
    windows::Context escaped;
    f.a.@update(&f.app;windows::Context window)
    {window.pending_input(0,&value)!!;check(value.valid() && !value.count,"Active Window context forwards inspection");escaped=window;}!!;
    value.count=42;
    check(@fault_is(escaped.pending_input(0,&value),windows::STALE_WINDOW_SCOPE) && value.count==42,"Escaped Window context rejects before touching output");
    windows::AnyWindowHandle stale=f.a;f.close();value.count=42;
    check(@fault_is(stale.pending_input(0,&value),windows::REGISTRY_CLOSED) && value.count==42,"Closed registry rejects before snapshot access");mem::free(f);
}
fn void run()
{resolver_values();layout_values();tree_values();released_timeout();window_values();io::printn("Copied pending input checks passed");}

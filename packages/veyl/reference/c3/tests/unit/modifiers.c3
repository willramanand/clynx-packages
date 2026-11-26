module modifier_checks;
import input, input::bindings, input::keyboard, input::context, platform, ui, ui::elements, gpui, std::core::mem, std::io, libc;
alias b = module input::bindings;
alias kb = module input::keyboard;
alias el = module ui::elements;
const A = (ui::Action)1;
const B = (ui::Action)2;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("MODIFIER CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn input::Event changed(input::Modifiers bits, bool caps = false) =>
    {.kind = input::Kind.MODIFIERS_CHANGED, .modifiers = bits, .caps_lock = caps};
fn void values()
{
    for (uint bits = 1; bits < 32; bits++)
    {
        input::ModifierState state;
        check(state.update(changed((input::Modifiers)bits))!! == input::Key.NONE, "Modifier press never dispatches a key");
        check(state.update(changed((input::Modifiers)bits))!! == input::Key.NONE, "Duplicate aggregate snapshot never dispatches");
        check(state.update(changed((input::Modifiers)0))!! == input::modifier_key((input::Modifiers)bits), "Only a single clean released modifier is recognized");
        check(state.update(changed((input::Modifiers)0))!! == input::Key.NONE, "Duplicate release never repeats standalone key");
        state = {};
        (void)state.update({.kind = input::Kind.MODIFIERS_SYNC, .modifiers = (input::Modifiers)bits, .caps_lock = true})!!;
        check(state.update(changed((input::Modifiers)0, true))!! == input::Key.NONE, "Held focus baseline cannot produce a standalone release");
    }
    input::Modifiers[5] single = {input::SHIFT, input::CONTROL, input::ALT, input::SUPER, input::FUNCTION};
    foreach (bits : single)
    {
        input::ModifierState state;
        (void)state.update(changed(bits))!!;
        (void)state.update({.kind = input::Kind.KEY_DOWN, .key = input::Key.F5, .modifiers = bits})!!;
        check(state.update(changed((input::Modifiers)0))!! == input::Key.NONE, "Combined shortcut never emits a second standalone modifier");
        state = {}; (void)state.update(changed(bits))!!;
        (void)state.update(changed(input::CONTROL | input::SHIFT))!!; (void)state.update(changed(bits))!!;
        check(!state.update(changed((input::Modifiers)0))!!, "Multiple held modifiers suppress standalone recognition");
        state = {}; (void)state.update(changed(bits))!!;
        (void)state.update(changed(bits, true))!!;
        check(!state.update(changed((input::Modifiers)0, true))!!, "Caps Lock changes cannot be part of a clean tap");
        state = {}; (void)state.update(changed(bits))!!;
        (void)state.update({.kind = input::Kind.CANCEL})!!;
        check(!state.update(changed((input::Modifiers)0))!!, "Lifecycle cancellation suppresses held tap");
    }
    input::ModifierState state;
    (void)state.update(changed(input::SHIFT))!!;
    (void)state.update(changed(input::CONTROL))!!;
    check(!state.update(changed((input::Modifiers)0))!!, "Direct nonzero state switch lacks clean press evidence");
    input::Event invalid = changed(input::SHIFT); invalid.key = input::Key.A;
    check(@fault_is(state.update(invalid), input::INVALID_EVENT) && !state.modifiers, "Malformed modifier event is atomic");
    invalid = changed(input::SHIFT); invalid.repeat = true;
    check(!invalid.valid(), "Modifier snapshots cannot masquerade as key repeats");
    invalid = {.kind = input::Kind.KEY_DOWN, .key = input::Key.A, .caps_lock = true};
    check(!invalid.valid(), "Caps Lock snapshot belongs only to modifier event kinds");
    state.modifiers = (input::Modifiers)32;
    check(@fault_is(state.update(changed((input::Modifiers)0)), input::INVALID_EVENT), "Forged state rejects in ordinary runtime branch");
}
fn void build(el::Tree* tree)
{
    tree.@frame({0, 0, 100, 80}, el::box((el::Key)1, 0).column(0, 0).on_action(A).on_action(B); el::Frame frame)
    {
        input::context::KeyContext named = input::context::parse_context("Editor")!!;
        frame.named_context(frame.root()!!, &named)!!;
        (void)frame.add(frame.root()!!, el::box((el::Key)2, 30).on_click(A))!!; frame.finish()!!;
    }!!;
}
fn void tree()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; build(&tree);
    b::NamedKeymap* map = mem::new(b::NamedKeymap); defer mem::free(map);
    kb::Snapshot* layout = mem::new(kb::Snapshot); defer mem::free(layout);
    kb::snapshot("fixture", {}, layout)!!; (void)map.set_keyboard(layout)!!;
    el::ChordResult* out = mem::new(el::ChordResult); defer mem::free(out);
    (void)map.add_logical_binding("shift", {.action = B, .condition = "Editor"}, platform::OperatingSystem.WINDOWS)!!;
    (void)map.add_logical_binding("shift-f5", {.action = A, .condition = "Editor"}, platform::OperatingSystem.WINDOWS)!!;
    tree.key_chords_when(map, changed(input::SHIFT), 0, out)!!;
    check(!out.count && !out.consumed && tree.modifier_state()!!.modifiers == input::SHIFT, "Tree retains raw press without invoking standalone binding");
    tree.key_chords_when(map, changed((input::Modifiers)0), 1, out)!!;
    check(out.count == 1 && out.storage[0].command.action == B && out.recognized_modifier == input::Key.MODIFIER_SHIFT,
        "Clean release enters named logical map as a standalone key");
    (void)tree.binding_route_when(map, out.storage[0].command)!!;
    tree.key_chords_when(map, changed(input::SHIFT), 2, out)!!;
    tree.key_chords_when(map, {.kind = input::Kind.KEY_DOWN, .key = input::Key.F5, .modifiers = input::SHIFT}, 3, out)!!;
    check(out.count == 1 && out.storage[0].command.action == A, "Ordinary modified shortcut still dispatches");
    tree.key_chords_when(map, changed((input::Modifiers)0), 4, out)!!;
    check(!out.count && !out.recognized_modifier, "Releasing combined shortcut cannot invoke standalone binding");
    tree.key_chords_when(map, {.kind = input::Kind.MODIFIERS_SYNC, .modifiers = input::SHIFT}, 5, out)!!;
    tree.key_chords_when(map, changed((input::Modifiers)0), 6, out)!!;
    check(!out.count && !out.recognized_modifier, "Focus synchronization cannot synthesize a tap");
    tree.key_chords_when(map, changed(input::SHIFT), 7, out)!!;
    tree.key_chords_when(map, changed((input::Modifiers)0), 8, out, false, true)!!;
    check(out.consumed && !out.count && out.recognized_modifier == input::Key.MODIFIER_SHIFT, "Explicit interception suppresses recognized modifier command");
    (void)map.clear()!!;
    (void)map.add_logical_binding("j shift", {.action = A}, platform::OperatingSystem.WINDOWS)!!;
    input::Event j = {.kind = input::Kind.KEY_DOWN, .key = input::Key.J,
        .key_text = input::key_text(input::KeyTextMode.PREVIEW, "j")!!, .key_ticket = {1, 1}};
    tree.key_chords_when(map, j, 10, out)!!;
    tree.key_chords_when(map, changed(input::SHIFT), 510, out)!!;
    tree.key_chords_when(map, changed((input::Modifiers)0), 510, out, false, true)!!;
    check(out.pending && !out.count && tree.chord_wait(510)!! == 500, "Consumed modifier preserves pending keys and original deadline");
    tree.expire_chords_when(map, 1010, out)!!;
    check(out.count == 1 && out.storage[0].kind == el::ChordKind.INPUT && out.storage[0].key.text.value()!! == "j", "Unchanged timeout still replays pending literal");
    tree.key_chords_when(map, j, 1020, out)!!;
    tree.key_chords_when(map, changed(input::SHIFT), 1021, out)!!;
    tree.key_chords_when(map, changed((input::Modifiers)0), 1022, out)!!;
    check(out.count == 1 && out.storage[0].command.action == A && out.storage[0].command.keys.count == 2,
        "Standalone release completes a printable-prefix chord through checked routes");
    (void)tree.binding_route_when(map, out.storage[0].command)!!;
    (void)map.clear()!!;
    (void)map.add_logical_binding("j k", {.action = A}, platform::OperatingSystem.WINDOWS)!!;
    (void)map.add_logical_binding("shift", {.action = B}, platform::OperatingSystem.WINDOWS)!!;
    tree.key_chords_when(map, j, 1030, out)!!;
    tree.key_chords_when(map, changed(input::SHIFT), 1031, out)!!;
    tree.key_chords_when(map, changed((input::Modifiers)0), 1032, out)!!;
    check(out.retry && out.has_retry_input && out.retry_input.key == input::Key.MODIFIER_SHIFT && out.count == 1,
        "Mismatch retry owns recognized release instead of requiring raw modifier event recognition twice");
    input::Event retry = out.retry_input;
    tree.key_chords_when(map, retry, 1032, out)!!;
    check(out.count == 1 && out.storage[0].command.action == B, "Copied recognized retry reaches fresh shortcut dispatch");
    tree.key_chords_when(map, changed(input::SHIFT), 1033, out)!!;
    el::Key[2] path = {(el::Key)1, (el::Key)2}; tree.focus(tree.find(path[..])!!)!!;
    tree.key_chords_when(map, changed((input::Modifiers)0), 1034, out)!!;
    check(!out.count && !out.recognized_modifier, "Programmatic focus change cannot redirect a held modifier tap");
    tree.key_chords_when(map, changed(input::SHIFT), 1035, out)!!;
    uint count = map.count; map.count = b::LIMIT + 1; out.count = 4242;
    check(@fault_is(tree.key_chords_when(map, changed((input::Modifiers)0), 1036, out), b::INVALID_MAP) &&
        tree.modifier_state()!!.modifiers == input::SHIFT && out.count == 4242,
        "Failed modifier dispatch preserves recognition state and caller output");
    map.count = count;
    tree.key_chords_when(map, changed((input::Modifiers)0), 1036, out)!!;
    check(out.count == 1 && out.storage[0].command.action == B, "Corrected dispatch still recognizes the unreleased tap once");
    tree.close()!!; app.close()!!;
}
fn void run()
{
    values(); tree();
    io::printn("Standalone modifier checks passed: five synthetic modifier identities, clean release/combined suppression, focus baseline, interception/deadline retention, logical chord routes and copied retry");
}

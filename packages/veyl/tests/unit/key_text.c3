module key_text_checks;
import input, input::bindings, ui, ui::elements, gpui, std::io, libc;
alias el = module ui::elements;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("KEY TEXT VALUE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void run()
{
    char[2] source = {'o', 'k'};
    input::KeyText preview = input::key_text(input::KeyTextMode.PREVIEW, (String)source[..])!!;
    source[0] = 'x';
    check(preview.value()!! == "ok", "Preview owns copied UTF8 bytes independent of caller mutation");
    input::KeyText copy = preview; copy.storage[0] = 'n';
    check(preview.value()!! == "ok" && copy.value()!! == "nk", "Copied preview values are independent");
    check(input::key_text(input::KeyTextMode.PREVIEW, "α😀")!!.value()!! == "α😀", "Mixed UTF8 preview remains whole");
    check(input::key_text(input::KeyTextMode.PREFER_CHARACTER, "")!!.valid(), "Character preference may carry no printable text");
    check(@fault_is(input::key_text(input::KeyTextMode.NONE, "x"), input::INVALID_EVENT) &&
        @fault_is(input::key_text(input::KeyTextMode.PREVIEW, "a\nb"), input::INVALID_EVENT), "None/multiline payloads reject");
    char[1] malformed = {0xc0};
    check(@fault_is(input::key_text(input::KeyTextMode.PREVIEW, (String)malformed[..]), input::INVALID_EVENT), "Malformed UTF8 rejects");
    char[input::KEY_TEXT_LIMIT + 1] huge;
    check(@fault_is(input::key_text(input::KeyTextMode.PREVIEW, (String)huge[..]), input::OVERFLOW), "Capacity is checked before copying");
    input::Event event = {.kind = input::Kind.KEY_DOWN, .key = input::Key.A, .key_text = preview, .key_ticket = {1, 1}};
    check(event.valid(), "Preview is paired with a typed window/sequence ticket");
    event.key_ticket.sequence = 0;
    check(!event.valid(), "Partial ticket rejects");
    event.key_ticket = {};
    check(!event.valid(), "Preview without a native decision ticket rejects");
    event.key_ticket = {1, 1}; event.kind = input::Kind.KEY_UP;
    check(!event.valid(), "Key release cannot borrow a down-event preview/ticket");
    event.kind = input::Kind.KEY_DOWN; event.key_text.mode = input::KeyTextMode.REPLAY;
    check(!event.valid(), "Replay values cannot retain a native decision ticket");
    event.key_ticket = {};
    check(event.valid(), "Copied replay text is native-independent");
    event.key_text.length = input::KEY_TEXT_LIMIT + 1;
    check(!event.valid(), "Forged preview length rejects before slicing");
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    el::ChordResult* batch = mem::new(el::ChordResult); defer mem::free(batch);
    tree.@frame({0, 0, 100, 50}, el::box((el::Key)1, 0).column(0, 0).on_action((ui::Action)1); el::Frame f) { f.finish()!!; }!!;
    input::bindings::Keymap map;
    (void)map.bind({input::Key.K, input::CONTROL}, (ui::Action)1)!!;
    event = {.kind = input::Kind.KEY_DOWN, .key = input::Key.K, .modifiers = input::CONTROL,
        .key_text = input::key_text(input::KeyTextMode.PREFER_CHARACTER, "^")!!, .key_ticket = {1, 2}};
    tree.key_chords(&map, event, 0, batch)!!;
    check(!batch.consumed && !tree.key_binding(&map, event)!!.consumed,
        "Character-preferred native input bypasses both command consumers");
    event.key_text.mode = input::KeyTextMode.REPLAY; event.key_ticket = {};
    tree.key_chords(&map, event, 0, batch)!!;
    check(!batch.consumed && !tree.key_binding(&map, event)!!.consumed, "Owned replay bypasses both exact and chord command consumers");
    event.key_text.mode = input::KeyTextMode.PREFER_CHARACTER; event.key_ticket = {1, 2};
    check(!tree.dispatch({.kind = input::Kind.TEXT_BOUNDARY})!!, "Dead-key boundary is a keyboard lifecycle event, not text/activation");
    (void)map.clear()!!;
    input::bindings::Stroke[2] keys = {{input::Key.K, input::CONTROL}, {input::Key.F5, (input::Modifiers)0}};
    (void)map.bind_sequence(keys[..], (ui::Action)1)!!;
    input::Event prefix = {.kind = input::Kind.KEY_DOWN, .key = input::Key.K, .modifiers = input::CONTROL};
    tree.key_chords(&map, prefix, 1, batch)!!;
    tree.key_chords(&map, event, 2, batch)!!;
    check(batch.cancelled && tree.chord_wait(2)!! == uint::max,
        "Native character preference retires an existing prefix without consuming its key");
    tree.key_chords(&map, prefix, 3, batch)!!;
    (void)tree.dispatch({.kind = input::Kind.CANCEL})!!;
    check(tree.chord_wait(4)!! == uint::max, "Direct default cancellation also retires pending input");
    tree.close()!!; app.close()!!;
    io::printn("Key text value checks passed: copied UTF8, typed tickets, malformed/capacity/placement rejection and native-character preference gates");
}

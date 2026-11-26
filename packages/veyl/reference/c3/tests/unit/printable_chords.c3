module printable_chord_checks;
import input, input::bindings, ui, ui::elements, gpui, text::editing, text::composition, std::io, libc;
alias el = module ui::elements;
alias b = module input::bindings;
alias edit = module text::editing;
const A = (ui::Action)1;
const B = (ui::Action)2;
const G = (b::Stroke){input::Key.G, (input::Modifiers)0};
const H = (b::Stroke){input::Key.H, (input::Modifiers)0};
const X = (b::Stroke){input::Key.X, (input::Modifiers)0};
ulong now, serial;
el::ChordResult* batch;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("PRINTABLE CHORD CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn input::Event paired(b::Stroke stroke, String value, bool repeat = false) =>
    {.kind = input::Kind.KEY_DOWN, .key = stroke.key, .modifiers = stroke.modifiers, .repeat = repeat,
     .key_text = input::key_text(input::KeyTextMode.PREVIEW, value)!!, .key_ticket = {1, ++serial}};
fn el::ChordResult* resolve(el::Tree* tree, b::Keymap* map, input::Event event)
{
    tree.key_chords(map, event, ++now, batch)!!; return batch;
}
fn el::ChordResult* expire(el::Tree* tree, b::Keymap* map)
{
    now += 1000; tree.expire_chords(map, now, batch)!!; return batch;
}
fn void replay(edit::History* history, edit::Buffer* value)
{
    foreach (item : batch.storage[:batch.count])
    {
        if (item.kind != el::ChordKind.INPUT) continue;
        input::Event event = item.key.event();
        check(event.valid() && !event.key_ticket.present(), "Replay cannot retain native acknowledgement authority");
        (void)history.dispatch(value, event, true)!!;
    }
}
fn void matching(el::Tree* tree, edit::History* history)
{
    edit::Buffer value = edit::buffer("")!!;
    b::Keymap map; b::Stroke[2] keys = {G, H};
    (void)map.bind_sequence(keys[..], B)!!;
    input::Event first = paired(G, "g");
    check(resolve(tree, &map, first).pending && !history.dispatch(&value, first, true)!!.changed(),
        "A consumed preview stays metadata and does not edit text");
    first.key_text.storage[0] = 'z';
    (void)resolve(tree, &map, {.kind = input::Kind.KEY_UP, .key = G.key});
    check(resolve(tree, &map, paired(H, "h")).count == 1 && batch.storage[0].kind == el::ChordKind.COMMAND,
        "Paired printable strokes complete a command without replay text");
    el::KeyMatch matched = batch.storage[0].command;
    check(matched.paired_mask == 3 && tree.binding_route(&map, matched)!!.action == B && value.value()!! == "",
        "Command routes carry evidence for every printable stroke");
    matched.paired_mask = 1;
    check(@fault_is(tree.binding_route(&map, matched), el::STALE_ROUTE), "Missing printable proof rejects delayed delivery");
    (void)resolve(tree, &map, paired(G, "g"));
    (void)resolve(tree, &map, {.kind = input::Kind.KEY_UP, .key = G.key});
    check(expire(tree, &map).count == 2, "Timeout replays down and release");
    replay(history, &value);
    check(value.value()!! == "g", "Timeout inserts the admitted literal once");
    (void)history.undo(&value)!!;
    check(value.value()!! == "", "One replayed key is one undo edit");
    history.clear();
    (void)resolve(tree, &map, paired(G, "g"));
    input::Event current = paired(X, "x");
    check(resolve(tree, &map, current).retry, "Mismatch defers its new printable event");
    replay(history, &value);
    check(!resolve(tree, &map, current).consumed, "Unbound current preview is passed for native translation");
    check(!history.dispatch(&value, current, true)!!.changed() && value.value()!! == "g", "Unbound preview is not inserted prematurely");
    (void)history.dispatch(&value, {.kind = input::Kind.TEXT, .scalar = (input::Scalar)'x'}, true)!!;
    check(value.value()!! == "gx", "Native passed text follows replay without duplication");
    input::Event preferred = paired({input::Key.A, input::CONTROL}, "å");
    preferred.key_text.mode = input::KeyTextMode.PREFER_CHARACTER;
    check(!history.dispatch(&value, preferred, true)!!.changed() && value.selection()!!.anchor == value.length,
        "Character-preferred key does not run the default select-all command");
    history.clear();
    map = {}; (void)map.bind(G, A, (b::Context)0, true)!!;
    check(resolve(tree, &map, paired(G, "g", true)).count == 1 &&
        tree.binding_route(&map, batch.storage[0].command)!!.action == A,
        "Fresh repeatable printable command retains preview evidence");
}
fn void unicode_and_fallback(el::Tree* tree, edit::History* history)
{
    edit::Buffer value = edit::buffer("")!!;
    b::Keymap map; b::Stroke[3] keys = {G, H, X};
    (void)map.bind(G, A)!!; (void)map.bind_sequence(keys[..], B)!!;
    (void)resolve(tree, &map, paired(G, "g"));
    input::Event literal = paired(H, "é😀");
    (void)resolve(tree, &map, literal); literal.key_text.storage[0] = 'x';
    (void)resolve(tree, &map, {.kind = input::Kind.KEY_UP, .key = H.key});
    (void)expire(tree, &map);
    check(batch.count == 3 && batch.storage[0].kind == el::ChordKind.COMMAND && batch.storage[0].command.action == A &&
        batch.storage[1].key.text.value()!! == "é😀", "Fallback consumes its own literal and preserves copied Unicode suffix bytes");
    replay(history, &value);
    check(value.value()!! == "é😀", "Multi-scalar text replays as one owned key value");
    (void)history.undo(&value)!!;
    check(value.value()!! == "", "Unicode replay remains one undo edit"); history.clear();
    map = {}; (void)map.bind_sequence(keys[:2], B)!!;
    (void)resolve(tree, &map, paired(G, "g"));
    (void)resolve(tree, &map, paired(G, "G", true));
    (void)expire(tree, &map); replay(history, &value);
    check(value.value()!! == "gG", "Repeat packets preserve their own preview, including changed lock-state text"); history.clear();
}
fn void text_boundaries(el::Tree* tree, edit::History* history)
{
    edit::Buffer value = edit::buffer("")!!;
    b::Keymap map; b::Stroke[2] keys = {G, H}; (void)map.bind_sequence(keys[..], B)!!;
    (void)resolve(tree, &map, paired(G, "g"));
    input::Event text = {.kind = input::Kind.TEXT, .scalar = (input::Scalar)'!'};
    check(resolve(tree, &map, text).retry, "Independent text resolves prior owned literal before normal dispatch");
    replay(history, &value);
    check(!resolve(tree, &map, text).consumed, "Independent text is not captured by a key shortcut");
    (void)history.dispatch(&value, text, true)!!;
    check(value.value()!! == "g!", "Unrelated text remains after the replayed prefix");
    value = edit::buffer("")!!; history.clear();
    (void)resolve(tree, &map, paired(G, "g"));
    input::Event preferred = paired(H, "^"); preferred.key_text.mode = input::KeyTextMode.PREFER_CHARACTER;
    check(resolve(tree, &map, preferred).retry, "Character-preferred key first restores the buffered literal");
    replay(history, &value);
    check(!resolve(tree, &map, preferred).consumed && value.value()!! == "g", "Preferred key stays on its native path without losing the prefix");
    (void)resolve(tree, &map, paired(G, "g"));
    (void)map.bind({input::Key.K, input::CONTROL}, A)!!;
    preferred.key = input::Key.K; preferred.modifiers = input::CONTROL;
    check(!resolve(tree, &map, preferred).consumed && batch.cancelled,
        "Map cancellation cannot turn character-preferred input into a fresh command");
    value = edit::buffer("")!!; history.clear();
    (void)resolve(tree, &map, paired(G, "g"));
    input::Event start = {.kind = input::Kind.COMPOSITION_START};
    check(resolve(tree, &map, start).retry, "Composition start waits for owned literal replay");
    replay(history, &value);
    check(!resolve(tree, &map, start).consumed, "Composition start then enters its normal controller path");
    composition::Session session; session.begin(&value)!!; session.update(&value, "に", 3, 3)!!;
    composition::Preview preview = session.preview(&value)!!;
    check(preview.value()!! == "gに", "Composition captures the buffer after replay");
    (void)session.commit(&value, history, "日")!!; (void)history.undo(&value)!!;
    check(value.value()!! == "g", "Composition undo does not remove the prior replayed key"); history.clear();
}
fn void capacity_and_output(el::Tree* tree)
{
    b::Keymap map; b::Stroke[2] keys = {G, H}; (void)map.bind_sequence(keys[..], A)!!;
    char[input::KEY_TEXT_LIMIT] source;
    foreach (&byte : source) *byte = 'q';
    input::Event first = paired(G, (String)source[..]);
    (void)resolve(tree, &map, first);
    source[0] = 'z';
    for (uint i = 1; i < el::CHORD_PACKETS; i++) (void)resolve(tree, &map, paired(G, first.key_text.value()!!, true));
    batch.count = 1; batch.storage[0].key.key = input::Key.F24;
    check(@fault_is(tree.key_chords(&map, first, ++now, null), input::INVALID_EVENT) && batch.count == 1,
        "Null output rejects before pending-state mutation");
    input::Event repeat = first; repeat.repeat = true;
    check(@fault_is(tree.key_chords(&map, repeat, ++now, batch), input::OVERFLOW) && batch.count == 1 && batch.storage[0].key.key == input::Key.F24,
        "Queue overflow preserves both caller output and pending copied data");
    (void)expire(tree, &map);
    check(batch.count == el::CHORD_PACKETS && batch.storage[0].key.text.length == input::KEY_TEXT_LIMIT &&
        batch.storage[batch.count - 1].key.text.storage[0] == 'q', "Maximum copied text packet queue replays without stack amplification or source aliasing");
    input::Event event = batch.storage[0].key.event();
    check(event.key_text.mode == input::KeyTextMode.REPLAY && !event.key_ticket.present(), "Replay carries text but no native ticket");
    (void)resolve(tree, &map, event);
    check(!batch.consumed && !batch.pending, "Replay cannot start another printable chord");
}
fn void run()
{
    batch = mem::new(el::ChordResult); defer mem::free(batch);
    edit::History* history = mem::new(edit::History); defer mem::free(history);
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    tree.@frame({0, 0, 100, 50}, el::box((el::Key)1, 0).column(0, 0).on_action(A).on_action(B); el::Frame f) { f.finish()!!; }!!;
    matching(&tree, history); unicode_and_fallback(&tree, history); text_boundaries(&tree, history); capacity_and_output(&tree);
    tree.close()!!; app.close()!!;
    io::printn("Printable chord checks passed: preview proof, Unicode/repeat replay and undo, matched suppression, deferred native text/IME intent, caller-owned output atomicity and maximum copied packet capacity");
}

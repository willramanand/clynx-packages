module tree_chord_checks;
import ui, input, input::bindings, gpui, std::io, libc;
import ui::elements @public;
alias el = module ui::elements;
alias b = module input::bindings;
const ROOT = (el::Key)1;
const A = (ui::Action)1;
const B = (ui::Action)2;
const K = (b::Stroke){input::Key.K, input::CONTROL};
const R = (b::Stroke){input::Key.R, input::CONTROL};
// One caller-owned heap result reused between assertions, not a large value return.
el::ChordResult* batch;
fn el::ChordResult*? resolve(el::Tree* tree, b::Keymap* map, input::Event event, ulong now, bool composing = false)
{
    tree.key_chords(map, event, now, batch, composing)!; return batch;
}
fn el::ChordResult*? expire(el::Tree* tree, b::Keymap* map, ulong now, bool composing = false)
{
    tree.expire_chords(map, now, batch, composing)!; return batch;
}
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("TREE CHORD CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn input::Event down(b::Stroke stroke, bool repeat = false) =>
    {.kind = input::Kind.KEY_DOWN, .key = stroke.key, .modifiers = stroke.modifiers, .repeat = repeat};
fn input::Event up(b::Stroke stroke) => {.kind = input::Kind.KEY_UP, .key = stroke.key, .modifiers = stroke.modifiers};
fn void build(el::Tree* tree, bool commit = true, b::Context context = (b::Context)1, bool enabled = true)
{
    tree.@frame({0, 0, 100, 70}, el::box(ROOT, 0).column(0, 0).key_context(context).on_action(A).on_action(B); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)2, 25).on_click(A).enabled(enabled))!!;
        (void)f.add(f.root()!!, el::box((el::Key)3, 25).on_click(B))!!;
        f.layout()!!; f.prepaint()!!; f.paint()!!;
        if (commit) f.commit()!!;
    }!!;
}
fn el::ElementId target(el::Tree* tree, el::Key key)
{
    el::Key[2] path = {ROOT, key}; return tree.find(path[..])!!;
}
fn void focus_and_commands(el::Tree* tree)
{
    build(tree); tree.focus(target(tree, (el::Key)2))!!;
    input::Event preferred = {.kind = input::Kind.KEY_DOWN, .key = input::Key.SPACE,
        .key_text = input::key_text(input::KeyTextMode.PREFER_CHARACTER, " ")!!, .key_ticket = {1, 1}};
    (void)tree.dispatch(preferred)!!;
    check(!tree.dispatch({.kind = input::Kind.KEY_UP, .key = input::Key.SPACE})!!,
        "Character-preferred key cannot arm default Space activation");
    b::Keymap map;
    b::Stroke[2] keys = {K, R};
    (void)map.bind_sequence(keys[..], B, (b::Context)1)!!;
    check(resolve(tree, &map, down(K), 0)!!.pending && tree.chord_wait(10)!! == 990, "Prefix captures focused committed context and deadline");
    build(tree);
    check(tree.chord_wait(20)!! == 980, "Ordinary committed rebuild retains a matching pending target/context");
    build(tree, false, (b::Context)99);
    check(tree.chord_wait(30)!! == 970, "Aborted context changes do not cancel pending input");
    check(resolve(tree, &map, up(K), 31)!!.consumed, "Pending prefix owns its release packet");
    el::ChordResult* result = resolve(tree, &map, down(R), 32)!!;
    check(result.consumed && result.count == 1 && result.storage[0].kind == el::ChordKind.COMMAND && result.storage[0].command.action == B,
        "Completed chord admits one contextual command");
    el::KeyMatch matched = result.storage[0].command;
    check(tree.binding_route(&map, matched)!!.action == B && tree.chord_wait(32)!! == uint::max, "Command revalidates and pending wait retires");
    tree.window_focus(false)!!; tree.window_focus(true)!!;
    check(@fault_is(tree.binding_route(&map, matched), el::STALE_ROUTE), "Blur/refocus cannot revive an old delivered match");
    result = resolve(tree, &map, down(K), 40)!!;
    tree.focus(target(tree, (el::Key)3))!!; tree.focus(target(tree, (el::Key)2))!!;
    check(tree.chord_wait(41)!! == uint::max && !resolve(tree, &map, down(R), 41)!!.consumed, "Focus out/back discards buffered chord authority");
    (void)resolve(tree, &map, down(K), 50)!!;
    build(tree, true, (b::Context)2);
    check(tree.chord_wait(51)!! == uint::max, "Committed context change retires pending input immediately");
    build(tree);
    (void)resolve(tree, &map, down(K), 60)!!;
    build(tree, true, (b::Context)1, false);
    check(!tree.focused()!!.slot && tree.chord_wait(61)!! == uint::max, "Disabling the focused target retires pending input");
    build(tree); tree.focus(target(tree, (el::Key)2))!!;
    (void)resolve(tree, &map, down(K), 70)!!;
    result = resolve(tree, &map, {.kind = input::Kind.COMPOSITION_START}, 71)!!;
    check(result.cancelled && !result.consumed && tree.chord_wait(71)!! == uint::max, "Composition event cancels before normal IME dispatch");
    (void)resolve(tree, &map, down(K), 80)!!;
    tree.invalidate_layout()!!; build(tree);
    check(tree.chord_wait(81)!! == uint::max, "Resize/layout invalidation cancels pending input");
}
fn void replay_and_focus(el::Tree* tree)
{
    build(tree); tree.focus(target(tree, (el::Key)2))!!;
    b::Keymap map;
    b::Stroke tab = {input::Key.TAB, (input::Modifiers)0};
    b::Stroke enter = {input::Key.ENTER, (input::Modifiers)0};
    b::Stroke f5 = {input::Key.F5, (input::Modifiers)0};
    b::Stroke f6 = {input::Key.F6, (input::Modifiers)0};
    b::Stroke[2] keys = {tab, f5};
    (void)map.bind_sequence(keys[..], A)!!;
    check(resolve(tree, &map, down(tab), 100)!!.pending, "Tab can be a nontext chord prefix");
    (void)resolve(tree, &map, down(tab, true), 101)!!;
    (void)resolve(tree, &map, up(tab), 102)!!;
    el::ChordResult* result = resolve(tree, &map, down(enter), 103)!!;
    check(result.retry && result.consumed && result.count == 3 && result.storage[0].key.kind == input::Kind.KEY_DOWN &&
        result.storage[1].key.repeat && result.storage[2].key.kind == input::Kind.KEY_UP,
        "Failed prefix returns original down/repeat/up order before retrying current input");
    foreach (item : result.storage[:result.count]) (void)tree.dispatch(item.key.event())!!;
    check(tree.focused()!!.equals(target(tree, (el::Key)3)), "Replayed Tab moves focus once; repeat does not duplicate traversal");
    result = resolve(tree, &map, down(enter), 103)!!;
    check(!result.consumed && !result.retry, "Current Enter is rematched only after replay changed focus");
    (void)tree.dispatch(down(enter))!!;
    check(tree.dispatch(up(enter))!! == B, "Enter down/up activates the newly focused control without a stuck arm");
    tree.focus(target(tree, (el::Key)2))!!;
    map = {};
    b::Stroke[3] overlapping = {enter, f5, f6};
    (void)map.bind_sequence(overlapping[..], B)!!;
    (void)resolve(tree, &map, down(enter), 110)!!;
    (void)resolve(tree, &map, down(f5), 111)!!;
    (void)resolve(tree, &map, up(enter), 112)!!;
    (void)resolve(tree, &map, up(f5), 113)!!;
    result = expire(tree, &map, 1111)!!;
    check(result.count == 4 && result.storage[0].key.key == input::Key.ENTER && result.storage[1].key.key == input::Key.F5 &&
        result.storage[2].key.kind == input::Kind.KEY_UP && result.storage[2].key.key == input::Key.ENTER,
        "Overlapping held keys preserve actual event order, rather than regrouping releases by stroke");
    uint activations = 0;
    foreach (item : result.storage[:result.count]) { if (tree.dispatch(item.key.event())!! == A) activations++; }
    check(activations == 1, "Replayed overlapping Enter lifecycle activates exactly once");
}
fn void fallback_and_guards(el::Tree* tree)
{
    build(tree); tree.focus(target(tree, (el::Key)2))!!;
    b::Keymap map;
    b::Stroke f5 = {input::Key.F5, (input::Modifiers)0};
    b::Stroke f6 = {input::Key.F6, (input::Modifiers)0};
    b::Stroke[3] keys = {K, f5, f6};
    (void)map.bind(K, A)!!; (void)map.bind_sequence(keys[..], B)!!;
    (void)resolve(tree, &map, down(K), 1200)!!;
    (void)resolve(tree, &map, up(K), 1201)!!;
    (void)resolve(tree, &map, down(f5), 1202)!!;
    (void)resolve(tree, &map, up(f5), 1203)!!;
    el::ChordResult* result = expire(tree, &map, 2202)!!;
    check(result.count == 3 && result.storage[0].kind == el::ChordKind.COMMAND && result.storage[0].command.action == A &&
        result.storage[1].key.key == input::Key.F5 && result.storage[2].key.kind == input::Kind.KEY_UP,
        "Fallback consumes only its own key packets and precedes unmatched suffix replay");
    check(tree.binding_route(&map, result.storage[0].command)!!.action == A && !expire(tree, &map, 2202)!!.count,
        "Timeout fallback routes once per resolver value");
    b::Stroke[2] text_keys = {K, {input::Key.A, (input::Modifiers)0}};
    map = {}; (void)map.bind_sequence(text_keys[..], B)!!;
    check(resolve(tree, &map, down(K), 2210)!!.pending, "Nontext prefix can await a future paired printable key");
    result = resolve(tree, &map, down({input::Key.A, (input::Modifiers)0}), 2211)!!;
    check(result.retry && result.count == 1 && result.storage[0].key.key == input::Key.K,
        "An uncorrelated printable key resolves the prefix before ordinary text handling");
    check(!resolve(tree, &map, down({input::Key.A, (input::Modifiers)0}), 2211)!!.consumed,
        "Uncorrelated printable input cannot complete a chord");
    map = {}; (void)map.bind_sequence(keys[..], B)!!;
    (void)resolve(tree, &map, down(K), 2220)!!;
    check(@fault_is(resolve(tree, &map, down(f5), 2219), b::INVALID_CLOCK) && tree.chord_wait(2220)!! == 1000,
        "Invalid clock preserves buffered packets and deadline");
    check(@fault_is(resolve(tree, null, down(f5), 2221), b::INVALID_MAP), "Null map rejects without mutation");
    check(resolve(tree, &map, down(f5), 2221)!!.pending, "Pending input survives invalid map admission");
    (void)tree.cancel_chords()!!;
    (void)resolve(tree, &map, down(K), 2230)!!;
    b::Keymap changed = map; changed.entries[0].action = A;
    result = resolve(tree, &changed, down(f5), 2231)!!;
    check(result.cancelled && !result.consumed && !result.count, "Same-revision map replacement discards old key packets");
    (void)resolve(tree, &map, down(K), 2240)!!;
    for (uint i = 1; i < el::CHORD_PACKETS; i++) (void)resolve(tree, &map, down(K, true), 2240)!!;
    check(@fault_is(resolve(tree, &map, down(K, true), 2240), input::OVERFLOW), "Bounded replay queue rejects excess repeat atomically");
    result = expire(tree, &map, 3240)!!;
    check(result.count == el::CHORD_PACKETS && result.storage[0].key.repeat == false && result.storage[result.count - 1].key.repeat,
        "Replay exhaustion preserves the exact previously admitted packet sequence");
    (void)resolve(tree, &map, down(K), 3250)!!;
    b::Stroke plain_k = {input::Key.K, (input::Modifiers)0};
    result = resolve(tree, &map, down(plain_k, true), 3251)!!;
    check(result.retry && result.count == 1 && result.storage[0].key.modifiers == input::CONTROL,
        "A repeated key with changed modifiers resolves the old prefix before ordinary text input");
    check(!resolve(tree, &map, down(plain_k, true), 3251)!!.consumed, "Fresh printable repeat stays on the text path");
    (void)resolve(tree, &map, down(K), 3260)!!;
    (void)tree.key(input::Key.LEFT, true)!!;
    check(tree.chord_wait(3261)!! == uint::max, "Direct default key dispatch also retires bypassed pending input");
    (void)map.bind(f5, A)!!;
    (void)resolve(tree, &map, down(K), 3270)!!;
    el::KeyMatch legacy = tree.key_binding(&map, down(f5))!!;
    check(tree.chord_wait(3271)!! == uint::max && tree.binding_route(&map, legacy)!!.action == A,
        "Legacy single-key consumption retires a pending chord before admitting its own match");
}
fn void generation_exhaustion(el::Tree* tree)
{
    b::Keymap map; (void)map.bind({input::Key.F5, (input::Modifiers)0}, A)!!;
    tree.state.binding_generation = ulong::max;
    el::KeyMatch matched = tree.key_binding(&map, down({input::Key.F5, (input::Modifiers)0}))!!;
    check(tree.binding_route(&map, matched)!!.action == A, "Last generation remains usable before retirement");
    (void)tree.cancel_chords()!!;
    check(@fault_is(tree.binding_route(&map, matched), el::STALE_ROUTE) && @fault_is(tree.chord_wait(4000), el::GENERATION_EXHAUSTED) &&
        @fault_is(tree.key_binding(&map, down({input::Key.F5, (input::Modifiers)0})), el::GENERATION_EXHAUSTED),
        "Generation exhaustion latches instead of wrapping stale match authority");
}
fn void run()
{
    batch = mem::new(el::ChordResult); defer mem::free(batch);
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    focus_and_commands(&tree); replay_and_focus(&tree); fallback_and_guards(&tree); generation_exhaustion(&tree);
    tree.close()!!; app.close()!!;
    io::printn("Tree chord checks passed: retained keyed contexts, lifecycle retirement, ordered down/up/repeat replay, deferred focus-aware retry, fallback routes, text gates and atomic capacity/clock/map failures");
}

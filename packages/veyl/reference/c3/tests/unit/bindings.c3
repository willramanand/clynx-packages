module binding_checks;
import input, input::bindings, ui, ui::elements, gpui, std::io, libc;
alias b = module input::bindings;
alias el = module ui::elements;
const A = (ui::Action)1;
const B = (ui::Action)2;
const C = (ui::Action)3;
const D = (ui::Action)4;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("BINDING CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn input::Event key(input::Key value, input::Modifiers modifiers = (input::Modifiers)0, bool repeat = false) =>
    {.kind = input::Kind.KEY_DOWN, .key = value, .modifiers = modifiers, .repeat = repeat};
fn void maps()
{
    b::Keymap map;
    b::Stroke f5 = {input::Key.F5, (input::Modifiers)0};
    b::Context[2] contexts = {(b::Context)10, (b::Context)20};
    check(!map.match(f5)!!.consumed, "Empty key map leaves input unconsumed");
    (void)map.bind(f5, A)!!;
    (void)map.bind(f5, B, contexts[0])!!;
    (void)map.bind(f5, C, contexts[1])!!;
    check(map.match(f5, contexts[..])!!.action == C && map.match(f5, contexts[:1])!!.action == B && map.match(f5)!!.action == A,
        "Nearest active context overrides ancestors and global fallback");
    b::Keymap copied = map;
    ulong revision = map.revision;
    check(map.bind(f5, D, contexts[1])!! && map.count == 3 && map.revision == revision + 1,
        "Replacing a contextual stroke is one versioned update without growing the map");
    check(copied.match(f5, contexts[..])!!.action == C && map.match(f5, contexts[..])!!.action == D, "Copied maps own independent binding values");
    revision = map.revision;
    check(!map.bind(f5, D, contexts[1])!! && map.revision == revision, "Identical registration is a revision-preserving no-op");
    check(map.match(f5, contexts[..], true)!!.consumed && !map.match(f5, contexts[..], true)!!.action, "Nonrepeatable binding consumes repeats without another action");
    (void)map.bind(f5, D, contexts[1], true)!!;
    check(map.match(f5, contexts[..], true)!!.action == D, "Explicit repeat policy allows repeat actions");
    (void)map.unbind(f5, contexts[1])!!;
    check(map.match(f5, contexts[..])!!.action == B, "Removing local binding exposes ancestor fallback");
    revision = map.revision;
    check(!map.unbind(f5, (b::Context)99)!! && map.revision == revision, "Absent removal does not change version");
    (void)map.bind({input::Key.R, input::CONTROL}, C)!!;
    check(!map.match({input::Key.R, input::CONTROL | input::SHIFT})!!.consumed, "Modifier matching is exact");
    check(@fault_is(map.bind({input::Key.NONE, (input::Modifiers)0}, A), b::INVALID_BINDING) &&
        @fault_is(map.bind(f5, (ui::Action)0), b::INVALID_BINDING), "Invalid binding admission rejects before mutation");
    b::Context[17] too_long;
    check(@fault_is(map.match(f5, too_long[..]), b::INVALID_BINDING), "Context path capacity checked before matching");
    check(map.clear()!! && !map.count && !map.clear()!!, "Clearing values is explicit and empty clear is a no-op");
    for (uint i = 0; i < b::LIMIT; i++) (void)map.bind(f5, A, (b::Context)(i + 1))!!;
    revision = map.revision;
    check(@fault_is(map.bind(f5, B, (b::Context)99), b::CAPACITY) && map.count == b::LIMIT && map.revision == revision, "Full map rejects new registration atomically");
    check(map.bind(f5, B, (b::Context)1)!! && map.count == b::LIMIT, "A full map still permits replacement");
    map.revision = ulong::max;
    check(!map.bind(f5, B, (b::Context)1)!! && @fault_is(map.bind(f5, C, (b::Context)1), b::REVISION_EXHAUSTED) &&
        @fault_is(map.unbind(f5, (b::Context)1), b::REVISION_EXHAUSTED) && @fault_is(map.clear(), b::REVISION_EXHAUSTED), "Revision exhaustion preserves existing values, including no-op behavior");
    map.count = b::LIMIT + 1;
    check(@fault_is(map.match(f5), b::INVALID_MAP), "Forged map count rejects before array access");
    map = {}; (void)map.bind(f5, A)!!;
    map.entries[1] = map.entries[0]; map.count = 2;
    check(@fault_is(map.match(f5), b::INVALID_MAP), "Forged duplicate bindings cannot silently change precedence");
}
fn void? build(el::Tree* tree, bool commit = true, b::Context leaf_context = (b::Context)3, bool middle_enabled = true, bool include_leaf = true)
{
    tree.@frame({0, 0, 100, 150}, el::box((el::Key)1, 0).column(0, 0).key_context((b::Context)1)
        .on_action(A).on_action(B).on_action(C).on_action(D); el::Frame frame)
    {
        el::Node middle = frame.add(frame.root()!, el::box((el::Key)2, 60).column(0, 0).key_context((b::Context)2).enabled(middle_enabled))!;
        if (include_leaf) (void)frame.add(middle, el::box((el::Key)3, 24).on_click((ui::Action)9).key_context(leaf_context))!;
        (void)frame.add(frame.root()!, el::box((el::Key)4, 20).on_click((ui::Action)9).key_context((b::Context)4))!;
        frame.layout()!; frame.prepaint()!; frame.paint()!;
        if (commit) frame.commit()!;
    }!;
}
fn el::ElementId? leaf(el::Tree* tree)
{
    el::Key[3] path = {(el::Key)1, (el::Key)2, (el::Key)3}; return tree.find(path[..]);
}
fn void trees()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!; build(&tree)!!;
    el::ElementId origin = leaf(&tree)!!; tree.focus(origin)!!;
    b::Keymap map;
    b::Stroke f5 = {input::Key.F5, (input::Modifiers)0};
    (void)map.bind(f5, A)!!; (void)map.bind(f5, B, (b::Context)1)!!;
    check(@fault_is(tree.key_binding(null, key(input::Key.F5)), b::INVALID_MAP), "Nullable tree adapter rejects absent map before reference-method access");
    (void)map.bind(f5, C, (b::Context)2)!!; (void)map.bind(f5, D, (b::Context)3)!!;
    b::ContextPath contexts = tree.key_contexts(origin)!!;
    check(contexts.count == 3 && contexts.storage[0] == (b::Context)1 && contexts.storage[2] == (b::Context)3, "Committed context path follows logical ancestry");
    el::KeyMatch matched = tree.key_binding(&map, key(input::Key.F5))!!;
    check(matched.consumed && matched.action == D && matched.origin.equals(origin), "Closest context resolves a command for the focused target");
    el::ActionRoute route = tree.binding_route(&map, matched)!!;
    check(tree.next_action(&route)!!.entry.action == D, "Matched command enters the committed action route");
    build(&tree, false, (b::Context)99)!!;
    check(tree.binding_route(&map, matched)!!.action == D, "Aborted context rebuild preserves an admitted match");
    build(&tree, true, (b::Context)0)!!;
    check(@fault_is(tree.binding_route(&map, matched), el::STALE_ROUTE), "A committed context rebuild rejects an old match");
    matched = tree.key_binding(&map, key(input::Key.F5))!!;
    check(matched.action == C, "Removing local context reveals the parent binding");
    el::Key[2] sibling = {(el::Key)1, (el::Key)4};
    tree.focus(tree.find(sibling[..])!!)!!;
    check(@fault_is(tree.binding_route(&map, matched), el::STALE_ROUTE), "Focus movement before delivery invalidates a key match");
    check(tree.key_binding(&map, key(input::Key.F5))!!.action == B, "Sibling context cannot inherit a different branch's parent binding");
    tree.focus(origin)!!;
    matched = tree.key_binding(&map, key(input::Key.F5))!!;
    (void)map.bind(f5, D, (b::Context)2)!!;
    check(@fault_is(tree.binding_route(&map, matched), el::STALE_ROUTE), "Map replacement before delivery invalidates the match");
    matched = tree.key_binding(&map, key(input::Key.F5))!!;
    check(!tree.key_binding(&map, key(input::Key.F5), true)!!.consumed &&
        @fault_is(tree.binding_route(&map, matched, true), el::STALE_ROUTE), "Composition prevents both binding admission and delayed delivery");
    el::KeyMatch repeated = tree.key_binding(&map, key(input::Key.F5, (input::Modifiers)0, true))!!;
    check(repeated.consumed && !repeated.action, "Held nonrepeatable shortcut is consumed without repeating the command");
    (void)tree.key(input::Key.ENTER, true)!!;
    (void)tree.key_binding(&map, key(input::Key.F5))!!;
    check(tree.key(input::Key.ENTER, false)!! == (ui::Action)0, "Shortcut consumption cancels a previously armed activation");
    (void)tree.pointer({2, 2, true, false, true, false})!!;
    (void)tree.key_binding(&map, key(input::Key.F5))!!;
    check(tree.pointer({2, 2, false, true, false, false})!! == (ui::Action)0, "Shortcut consumption cancels a held pointer action too");
    (void)map.bind({input::Key.A, (input::Modifiers)0}, A)!!;
    (void)map.bind({input::Key.I, input::CONTROL | input::ALT}, A)!!;
    check(!tree.key_binding(&map, key(input::Key.A))!!.consumed && !tree.key_binding(&map, key(input::Key.I, input::CONTROL | input::ALT))!!.consumed,
        "Conservative printable/AltGr gate leaves possible text delivery untouched");
    (void)map.bind({input::Key.I, input::CONTROL}, A)!!;
    check(tree.key_binding(&map, key(input::Key.I, input::CONTROL))!!.action == A, "Control-letter command is admitted separately from text");
    matched = tree.key_binding(&map, key(input::Key.F5))!!;
    tree.window_focus(false)!!;
    check(!tree.key_binding(&map, key(input::Key.F5))!!.consumed && @fault_is(tree.binding_route(&map, matched), el::STALE_ROUTE), "Blur prevents admission and stale command delivery");
    tree.window_focus(true)!!;
    check(@fault_is(tree.binding_route(&map, matched), el::STALE_ROUTE), "Blur/refocus cannot revive an earlier single-key match");
    tree.invalidate_layout()!!;
    check(@fault_is(tree.key_binding(&map, key(input::Key.F5)), el::STALE_LAYOUT), "Dirty geometry cannot supply a key context");
    build(&tree, true, (b::Context)0, false)!!;
    check(tree.key_binding(&map, key(input::Key.F5))!!.action == B, "Disabled context registration is omitted from matching");
    tree.close()!!; app.close()!!;
}
fn void run()
{
    maps(); trees();
    io::printn("Binding checks passed: copied/versioned maps, scope precedence, repeat, atomic capacity, context publication, stale handoff and text/composition/activation guards");
}

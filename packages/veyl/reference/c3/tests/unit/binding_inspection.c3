module binding_inspection_checks;
import input, input::bindings, input::context, ui, ui::elements, gpui, std::io, libc;
alias b = module input::bindings;
alias kc = module input::context;
alias el = module ui::elements;
const A = (ui::Action)1;
const B = (ui::Action)2;
const C = (ui::Action)3;
const F5 = (b::Stroke){input::Key.F5, (input::Modifiers)0};
const K = (b::Stroke){input::Key.K, input::CONTROL};
const R = (b::Stroke){input::Key.R, input::CONTROL};
b::NamedKeymap* map;
b::ScopePath* scopes;
b::ResolvedKeymap* resolved;
b::BindingList* list;
el::ChordResult* batch;
ulong now;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("BINDING INSPECTION CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void add(b::Stroke[] keys, ui::Action action, String condition = "", b::RuleKind kind = b::RuleKind.ACTION, uint source = 0)
{
    (void)map.add_binding(keys, {.action = action, .condition = condition, .kind = kind, .source = source})!!;
}
fn void cover(String left, String right, bool expected)
{
    kc::Predicate a = kc::parse_predicate(left)!!; kc::Predicate b = kc::parse_predicate(right)!!;
    check(a.is_superset(&b)!! == expected, "Pinned structural context coverage");
}
fn void coverage()
{
    cover("Editor", "Editor", true); cover("Editor", "Workspace", false);
    cover("Editor", "Editor && mode == full", true); cover("Editor", "mode == full && Editor", true);
    cover("Editor && mode == full", "Editor", false);
    cover("Editor", "Workspace > Editor", true); cover("Editor", "Editor > Menu", false);
    cover("A || B || C", "B", true); cover("A || B || C", "D", false);
    cover("mode == full", "Editor && mode == full", true);
    cover("!Editor", "!Editor && Workspace", true);
    cover("A && B", "B && A", false);
    cover("A || B", "C && (A || B)", false);
    // The last two demonstrate the upstream heuristic rather than a complete
    // Boolean implication solver. Preserve bindings when coverage is not proven.
    kc::Predicate predicate = kc::parse_predicate("Editor")!!;
    check(@fault_is(predicate.is_superset(null), kc::INVALID_PREDICATE), "Null coverage operand rejects before reference-method use");
    kc::Predicate invalid = kc::parse_predicate("!Editor")!!; invalid.nodes[invalid.root].left = invalid.root;
    check(@fault_is(predicate.is_superset(&invalid), kc::INVALID_PREDICATE), "Cyclic coverage operand rejects before recursion");
    char[160] source; uint length = 0;
    for (uint i = 0; i < 32; i++)
    {
        if (i) { source[length++] = ' '; source[length++] = '|'; source[length++] = '|'; source[length++] = ' '; }
        source[length++] = 'A';
    }
    kc::Predicate a = kc::parse_predicate((String)source[:length])!!;
    foreach (&node : a.nodes[:a.count]) { if (node.operation == kc::Operation.OR) node.right = node.left; }
    kc::Predicate b = a;
    check(a.valid() && a.is_superset(&b)!!, "Memoized coverage handles maximum shared subtrees without exponential expansion");
    foreach (&byte : b.source[:b.length]) { if (*byte == 'A') *byte = 'B'; }
    check(!a.is_superset(&b)!!, "Memoized nonmatching shared-subtree coverage also terminates");
}
fn void context(bool menu = false)
{
    scopes.count = 2;
    scopes.storage[0] = {.named = kc::parse_context("Workspace")!!, .has_named = true};
    scopes.storage[1] = {.named = kc::parse_context(menu ? "Editor menu" : "Editor")!!, .has_named = true};
}
fn void static_visibility()
{
    b::Stroke[1] keys = {F5};
    add(keys[..], A, "Editor"); add(keys[..], A, "Editor && menu", b::RuleKind.UNBIND);
    map.bindings_for_action(A, list)!!;
    check(list.count == 1 && !list.storage[0].has_depth, "Narrow targeted unbind cannot erase broad registration from static inspection");
    context(true); map.bindings_for_action_in(A, scopes, list)!!;
    check(!list.count, "Active narrower targeted unbind hides current action label");
    context(); map.bindings_for_action_in(A, scopes, list)!!;
    check(list.count == 1 && list.storage[0].has_depth && list.storage[0].depth == 2, "Inactive narrower unbind leaves current label visible");
    *map = {}; add(keys[..], A, "Editor && menu"); add(keys[..], A, "Editor", b::RuleKind.UNBIND);
    map.bindings_for_action(A, list)!!; check(!list.count, "Broader targeted unbind hides narrow static registration");
    *map = {}; add(keys[..], A, "Workspace > Editor"); add(keys[..], (ui::Action)0, "Editor", b::RuleKind.NO_ACTION);
    map.bindings_for_action(A, list)!!; check(!list.count, "Descendant child coverage applies to static no-action visibility");
    map.all_bindings_for_input(keys[..], list)!!;
    check(list.count == 2 && list.storage[0].rule.kind == b::RuleKind.NO_ACTION && list.storage[0].registration == 1 &&
        list.storage[1].rule.action == A, "Raw exact inspection includes controls in reverse registration order");
    *map = {}; add(keys[..], A, "Editor", b::RuleKind.ACTION, 0);
    add(keys[..], (ui::Action)0, "Editor", b::RuleKind.NO_ACTION, 2);
    map.bindings_for_action(A, list)!!;
    check(!list.count, "Pinned static visibility ignores runtime source threshold when a later broader control exists");
    map.resolve(scopes, resolved)!!;
    check(resolved.map.candidates(b::sequence(keys[..])!!, resolved.contexts.storage[:resolved.contexts.count])!!.count == 1,
        "Static visibility is intentionally distinct from stronger-source runtime survival");
    *map = {}; (void)map.bind(F5, A, (b::Context)77)!!;
    add(keys[..], (ui::Action)0, "Editor", b::RuleKind.NO_ACTION);
    map.bindings_for_action(A, list)!!; check(list.count == 1, "Named predicate does not claim structural coverage of independent numeric tag");
    add(keys[..], (ui::Action)0, "", b::RuleKind.NO_ACTION);
    map.bindings_for_action(A, list)!!; check(!list.count, "Unrestricted control covers numeric legacy registration");
    *map = {};
}
fn void active_and_next()
{
    context(); b::Stroke[2] keys = {K, R}; b::Stroke[3] longer = {K, R, F5};
    add(keys[..], A, "Workspace"); add(longer[..], B, "Editor"); add(keys[..], C, "Editor");
    b::NamedKeymap* saved = mem::new(b::NamedKeymap); defer mem::free(saved); *saved = *map;
    map.possible_next(keys[:1], scopes, list)!!;
    check(list.count == 3 && list.storage[0].rule.action == C && list.storage[1].rule.action == B && list.storage[2].rule.action == A,
        "Possible-next candidates retain runtime alternatives in depth/reverse-registration order");
    map.possible_next(keys[..], scopes, list)!!;
    check(list.count == 1 && list.storage[0].rule.action == B && list.storage[0].rule.keys.count == 3,
        "Possible-next uses strict full-sequence completion rather than short-prefix timing reachability");
    map.bindings_for_action_in(A, scopes, list)!!; check(!list.count, "Shadowed ancestor action has no current highest-action label");
    map.bindings_for_action_in(C, scopes, list)!!; check(list.count == 1 && list.storage[0].registration == 2, "Highest runtime action keeps its eligible registration");
    check(map.same(saved), "Inspection leaves map values/revision unchanged");
    add(keys[..], (ui::Action)0, "Editor", b::RuleKind.NO_ACTION);
    map.possible_next(keys[:1], scopes, list)!!;
    check(list.count == 1 && list.storage[0].rule.action == B, "Control for short full sequence does not disable longer completion");
    *map = {}; add(keys[..], A, "Workspace"); add(keys[..], B, "Editor"); add(keys[..], A, "Editor", b::RuleKind.UNBIND);
    map.possible_next(keys[:1], scopes, list)!!;
    check(list.count == 1 && list.storage[0].rule.action == B, "Possible-next removes only disabled full runtime candidates");
    *map = {}; add(keys[..], A, "Editor");
    scopes.count = 1; scopes.storage[0] = {.named = kc::parse_context("Workspace")!!, .has_named = true};
    map.bindings_for_action_in(A, scopes, list)!!; check(!list.count, "Inactive original registration is excluded from current labels");
    context(); map.bindings_for_action(A, list)!!;
    map.entries[0].predicate.source[0] = 'X';
    check(list.storage[0].rule.predicate.source[0] == 'E' && list.map_revision == map.revision,
        "Inspection owns copied predicate bytes and registration metadata independently of map changes");
    *map = {}; b::Stroke[1] exact = {F5}; add(exact[..], A, "Editor"); add(exact[..], A, "Terminal");
    map.bindings_for_action_in(A, scopes, list)!!;
    check(list.count == 1 && list.storage[0].registration == 0,
        "Same-action sibling does not make an inactive original registration eligible for current labels");
    *map = {};
}
fn void limits()
{
    context(); b::Stroke[1] keys = {F5};
    for (uint i = 0; i < b::LIMIT; i++) add(keys[..], A);
    map.bindings_for_action(A, list)!!;
    check(list.count == b::LIMIT && list.storage[0].registration == 0 && list.storage[list.count - 1].registration == b::LIMIT - 1,
        "Full static action result preserves registration order in caller-owned storage");
    map.possible_next({}, scopes, list)!!;
    check(list.count == b::LIMIT && list.storage[0].registration == b::LIMIT - 1 && list.storage[list.count - 1].registration == 0,
        "Empty prefix returns all 64 surviving completions in precedence order");
    b::BindingInfo highest;
    check(map.highest_binding_for_action_in(A, scopes, &highest)!! && highest.registration == b::LIMIT - 1, "Highest display binding uses latest visible registration");
    highest.registration = 4242;
    check(!map.highest_binding_for_action_in(B, scopes, &highest)!! && highest.registration == 4242, "Absent highest binding preserves caller output");
    map.possible_next(keys[..], scopes, list)!!; check(!list.count, "Complete sequence is not its own possible continuation");
    list.count = 1; list.map_revision = 4242;
    b::Stroke[5] huge = {F5, F5, F5, F5, F5};
    check(@fault_is(map.possible_next(huge[..], scopes, list), b::INVALID_BINDING) && list.count == 1 && list.map_revision == 4242,
        "Oversized inspection prefix rejects before replacing output");
    b::Stroke[1] invalid = {{input::Key.NONE, (input::Modifiers)0}};
    check(@fault_is(map.possible_next(invalid[..], scopes, list), b::INVALID_BINDING) &&
        @fault_is(map.bindings_for_action((ui::Action)0, list), b::INVALID_BINDING) &&
        @fault_is(map.all_bindings_for_input({}, list), b::INVALID_BINDING), "Malformed prefix/action/exact sequence rejects atomically");
    check(@fault_is(map.bindings_for_action_in(A, null, list), b::INVALID_BINDING) &&
        @fault_is(map.possible_next({}, scopes, null), b::INVALID_BINDING) && list.map_revision == 4242,
        "Null scope/output guards run before reference receiver access");
    map.entries[0].keys.count = b::SEQUENCE_LIMIT + 1;
    check(@fault_is(map.bindings_for_action(A, list), b::INVALID_MAP) && list.map_revision == 4242, "Forged map does not publish partial inspection");
    *map = {};
}
fn void build(el::Tree* tree)
{
    kc::KeyContext workspace = kc::parse_context("Workspace")!!; kc::KeyContext editor = kc::parse_context("Editor")!!;
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0).on_action(A).on_action(B); el::Frame f)
    {
        f.named_context(f.root()!!, &workspace)!!;
        el::Node node = f.add(f.root()!!, el::box((el::Key)2, 25).on_click(A))!!; f.named_context(node, &editor)!!;
        f.finish()!!;
    }!!;
}
fn input::Event down(b::Stroke key) => {.kind = input::Kind.KEY_DOWN, .key = key.key, .modifiers = key.modifiers};
fn void trees(el::Tree* tree)
{
    build(tree); b::Stroke[2] keys = {K, R}; add(keys[..], A, "Workspace"); add(keys[..], B, "Editor");
    tree.bindings_for_action_when(map, A, list)!!; check(list.count == 1 && list.storage[0].rule.action == A, "Root focus inspection uses committed root context");
    el::Key[2] path = {(el::Key)1, (el::Key)2}; tree.focus(tree.find(path[..])!!)!!;
    tree.bindings_for_action_when(map, A, list)!!; check(!list.count, "Focused editor inspection excludes overridden ancestor action");
    tree.possible_bindings_when(map, keys[:1], list)!!;
    check(list.count == 2 && list.storage[0].rule.action == B && list.storage[1].rule.action == A, "Focused possible-next retains checked runtime alternatives");
    tree.key_chords_when(map, down(K), ++now, batch)!!;
    uint wait = tree.chord_wait(now)!!;
    tree.possible_bindings_when(map, keys[:1], list)!!;
    check(tree.chord_wait(now)!! == wait, "Inspection does not advance resolver clock or alter pending input");
    tree.key_chords_when(map, down(R), ++now, batch)!!;
    check(batch.count == 1 && tree.binding_route_when(map, batch.storage[0].command)!!.action == list.storage[0].rule.action,
        "Reported first completion agrees with executed committed action route");
    list.map_revision = 4242;
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        check(@fault_is(tree.bindings_for_action_when(map, A, list), el::FRAME_BUSY) && list.map_revision == 4242,
            "Active frame cannot leak uncommitted inspection or overwrite caller output");
    }!!;
}
fn void run()
{
    map = mem::new(b::NamedKeymap); defer mem::free(map);
    scopes = mem::new(b::ScopePath); defer mem::free(scopes);
    resolved = mem::new(b::ResolvedKeymap); defer mem::free(resolved);
    list = mem::new(b::BindingList); defer mem::free(list);
    batch = mem::new(el::ChordResult); defer mem::free(batch);
    coverage(); static_visibility(); active_and_next(); limits();
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; trees(&tree); tree.close()!!; app.close()!!;
    io::printn("Binding inspection checks passed: bounded structural coverage, static/active disabled visibility, raw exact controls, sorted runtime completions, copied output, maximum capacity/atomic failures and read-only committed focus/route agreement");
}

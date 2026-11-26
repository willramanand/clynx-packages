module conditional_binding_checks;
import input, input::context, input::bindings, ui, ui::elements, gpui, text::editing, std::io, libc;
alias kc = module input::context;
alias b = module input::bindings;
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
el::ChordResult* batch;
ulong now, ticket;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("CONDITIONAL BINDING CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn ui::Action action(b::Stroke key = F5, bool repeat = false)
{
    map.resolve(scopes, resolved)!!;
    return resolved.map.match(key, resolved.contexts.storage[:resolved.contexts.count], repeat)!!.action;
}
fn void values()
{
    scopes.count = 2;
    check(@fault_is(map.resolve(null, resolved), b::INVALID_BINDING) && !scopes.same(null),
        "Absent scope pointers reject before reference-receiver calls");
    scopes.storage[0] = {.numeric = (b::Context)77, .named = kc::parse_context("Workspace os=windows")!!, .has_named = true};
    scopes.storage[1] = {.numeric = (b::Context)999, .named = kc::parse_context("Editor mode=insert")!!, .has_named = true};
    (void)map.bind(F5, A)!!; (void)map.bind_when(F5, B, "Workspace")!!; (void)map.bind_when(F5, C, "Editor && mode == insert")!!;
    check(action() == C && resolved.contexts.count == 2 && resolved.map.revision == map.revision,
        "Named conditions compile at deepest scope ahead of ancestor/global bindings");
    (void)map.unbind_when(F5, " ( Editor && mode == insert ) ")!!;
    check(action() == B, "Condition removal compares copied AST values independent of whitespace/grouping");
    (void)map.bind(F5, C, (b::Context)999)!!;
    check(action() == C, "Numeric contexts share real depth with named conditions without tag collisions");
    (void)map.bind_when(F5, B, "Editor")!!; (void)map.bind_when(F5, A, "mode == insert")!!;
    check(action() == A, "Last registration wins an equal-depth condition tie");
    (void)map.bind_when(F5, C, "Editor", true)!!;
    check(action() == C && action(F5, true) == C, "Replacement becomes latest registration and retains repeat policy");
    ulong revision = map.revision;
    check(!map.bind_when(F5, C, "Editor", true)!! && map.revision == revision && action() == C,
        "Identical conditional registration is a revision/order-preserving no-op");
    b::NamedKeymap* copy = mem::new(b::NamedKeymap); defer mem::free(copy); *copy = *map;
    (void)map.unbind_when(F5, "Editor")!!;
    copy.resolve(scopes, resolved)!!;
    check(resolved.map.match(F5, resolved.contexts.storage[:resolved.contexts.count])!!.action == C && action() == A,
        "Copied named maps own their predicate text and rule values independently");
    resolved.map.revision = 4242; scopes.count = b::CONTEXT_LIMIT + 1;
    check(@fault_is(map.resolve(scopes, resolved), b::INVALID_BINDING) && resolved.map.revision == 4242, "Invalid scope preserves caller output");
    scopes.count = 2;
    revision = map.revision;
    check(@fault_is(map.bind_when(F5, A, "Editor &&"), kc::INVALID_PREDICATE) && map.revision == revision,
        "Malformed predicate admission preserves existing map");
    (void)map.clear()!!;
    for (uint i = 0; i < b::LIMIT; i++) (void)map.bind(F5, A, (b::Context)(i + 1))!!;
    revision = map.revision;
    check(@fault_is(map.bind_when(F5, B, "Editor"), b::CAPACITY) && map.count == b::LIMIT && map.revision == revision,
        "Full named map rejects new condition atomically");
    (void)map.bind(F5, B, (b::Context)1)!!;
    map.revision = ulong::max;
    check(!map.bind(F5, B, (b::Context)1)!! && @fault_is(map.clear(), b::REVISION_EXHAUSTED), "Revision exhaustion preserves no-op and existing data");
    *map = {};
}
fn input::Event down(b::Stroke key) => {.kind = input::Kind.KEY_DOWN, .key = key.key, .modifiers = key.modifiers};
fn el::ChordResult* resolve(el::Tree* tree, input::Event event)
{
    tree.key_chords_when(map, event, ++now, batch)!!; return batch;
}
fn el::ElementId target(el::Tree* tree)
{
    el::Key[3] keys = {(el::Key)1, (el::Key)2, (el::Key)3}; return tree.find(keys[..])!!;
}
fn void build(el::Tree* tree, String mode = "insert", bool commit = true, bool include = true, bool disabled = false, bool reordered = false)
{
    kc::KeyContext workspace = kc::parse_context("Workspace")!!;
    kc::KeyContext pane = kc::parse_context("Pane")!!;
    kc::KeyContext editor = kc::parse_context("Editor")!!; (void)editor.set("mode", mode)!!;
    if (reordered) { editor = {}; (void)editor.set("mode", mode)!!; (void)editor.add("Editor")!!; }
    tree.@frame({0, 0, 120, 100}, el::box((el::Key)1, 0).column(0, 0).key_context((b::Context)77).on_action(A).on_action(B).on_action(C); el::Frame f)
    {
        f.named_context(f.root()!!, &workspace)!!;
        el::Node parent = f.add(f.root()!!, el::box((el::Key)2, 80).column(0, 0))!!;
        f.named_context(parent, &pane)!!;
        if (include)
        {
            el::Node leaf = f.add(parent, el::box((el::Key)3, 30).on_click(A).enabled(!disabled))!!;
            f.named_context(leaf, &editor)!!;
            (void)editor.add("mutated-after-copy")!!;
        }
        if (commit) { f.finish()!!; }
        else { f.layout()!!; f.prepaint()!!; f.paint()!!; }
    }!!;
}
fn void trees(el::Tree* tree)
{
    build(tree); tree.focus(target(tree))!!;
    tree.key_scopes(target(tree), scopes)!!;
    check(scopes.count == 3 && scopes.storage[2].named.contains("Editor")!! && !scopes.storage[2].named.contains("mutated-after-copy")!!,
        "Committed named-only ancestors participate and own copied admission data");
    (void)map.bind(F5, A, (b::Context)77)!!;
    (void)map.bind_when(F5, B, "Workspace > Pane > Editor && mode == insert")!!;
    check(resolve(tree, down(F5)).count == 1 && batch.storage[0].command.named && batch.storage[0].command.action == B,
        "Committed named predicates admit a scoped command");
    el::KeyMatch match = batch.storage[0].command;
    check(tree.binding_route_when(map, match)!!.action == B, "Named route revalidates original map/frame/focus");
    map.resolve(scopes, resolved)!!;
    check(@fault_is(tree.binding_route(&resolved.map, match), el::STALE_ROUTE), "Named route cannot be delivered through numeric source API");
    build(tree, "normal", false);
    check(tree.binding_route_when(map, match)!!.action == B, "Aborted context changes preserve committed route");
    build(tree, "normal");
    check(@fault_is(tree.binding_route_when(map, match), el::STALE_ROUTE) && resolve(tree, down(F5)).storage[0].command.action == A,
        "Committed mode change rejects old route and exposes numeric ancestor fallback");
    b::Stroke[2] chord = {K, R}; (void)map.bind_sequence_when(chord[..], C, "Editor")!!;
    check(resolve(tree, down(K)).pending, "Named chord captures committed context snapshot");
    build(tree, "normal");
    check(tree.chord_wait(now)!! != uint::max, "Equivalent committed context values retain pending chord");
    build(tree, "normal", true, true, false, true);
    check(tree.chord_wait(now)!! != uint::max, "Context entry reordering preserves semantically identical pending scope");
    build(tree, "insert", false);
    check(tree.chord_wait(now)!! != uint::max, "Aborted conditional frame cannot cancel pending input");
    build(tree, "insert");
    check(tree.chord_wait(now)!! == uint::max && !resolve(tree, down(R)).consumed,
        "Context value change retires pending chord even when Editor predicate remains true");
    (void)resolve(tree, down(K));
    check(resolve(tree, down(R)).storage[0].command.action == C && tree.binding_route_when(map, batch.storage[0].command)!!.action == C,
        "Named sequence completes and routes after fresh admission");
    (void)resolve(tree, down(K));
    b::Keymap legacy; (void)legacy.bind_sequence(chord[..], A, (b::Context)77)!!;
    tree.key_chords(&legacy, down(R), ++now, batch)!!;
    check(!batch.pending && !batch.consumed && batch.cancelled, "Switching to numeric source cannot complete pending named chord");
    tree.key_chords(&legacy, down(K), ++now, batch)!!;
    check(batch.pending && !resolve(tree, down(R)).consumed && batch.cancelled, "Switching to named source cannot complete pending numeric chord");
    (void)resolve(tree, down(K)); build(tree, "insert", true, true, true);
    check(tree.chord_wait(now)!! == uint::max && !tree.focused()!!.slot, "Disabled focused named target retires pending input");
    build(tree); tree.focus(target(tree))!!;
    (void)resolve(tree, down(K)); build(tree, "insert", true, false);
    check(tree.chord_wait(now)!! == uint::max, "Omitting named target retires pending snapshot");
    build(tree); tree.focus(target(tree))!!;
    (void)map.clear()!!;
    b::Stroke[2] printable = {{input::Key.G, (input::Modifiers)0}, {input::Key.H, (input::Modifiers)0}};
    (void)map.bind_sequence_when(printable[..], B, "Editor && mode == insert")!!;
    input::Event g = down(printable[0]); g.key_text = input::key_text(input::KeyTextMode.PREVIEW, "g")!!; g.key_ticket = {1, ++ticket};
    check(resolve(tree, g).pending, "Printable prefix uses named predicate and native proof");
    now += 1000; tree.expire_chords_when(map, now, batch)!!;
    check(batch.count == 1 && batch.storage[0].kind == el::ChordKind.INPUT && batch.storage[0].key.text.value()!! == "g",
        "Named timeout preserves existing owned literal replay");
    text::editing::Buffer value = text::editing::buffer("")!!;
    text::editing::History* history = mem::new(text::editing::History); defer mem::free(history);
    (void)history.dispatch(&value, batch.storage[0].key.event(), true)!!;
    check(value.value()!! == "g", "Named replay inserts once through common editor");
    (void)resolve(tree, g); batch.count = 1; batch.storage[0].key.key = input::Key.F24;
    map.entries[0].predicate.nodes[0].length = uint::max;
    check(@fault_is(tree.expire_chords_when(map, ++now, batch), b::INVALID_MAP) && batch.count == 1 && batch.storage[0].key.key == input::Key.F24 &&
        tree.chord_wait(now)!! != uint::max, "Invalid named map preserves output and pending packets");
    map.entries[0].predicate = kc::parse_predicate("Editor && mode == insert")!!;
    (void)tree.cancel_chords()!!;
    *map = {}; (void)map.bind_sequence_when(chord[..], C, "Editor")!!; (void)map.bind_when(F5, A, "Absent")!!;
    (void)resolve(tree, down(K));
    b::NamedKeymap* other = mem::new(b::NamedKeymap); defer mem::free(other);
    (void)other.bind_sequence_when(chord[..], C, "Editor")!!; (void)other.bind_when(F5, A, "OtherAbsent")!!;
    *map = *other;
    check(!resolve(tree, down(R)).consumed && batch.cancelled,
        "Equal-revision map replacement cancels pending input even when changed rules are currently ineligible");
}
fn void? failed_frame(el::Tree* tree)
{
    kc::KeyContext changed = kc::parse_context("Changed")!;
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        f.named_context(f.root()!, &changed)!;
        (void)f.add(f.root()!, el::box((el::Key)2, 10))!;
        (void)f.add(f.root()!, el::box((el::Key)2, 10))!;
    }!;
}
fn void admission(el::Tree* tree)
{
    build(tree); tree.focus(target(tree))!!;
    check(@fault_is(failed_frame(tree), el::DUPLICATE_KEY), "Failed frame exits through typed construction fault");
    tree.key_scopes(target(tree), scopes)!!;
    check(scopes.count == 3 && scopes.storage[0].named.contains("Workspace")!!,
        "Failed frame cannot publish staged named context values");
    el::Frame stale; el::Node stale_node;
    kc::KeyContext valid = kc::parse_context("Kept")!!;
    kc::KeyContext invalid; invalid.count = kc::ENTRY_LIMIT + 1;
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        el::Node root = f.root()!!; stale = f; stale_node = root;
        f.named_context(root, &valid)!!;
        check(@fault_is(f.named_context(root, &invalid), kc::INVALID_CONTEXT) &&
            @fault_is(f.named_context(root, null), kc::INVALID_CONTEXT), "Malformed/absent context rejects before replacing staged admission");
        f.layout()!!;
        check(@fault_is(f.named_context(root, &valid), el::WRONG_PHASE), "Named context cannot mutate after layout begins");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    check(@fault_is(stale.named_context(stale_node, &valid), el::STALE_FRAME), "Retired frame cannot change committed context");
    el::Key[1] root_path = {(el::Key)1}; tree.key_scopes(tree.find(root_path[..])!!, scopes)!!;
    check(scopes.count == 1 && scopes.storage[0].named.contains("Kept")!!, "Rejected context admission leaves prior staged value intact");
    scopes.count = 12;
    check(@fault_is(tree.key_scopes({}, scopes), el::STALE_ELEMENT) && scopes.count == 12,
        "Invalid context-query target preserves caller output");
}
fn void maximum(el::Tree* tree)
{
    kc::KeyContext context;
    char[kc::WORD_LIMIT] value; foreach (&byte : value) *byte = 'q';
    for (uint i = 0; i < kc::ENTRY_LIMIT - 1; i++)
    {
        char[1] key = {(char)('a' + i)}; (void)context.set((String)key[..], (String)value[..])!!;
    }
    (void)context.add("Level")!!;
    el::ElementId leaf;
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0).on_action(A); el::Frame f)
    {
        el::Node parent = f.root()!!; f.named_context(parent, &context)!!;
        for (uint i = 1; i < b::CONTEXT_LIMIT; i++)
        {
            el::Element description = el::box((el::Key)(i + 1), 90).column(0, 0);
            if (i == b::CONTEXT_LIMIT - 1) description = description.on_click(A);
            parent = f.add(parent, description)!!; f.named_context(parent, &context)!!;
        }
        f.layout()!!; f.prepaint()!!; f.paint()!!; leaf = f.id(parent)!!; f.commit()!!;
    }!!;
    tree.focus(leaf)!!; tree.key_scopes(leaf, scopes)!!;
    check(scopes.count == b::CONTEXT_LIMIT && scopes.storage[scopes.count - 1].named.count == kc::ENTRY_LIMIT,
        "Maximum-depth path copies full named contexts without value-return stack growth");
    *map = {};
    b::Stroke[2] keys = {K, R}; (void)map.bind_sequence_when(keys[..], A, "Level > Level")!!;
    (void)resolve(tree, down(K));
    for (uint i = 1; i < el::CHORD_PACKETS; i++)
    {
        input::Event repeat = down(K); repeat.repeat = true; (void)resolve(tree, repeat);
    }
    now += 1000; tree.expire_chords_when(map, now, batch)!!;
    check(batch.count == el::CHORD_PACKETS && batch.storage[batch.count - 1].key.repeat,
        "Full packet replay and maximum named scope snapshot coexist in caller-owned buffers");
}
fn void run()
{
    map = mem::new(b::NamedKeymap); defer mem::free(map);
    scopes = mem::new(b::ScopePath); defer mem::free(scopes);
    resolved = mem::new(b::ResolvedKeymap); defer mem::free(resolved);
    batch = mem::new(el::ChordResult); defer mem::free(batch);
    values();
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    trees(&tree); admission(&tree); maximum(&tree); tree.close()!!; app.close()!!;
    io::printn("Conditional binding checks passed: copied/versioned named maps, depth/tie/numeric precedence, committed copied contexts, abort/stale routes, source-domain and context snapshot retirement, printable replay and atomic failures");
}

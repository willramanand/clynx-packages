module precedence_checks;
import input, input::bindings, input::context, ui, ui::elements, gpui, text::editing, std::io, libc;
alias b = module input::bindings;
alias kc = module input::context;
alias el = module ui::elements;
const A = (ui::Action)1;
const B = (ui::Action)2;
const C = (ui::Action)3;
const D = (ui::Action)4;
const F5 = (b::Stroke){input::Key.F5, (input::Modifiers)0};
const K = (b::Stroke){input::Key.K, input::CONTROL};
const R = (b::Stroke){input::Key.R, input::CONTROL};
b::NamedKeymap* map;
b::ScopePath* scopes;
b::ResolvedKeymap* resolved;
el::ChordResult* batch;
ulong now;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("PRECEDENCE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void add(b::Stroke[] keys, ui::Action action, String condition = "", uint source = 0, b::RuleKind kind = b::RuleKind.ACTION)
{
    (void)map.add_binding(keys, {.action = action, .condition = condition, .source = source, .kind = kind})!!;
}
fn b::Candidates candidates(b::Stroke[] keys)
{
    map.resolve(scopes, resolved)!!;
    check(resolved.map.ordered, "Layered registration selects ordered resolution");
    return resolved.map.candidates(b::sequence(keys)!!, resolved.contexts.storage[:resolved.contexts.count])!!;
}
fn void ordering()
{
    b::Stroke[1] keys = {F5};
    scopes.count = 2;
    scopes.storage[0] = {.named = kc::parse_context("Workspace")!!, .has_named = true};
    scopes.storage[1] = {.named = kc::parse_context("Editor completions prediction")!!, .has_named = true};
    add(keys[..], A, "Workspace"); add(keys[..], B, "Editor");
    b::Candidates result = candidates(keys[..]);
    check(result.count == 2 && result.storage[0].action == B && result.storage[1].action == A,
        "Deeper exact candidate ranks first while retaining ancestor alternative");
    add(keys[..], C);
    result = candidates(keys[..]);
    check(result.count == 3 && result.storage[0].action == C && result.storage[0].context == (b::Context)2,
        "Unconditional rule uses deepest scope and latest equal-depth registration");
    *map = {}; add(keys[..], A, "Editor", 0); add(keys[..], B, "Editor", 3);
    result = candidates(keys[..]);
    check(result.storage[0].action == B && result.storage[1].action == A,
        "Ordinary source metadata does not replace registration ordering");
    *map = {}; add(keys[..], A, "Editor"); add(keys[..], B, "Editor && completions");
    add(keys[..], A, "Editor && prediction", 0, b::RuleKind.UNBIND);
    result = candidates(keys[..]);
    check(result.count == 1 && result.storage[0].action == B,
        "Active targeted unbind removes only matching action regardless of target predicate shape");
    *map = {}; add(keys[..], A, "Editor", 0); add(keys[..], A, "Editor", 2, b::RuleKind.UNBIND);
    add(keys[..], (ui::Action)0, "Editor", 1, b::RuleKind.NO_ACTION);
    check(candidates(keys[..]).count == 1, "Suppressed weaker unbind cannot disable stronger action");
    for (uint source = 0; source < 4; source++)
    {
        for (uint disable = 0; disable < 4; disable++)
        {
            *map = {}; add(keys[..], A, "Workspace", source);
            add(keys[..], (ui::Action)0, "Editor", disable, b::RuleKind.NO_ACTION);
            result = candidates(keys[..]);
            check(result.count == (source < disable ? 1 : 0), "Deeper no-action source threshold covers all four-by-four priority combinations");
        }
    }
    *map = {}; add(keys[..], A, "Editor", 3); add(keys[..], (ui::Action)0, "Workspace", 0, b::RuleKind.NO_ACTION);
    check(candidates(keys[..]).count == 1, "Shallower control cannot suppress an already higher-ranked deeper action");
    *map = {}; add(keys[..], A, "Editor", 0); add(keys[..], B, "Editor", uint::max);
    add(keys[..], (ui::Action)0, "Editor", uint::max, b::RuleKind.NO_ACTION);
    result = candidates(keys[..]);
    check(result.count == 1 && result.storage[0].action == A, "Maximum source index remains a real threshold, not a sentinel");
    *map = {}; add(keys[..], A); add(keys[..], (ui::Action)0, "Absent", 0, b::RuleKind.NO_ACTION);
    check(candidates(keys[..]).count == 1, "Inactive disable condition does not affect candidate list");
    *map = {};
}
fn void pending()
{
    b::Stroke[1] short_keys = {K}; b::Stroke[2] long_keys = {K, R};
    add(short_keys[..], B, "Editor"); add(long_keys[..], A, "Workspace");
    b::Candidates result = candidates(short_keys[..]);
    check(result.count == 1 && result.storage[0].action == B && result.pending,
        "Later ancestor continuation remains pending beside deeper exact command");
    b::Resolver resolver = b::resolver()!!;
    check(resolver.step(&resolved.map, K, resolved.contexts.storage[:resolved.contexts.count], 0)!!.pending,
        "Ordered resolver captures cross-context ambiguous prefix");
    b::Resolver forged = resolver; forged.fallback.context = (b::Context)1;
    check(!forged.valid(), "Stored fallback context must match exact candidate even in unpinned resolver");
    b::Resolution complete = resolver.step(&resolved.map, R, resolved.contexts.storage[:resolved.contexts.count], 1)!!;
    check(complete.count == 1 && complete.storage[0].command.action == A && complete.storage[0].command.context == (b::Context)1,
        "Ordered continuation may resolve in another committed context");
    *map = {}; add(long_keys[..], A, "Workspace"); add(short_keys[..], B, "Editor");
    check(!candidates(short_keys[..]).pending, "Newer exact registration excludes older pending sequence");
    *map = {}; add(long_keys[..], A, "Editor"); add(short_keys[..], B, "Workspace");
    check(!candidates(short_keys[..]).pending, "Exact registration precedence also suppresses older pending sequence at a deeper context");
    *map = {}; add(long_keys[..], A, "Editor", 3);
    add(long_keys[..], (ui::Action)0, "Editor", 2, b::RuleKind.NO_ACTION);
    check(!candidates(short_keys[..]).pending && !candidates(long_keys[..]).count, "Later no-action removes pending sequence and equal/weaker exact action");
    *map = {}; add(long_keys[..], A, "Editor"); add(long_keys[..], B, "Editor", 0, b::RuleKind.UNBIND);
    check(!candidates(short_keys[..]).pending && candidates(long_keys[..]).count == 1,
        "Upstream pending targeted-unbind removal operates by full sequence, separate from exact action filtering");
    *map = {}; add(long_keys[..], (ui::Action)0, "Editor", 0, b::RuleKind.NO_ACTION); add(long_keys[..], A, "Editor");
    check(candidates(short_keys[..]).pending && candidates(long_keys[..]).count == 1, "Newer action restores a disabled pending sequence");
    *map = {};
}
fn void bounds()
{
    b::Stroke[1] keys = {F5};
    ulong revision = map.revision;
    check(@fault_is(map.add_binding(keys[..], {.kind = b::RuleKind.NO_ACTION, .action = A}), b::INVALID_BINDING) && map.revision == revision,
        "No-action cannot masquerade as an executable/targeted action");
    check(@fault_is(map.add_binding(keys[..], {.kind = b::RuleKind.UNBIND}), b::INVALID_BINDING) &&
        @fault_is(map.add_binding(keys[..], {.action = A, .condition = "Editor &&"}), kc::INVALID_PREDICATE), "Invalid target/predicate admission is atomic");
    for (uint i = 0; i < b::LIMIT; i++) add(keys[..], A);
    check(candidates(keys[..]).count == b::LIMIT, "All ordered duplicate registrations remain explicit candidates at full capacity");
    revision = map.revision;
    check(@fault_is(map.add_binding(keys[..], {.action = B}), b::CAPACITY) && map.revision == revision &&
        @fault_is(map.remove_at(b::LIMIT), b::INVALID_BINDING), "Full map and stale index fail before mutation");
    map.remove_at(b::LIMIT - 1)!!; add(keys[..], B);
    check(candidates(keys[..]).storage[0].action == B, "Explicit removal permits new highest-priority registration");
    resolved.map.entries[0].kind = b::RuleKind.NO_ACTION;
    check(!resolved.map.valid(), "Malformed compiled action/control shape rejects before lookup");
    uint prior_kind = (uint)map.entries[0].kind;
    *((uint*)&map.entries[0].kind) = 999;
    resolved.map.revision = 4242;
    check(@fault_is(map.resolve(scopes, resolved), b::INVALID_MAP) && resolved.map.revision == 4242,
        "Unknown layered rule kind rejects before replacing output in either safety mode");
    *((uint*)&map.entries[0].kind) = prior_kind;
    map.revision = ulong::max;
    check(@fault_is(map.add_binding(keys[..], {.action = B}), b::REVISION_EXHAUSTED) &&
        @fault_is(map.remove_at(0), b::REVISION_EXHAUSTED), "Revision exhaustion precedes map mutation");
    *map = {};
}
fn void build(el::Tree* tree)
{
    kc::KeyContext workspace = kc::parse_context("Workspace")!!; kc::KeyContext editor = kc::parse_context("Editor")!!;
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0).on_action(A).on_action(B).on_action(C); el::Frame f)
    {
        f.named_context(f.root()!!, &workspace)!!;
        el::Node leaf = f.add(f.root()!!, el::box((el::Key)2, 30).on_click(A))!!; f.named_context(leaf, &editor)!!;
        f.finish()!!;
    }!!;
}
fn input::Event down(b::Stroke key) => {.kind = input::Kind.KEY_DOWN, .key = key.key, .modifiers = key.modifiers};
fn void trees(el::Tree* tree)
{
    build(tree); el::Key[2] path = {(el::Key)1, (el::Key)2}; tree.focus(tree.find(path[..])!!)!!;
    b::Stroke[1] keys = {F5}; add(keys[..], A, "Workspace"); add(keys[..], D, "Editor");
    tree.key_chords_when(map, down(F5), ++now, batch)!!;
    el::KeyMatch match = batch.storage[0].command;
    check(match.action == D && !tree.binding_route_when(map, match)!!.count,
        "First ordered binding may have no handler on committed route");
    el::KeyMatch malformed = match; malformed.candidate_index = uint::max;
    check(@fault_is(tree.next_binding_when(map, &malformed), el::STALE_ROUTE) && malformed.candidate_index == uint::max,
        "Forged candidate cursor rejects before increment or mutation");
    malformed = match; malformed.keys.count = 0;
    check(@fault_is(tree.next_binding_when(map, &malformed), el::INVALID_ACTION), "Named candidates require their copied key sequence");
    check(tree.next_binding_when(map, &match)!! && match.action == A && match.candidate_index == 1 &&
        tree.binding_route_when(map, match)!!.count, "Explicit unhandled-action fallback reaches next candidate with checked route");
    check(!tree.next_binding_when(map, &match)!! && match.action == A && match.candidate_index == 1,
        "Candidate exhaustion preserves caller cursor");
    add(keys[..], B, "Editor");
    check(@fault_is(tree.next_binding_when(map, &match), el::STALE_ROUTE) && match.action == A,
        "Changed registration blocks old cursor before fallback");
    tree.key_chords_when(map, down(F5), ++now, batch)!!; match = batch.storage[0].command;
    build(tree);
    check(@fault_is(tree.next_binding_when(map, &match), el::STALE_ROUTE) && match.action == B, "New commit blocks delayed candidate fallback without mutating cursor");
    *map = {}; b::Stroke[1] first = {K}; b::Stroke[2] longer = {K, R};
    add(first[..], B, "Editor"); add(longer[..], A, "Workspace");
    tree.key_chords_when(map, down(K), ++now, batch)!!;
    check(batch.pending, "Tree consumer retains ordered cross-context prefix");
    tree.key_chords_when(map, down(R), ++now, batch)!!;
    check(batch.count == 1 && batch.storage[0].command.action == A && tree.binding_route_when(map, batch.storage[0].command)!!.action == A,
        "Completed ordered chord routes at ancestor even though first exact binding was deeper");
    tree.key_chords_when(map, down(K), ++now, batch)!!;
    now += 1000; tree.expire_chords_when(map, now, batch)!!;
    check(batch.count == 1 && batch.storage[0].command.action == B && tree.binding_route_when(map, batch.storage[0].command)!!.action == B,
        "Ordered ambiguous timeout keeps original deepest exact fallback");
    *map = {}; b::Stroke[1] printable = {{input::Key.G, (input::Modifiers)0}};
    add(printable[..], A, "Editor", 3); add(printable[..], (ui::Action)0, "Editor", 0, b::RuleKind.NO_ACTION);
    input::Event event = down(printable[0]); event.key_text = input::key_text(input::KeyTextMode.PREVIEW, "g")!!; event.key_ticket = {1, 1};
    tree.key_chords_when(map, event, ++now, batch)!!;
    check(!batch.consumed && !batch.pending && !batch.count, "Disabled printable binding leaves original native key unconsumed");
    text::editing::Buffer value = text::editing::buffer("")!!;
    text::editing::History* history = mem::new(text::editing::History); defer mem::free(history);
    check(!history.dispatch(&value, event, true)!!.changed(), "Disabled binding preview remains metadata");
    (void)history.dispatch(&value, {.kind = input::Kind.TEXT, .scalar = (input::Scalar)'g'}, true)!!;
    check(value.value()!! == "g", "Passed native text inserts once after disabled shortcut");
    *map = {}; add(printable[..], D, "Editor");
    tree.key_chords_when(map, event, ++now, batch)!!;
    match = batch.storage[0].command;
    check(!tree.binding_route_when(map, match)!!.count && !tree.next_binding_when(map, &match)!! && batch.unhandled_count == 1,
        "Exhausted unhandled command retains owned original input");
    input::Event replay = batch.unhandled_input[0].event();
    check(replay.valid() && replay.key_text.mode == input::KeyTextMode.REPLAY && !replay.key_ticket.present(), "Unhandled command replay carries no native translation ticket");
    value = text::editing::buffer("")!!; history.clear();
    (void)history.dispatch(&value, replay, true)!!;
    check(value.value()!! == "g", "Unhandled printable command defaults to one literal edit");
    *map = {}; b::Stroke[2] text_chord = {printable[0], {input::Key.H, (input::Modifiers)0}};
    add(text_chord[..], D, "Editor");
    tree.key_chords_when(map, event, ++now, batch)!!;
    input::Event h = down(text_chord[1]); h.key_text = input::key_text(input::KeyTextMode.PREVIEW, "h")!!; h.key_ticket = {1, 2};
    tree.key_chords_when(map, h, ++now, batch)!!;
    check(batch.unhandled_count == 2 && batch.unhandled_input[0].text.value()!! == "g" && batch.unhandled_input[1].text.value()!! == "h",
        "Unhandled completed chord retains prefix and current literal in order");
    value = text::editing::buffer("")!!; history.clear();
    foreach (key : batch.unhandled_input[:batch.unhandled_count]) (void)history.dispatch(&value, key.event(), true)!!;
    check(value.value()!! == "gh", "Unhandled chord replays each admitted literal once");
    *map = {}; add(printable[..], D, "Editor"); add(text_chord[..], A, "Editor");
    tree.key_chords_when(map, event, ++now, batch)!!;
    tree.key_chords_when(map, {.kind = input::Kind.KEY_UP, .key = input::Key.G}, ++now, batch)!!;
    now += 1000; tree.expire_chords_when(map, now, batch)!!;
    check(batch.count == 1 && batch.storage[0].command.action == D && batch.unhandled_count == 2 &&
        batch.unhandled_input[1].kind == input::Kind.KEY_UP, "Timed exact fallback retains its own down/up default replay if unhandled");
    *map = {}; add(text_chord[..], D, "Editor");
    tree.key_chords_when(map, event, ++now, batch)!!;
    input::Event held = event; held.repeat = true;
    for (uint i = 1; i < el::CHORD_PACKETS; i++) tree.key_chords_when(map, held, ++now, batch)!!;
    tree.key_chords_when(map, h, ++now, batch)!!;
    check(batch.unhandled_count == el::CHORD_PACKETS + 1 && batch.unhandled_input[0].text.value()!! == "g" &&
        batch.unhandled_input[batch.unhandled_count - 1].text.value()!! == "h", "Full pending queue plus completing key fits owned unhandled replay capacity");
}
fn void run()
{
    map = mem::new(b::NamedKeymap); defer mem::free(map);
    scopes = mem::new(b::ScopePath); defer mem::free(scopes);
    resolved = mem::new(b::ResolvedKeymap); defer mem::free(resolved);
    batch = mem::new(el::ChordResult); defer mem::free(batch);
    ordering(); pending(); bounds();
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; trees(&tree); tree.close()!!; app.close()!!;
    io::printn("Layered keymap checks passed: ordered candidates, unconditional depth, source-sensitive no-action, targeted unbind, registration-based pending precedence, cross-context chords/fallback, checked candidate cursor, disabled printable native pass and atomic bounds");
}

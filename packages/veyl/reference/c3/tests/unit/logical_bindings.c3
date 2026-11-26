module logical_binding_checks;
import input, input::bindings, input::keyboard, input::context, platform, ui, ui::elements, gpui, text::editing, std::core::mem, std::io, libc;
alias b = module input::bindings;
alias kb = module input::keyboard;
alias el = module ui::elements;
const A = (ui::Action)1;
const B = (ui::Action)2;
const C = (ui::Action)3;
b::NamedKeymap* map;
kb::Snapshot* layout;
b::ScopePath* scopes;
b::ResolvedKeymap* resolved;
el::ChordResult* output;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("LOGICAL BINDING CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void reset()
{
    *map = {}; *layout = {}; *scopes = {}; *resolved = {};
    kb::Entry[2] entries = {
        {.key = input::Key.DIGIT_2, .plain = kb::label("é")!!, .shifted = kb::label("2")!!},
        {.key = input::Key.OEM_3, .plain = kb::label("^")!!, .shifted = kb::label("~")!!, .plain_dead = true}
    };
    kb::snapshot("0000040c", entries[..], layout)!!;
    (void)map.set_keyboard(layout)!!;
    scopes.count = 1; scopes.storage[0] = {.named = input::context::parse_context("Editor")!!, .has_named = true};
}
fn uint add(String keys, ui::Action action, b::RuleKind kind = b::RuleKind.ACTION, uint source = 0, kb::Policy policy = kb::Policy.CURRENT_LAYOUT) =>
    map.add_logical_binding(keys, {.action = action, .condition = "Editor", .kind = kind, .source = source}, platform::OperatingSystem.WINDOWS, policy)!!;
fn input::Event event(input::Key key, String text = "", input::Modifiers modifiers = (input::Modifiers)0) =>
    {.kind = input::Kind.KEY_DOWN, .key = key, .modifiers = modifiers,
     .key_text = input::key_text(input::KeyTextMode.PREVIEW, text)!!, .key_ticket = {1, 1}};
fn void core()
{
    reset(); (void)add("ctrl-2", A);
    map.resolve(scopes, resolved)!!;
    b::Resolver* resolver = mem::new(b::Resolver); defer mem::free(resolver); *resolver = b::resolver(10)!!;
    input::Event received = event(input::Key.DIGIT_2, "2", input::CONTROL | input::SHIFT);
    b::Resolution delivered = resolver.step_event(&resolved.map, received, resolved.contexts.storage[:resolved.contexts.count], 0)!!;
    check(delivered.count == 1 && delivered.storage[0].command.action == A && delivered.storage[0].command.evidence.text[0].value()!! == "2",
        "Shifted French digit resolves logical binding and carries original text evidence");
    received.modifiers = input::CONTROL;
    check(resolver.step_event(&resolved.map, received, resolved.contexts.storage[:resolved.contexts.count], 1)!!.storage[0].kind == b::DeliveryKind.REPLAY,
        "Physical digit does not silently stand for logical digit on another layout");
    (void)add("ctrl-@", B, b::RuleKind.ACTION, 0, kb::Policy.US_EQUIVALENTS);
    map.resolve(scopes, resolved)!!; received.modifiers = input::CONTROL | input::SHIFT;
    delivered = resolver.step_event(&resolved.map, received, resolved.contexts.storage[:resolved.contexts.count], 2)!!;
    check(delivered.storage[0].command.action == B, "Mapped aliases share runtime ordered candidate precedence");
    (void)add("ctrl-shift-é", (ui::Action)0, b::RuleKind.NO_ACTION);
    map.resolve(scopes, resolved)!!;
    check(resolver.step_event(&resolved.map, received, resolved.contexts.storage[:resolved.contexts.count], 3)!!.storage[0].kind == b::DeliveryKind.REPLAY,
        "No-action applies after normalized alias matching");
    reset(); (void)add("λ", B); (void)add("λ h", A);
    map.resolve(scopes, resolved)!!;
    received = event(input::Key.A, "λ");
    check(resolver.step_event(&resolved.map, received, resolved.contexts.storage[:resolved.contexts.count], 4)!!.pending && resolver.valid(),
        "Unknown logical character admits trusted actual preview without invented native key identity");
    check(resolver.evidence.text[0].value()!! == "λ", "Resolver stores copied actual-character evidence");
    received.key_text.storage[0] = 'x';
    check(resolver.evidence.text[0].value()!! == "λ", "Caller packet reuse cannot mutate pending evidence");
    delivered = resolver.expire(&resolved.map, resolved.contexts.storage[:resolved.contexts.count], 14)!!;
    check(delivered.storage[0].command.action == B && delivered.storage[0].command.evidence.text[0].value()!! == "λ",
        "Ambiguous fallback preserves its own actual-character proof");
    received = event(input::Key.A, "λ");
    check(resolver.step_event(&resolved.map, received, resolved.contexts.storage[:resolved.contexts.count], 15)!!.pending, "Second logical chord begins");
    delivered = resolver.step_event(&resolved.map, event(input::Key.H, "h"), resolved.contexts.storage[:resolved.contexts.count], 16)!!;
    check(delivered.storage[0].command.action == A && delivered.storage[0].command.evidence.count == 2,
        "Logical chord retains evidence for each actual stroke");
}
fn void frame(el::Tree* tree)
{
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0).on_action(A).on_action(B).on_action(C); el::Frame frame)
    {
        input::context::KeyContext context = input::context::parse_context("Editor")!!;
        frame.named_context(frame.root()!!, &context)!!;
        (void)frame.add(frame.root()!!, el::box((el::Key)2, 40).on_click(A))!!; frame.finish()!!;
    }!!;
}
fn void tree_dispatch()
{
    reset(); (void)add("λ", B); (void)add("λ h", A);
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; frame(&tree);
    el::Key[2] path = {(el::Key)1, (el::Key)2}; tree.focus(tree.find(path[..])!!)!!;
    tree.key_chords_when(map, event(input::Key.A, "λ"), 0, output)!!;
    check(output.pending && output.consumed, "Tree consumes owned printable logical prefix");
    tree.key_chords_when(map, event(input::Key.H, "h"), 1, output)!!;
    check(output.count == 1 && output.storage[0].command.action == A && output.unhandled_count == 2,
        "Tree completes logical chord with owned default fallback packets");
    el::KeyMatch matched = output.storage[0].command;
    (void)tree.binding_route_when(map, matched)!!;
    check(matched.evidence.count == 2 && matched.evidence.text[0].value()!! == "λ", "Checked route receives actual multi-stroke evidence");
    matched.evidence.text[0] = input::key_text(input::KeyTextMode.PREVIEW, "x")!!;
    check(@fault_is(tree.binding_route_when(map, matched), el::STALE_ROUTE), "Changing actual-character proof invalidates route");
    matched = output.storage[0].command;
    layout.storage[0].plain = kb::label("è")!!;
    map.keyboard = *layout; // Preserve revision deliberately: exact snapshot matters.
    check(@fault_is(tree.binding_route_when(map, matched), el::STALE_ROUTE), "Same-revision/action layout label change cannot reuse delivery authority");
    map.keyboard.storage[0].plain = kb::label("é")!!;
    (void)tree.binding_route_when(map, matched)!!;
    tree.key_chords_when(map, event(input::Key.A, "λ"), 2, output)!!;
    (void)map.set_keyboard(layout)!!;
    tree.key_chords_when(map, event(input::Key.H, "h"), 3, output)!!;
    check(output.cancelled && !output.pending && !output.consumed && !output.count, "Layout snapshot change retires pending authority without redirecting literal input");
    tree.key_chords_when(map, event(input::Key.A, "λ"), 4, output)!!;
    tree.key_chords_when(map, event(input::Key.X, "x"), 5, output)!!;
    check(output.retry && output.count == 1 && output.storage[0].command.action == B, "Mismatch delivers logical fallback before current event retry");
    (void)tree.binding_route_when(map, output.storage[0].command)!!;
    tree.close()!!; app.close()!!;
}
fn void failures()
{
    reset(); (void)add("λ h", A);
    b::NamedKeymap* saved = mem::new(b::NamedKeymap); defer mem::free(saved); *saved = *map;
    check(@fault_is(map.add_logical_binding("a->simulation", {.action = A}, platform::OperatingSystem.WINDOWS), b::INVALID_BINDING) && map.same(saved),
        "Simulation metadata rejects without changing registrations or layout");
    layout.count = kb::LIMIT + 1;
    check(@fault_is(map.set_keyboard(layout), kb::INVALID_LAYOUT) && map.same(saved), "Malformed layout change is atomic");
    map.resolve(scopes, resolved)!!;
    b::Resolver* resolver = mem::new(b::Resolver); defer mem::free(resolver); *resolver = b::resolver(10)!!;
    (void)resolver.step_event(&resolved.map, event(input::Key.A, "λ"), resolved.contexts.storage[:resolved.contexts.count], 0)!!;
    b::Resolver* previous = mem::new(b::Resolver); defer mem::free(previous); *previous = *resolver;
    input::Event invalid = event(input::Key.H, "h"); invalid.key_ticket = {};
    check(@fault_is(resolver.step_event(&resolved.map, invalid, resolved.contexts.storage[:resolved.contexts.count], 1), b::INVALID_BINDING) &&
        resolver.buffered.equals(previous.buffered) && resolver.evidence.text[0].value()!! == "λ" && resolver.deadline == previous.deadline,
        "Invalid next preview preserves pending logical evidence and deadline");
    resolver.evidence.count = 5;
    check(!resolver.valid(), "Forged evidence count rejects before slicing");
}
fn void inspection_and_controls()
{
    reset(); (void)add("ctrl-2 h", A); (void)add("ctrl-@ h", (ui::Action)0, b::RuleKind.NO_ACTION, 0, kb::Policy.US_EQUIVALENTS);
    map.resolve(scopes, resolved)!!;
    b::Stroke[1] prefix = {{input::Key.DIGIT_2, input::CONTROL | input::SHIFT}};
    b::Candidates candidates = resolved.map.candidates(b::sequence(prefix[..])!!, resolved.contexts.storage[:resolved.contexts.count])!!;
    check(!candidates.pending && !candidates.count, "Normalized full logical control removes earlier pending alias");
    (void)add("ctrl-2 h", B); map.resolve(scopes, resolved)!!;
    check(resolved.map.candidates(b::sequence(prefix[..])!!, resolved.contexts.storage[:resolved.contexts.count])!!.pending,
        "Later logical action restores a disabled full pending sequence");
    b::BindingList* list = mem::new(b::BindingList); defer mem::free(list);
    map.bindings_for_action(A, list)!!; check(!list.count, "Static action visibility compares normalized full logical controls");
    map.bindings_for_action_in(B, scopes, list)!!;
    check(list.count == 1 && list.storage[0].rule.logical.count == 2, "Current action label uses original logical pattern rather than a fabricated native future sequence");
    map.possible_next(prefix[..], scopes, list)!!;
    check(list.count == 1 && list.storage[0].rule.action == B, "Physical prefix inspection keeps only surviving logical completion");
    map.all_logical_bindings("ctrl-shift-é h", platform::OperatingSystem.WINDOWS, list)!!;
    check(list.count == 3 && list.storage[0].registration == 2 && list.storage[1].rule.kind == b::RuleKind.NO_ACTION,
        "Raw logical inspection includes controls and normalized aliases in reverse registration order");
    b::BindingDisplay display;
    map.binding_display(2, &display)!!;
    check(display.count == 2 && display.storage[0].display_key.value()!! == "é" &&
        display.storage[0].display_modifiers == (input::CONTROL | input::SHIFT), "Displayed shortcut preserves mapped base label and Shift separately");
    map.possible_next({}, scopes, list)!!; check(list.count == 1, "Empty prefix logical completion inspection remains bounded and ordered");
    reset(); (void)add("λ h", A);
    map.bindings_for_action_in(A, scopes, list)!!;
    check(list.count == 1, "Logical character without native slot still has a current action label");
    map.possible_next({}, scopes, list)!!; check(list.count == 1, "Unknown native character remains visible as a possible initial logical binding");
}
fn void replay_lifecycle_and_capacity()
{
    reset(); (void)add("λ h", A); (void)add("λ h", B);
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; frame(&tree);
    tree.key_chords_when(map, event(input::Key.A, "λ"), 0, output)!!;
    tree.key_chords_when(map, {.kind = input::Kind.KEY_UP, .key = input::Key.A}, 1, output)!!;
    check(output.pending && output.consumed, "Logical prefix release remains owned");
    tree.key_chords_when(map, event(input::Key.H, "h"), 2, output)!!;
    check(output.unhandled_count == 3, "Unhandled logical chord preserves down/up/down packets");
    el::KeyMatch matched = output.storage[0].command;
    check(matched.action == B && tree.next_binding_when(map, &matched)!! && matched.action == A &&
        !tree.next_binding_when(map, &matched)!!, "Alternative logical candidates reuse exact original text evidence");
    text::editing::History* history = mem::new(text::editing::History); defer mem::free(history);
    text::editing::Buffer buffer = text::editing::buffer("")!!;
    for (uint i = 0; i < output.unhandled_count; i++)
    {
        input::Event replay = output.unhandled_input[i].event();
        (void)history.dispatch(&buffer, replay, true)!!;
        el::ChordResult* ignored = mem::new(el::ChordResult); defer mem::free(ignored);
        tree.key_chords_when(map, replay, 3, ignored)!!;
        check(!ignored.consumed && !ignored.count, "Owned default replay never rematches logical command");
    }
    check(buffer.value()!! == "λh", "Unhandled logical default inserts original literals once in order");
    tree.key_chords_when(map, event(input::Key.A, "λ"), 4, output)!!;
    tree.key_chords_when(map, {.kind = input::Kind.KEYBOARD_LAYOUT}, 5, output)!!;
    check(output.cancelled && !output.pending && !output.count, "Explicit layout notification discards pending input authority");
    tree.key_chords_when(map, event(input::Key.A, "λ"), 6, output)!!;
    check(map.suspend_keyboard()!!, "Failed native refresh can explicitly suspend logical matching");
    tree.expire_chords_when(map, 7, output)!!;
    check(output.cancelled && !output.pending && !output.count, "Suspension retires pending logical input");
    tree.key_chords_when(map, event(input::Key.A, "λ"), 8, output)!!;
    check(!output.consumed && !output.pending, "Suspended layout cannot consume logical input using stale labels");
    b::BindingDisplay display = {.count = 4242};
    check(@fault_is(map.binding_display(0, &display), kb::UNAVAILABLE) && display.count == 4242, "Suspended label query preserves output and reports unavailable");
    (void)map.set_keyboard(layout)!!;
    tree.key_chords_when(map, event(input::Key.A, "λ"), 9, output)!!;
    check(output.pending, "Successful capture re-enables retained logical registrations");
    input::Event prefer = event(input::Key.X, "é"); prefer.key_text.mode = input::KeyTextMode.PREFER_CHARACTER;
    tree.key_chords_when(map, prefer, 10, output)!!;
    check(output.retry && output.count == 1 && output.storage[0].kind == el::ChordKind.INPUT &&
        output.storage[0].key.text.value()!! == "λ", "Character-preferred input resolves copied literals before ordinary dispatch");
    el::Key[2] path = {(el::Key)1, (el::Key)2}; tree.focus(tree.find(path[..])!!)!!;
    (void)tree.key(input::Key.ENTER, true)!!;
    (void)tree.dispatch({.kind = input::Kind.KEYBOARD_LAYOUT})!!;
    check(!tree.key(input::Key.ENTER, false)!!, "Layout notification also cancels held default button activation");
    map.resolve(scopes, resolved)!!;
    // Raw tree dispatch uses numeric contexts; exercise the same logical rules
    // as globals rather than pretending named depth IDs are numeric tags.
    foreach (&binding : resolved.map.entries[:resolved.map.count]) binding.context = (b::Context)0;
    tree.key_chords(&resolved.map, event(input::Key.A, "λ"), 11, output)!!;
    tree.key_chords(&resolved.map, event(input::Key.H, "h"), 12, output)!!;
    el::KeyMatch raw_match = output.storage[0].command;
    (void)tree.binding_route(&resolved.map, raw_match)!!;
    resolved.map.keyboard.storage[0].plain = kb::label("è")!!;
    check(@fault_is(tree.binding_route(&resolved.map, raw_match), el::STALE_ROUTE),
        "Direct compact-map route also rejects same-revision layout changes using full issued snapshot");
    tree.close()!!; app.close()!!;
    reset();
    for (uint i = 0; i < b::LIMIT; i++) (void)add("λ h j k", (ui::Action)(i + 1));
    map.resolve(scopes, resolved)!!;
    check(resolved.map.count == b::LIMIT && resolved.map.valid(), "Maximum logical pattern map resolves without large value-return staging");
    ulong revision = map.revision;
    check(@fault_is(map.add_logical_binding("λ h", {.action = A}, platform::OperatingSystem.WINDOWS), b::CAPACITY) && map.revision == revision,
        "Logical map capacity failure preserves revision and existing rules");
    b::Resolver* resolver = mem::new(b::Resolver); defer mem::free(resolver); *resolver = b::resolver(10)!!;
    check(resolver.step_event(&resolved.map, event(input::Key.A, "λ"), resolved.contexts.storage[:resolved.contexts.count], 0)!!.pending,
        "Maximum map admits actual-character prefix");
    check(resolver.step_event(&resolved.map, event(input::Key.H, "h"), resolved.contexts.storage[:resolved.contexts.count], 1)!!.pending,
        "Maximum map second stroke");
    check(resolver.step_event(&resolved.map, event(input::Key.J, "j"), resolved.contexts.storage[:resolved.contexts.count], 2)!!.pending,
        "Maximum map third stroke");
    b::Resolution complete = resolver.step_event(&resolved.map, event(input::Key.K, "k"), resolved.contexts.storage[:resolved.contexts.count], 3)!!;
    check(complete.storage[0].command.action == (ui::Action)b::LIMIT && complete.storage[0].command.evidence.count == 4,
        "Maximum map/four-stroke command retains complete copied evidence and ordered precedence");
}
fn void run()
{
    map = mem::new(b::NamedKeymap); defer mem::free(map);
    layout = mem::new(kb::Snapshot); defer mem::free(layout);
    scopes = mem::new(b::ScopePath); defer mem::free(scopes);
    resolved = mem::new(b::ResolvedKeymap); defer mem::free(resolved);
    output = mem::new(el::ChordResult); defer mem::free(output);
    core(); tree_dispatch(); failures(); inspection_and_controls(); replay_lifecycle_and_capacity();
    io::printn("Logical binding checks passed: copied layout/patterns, normalized precedence, per-stroke preview evidence, fallback/tree routes, layout retirement and atomic failure");
}

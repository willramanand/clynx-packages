module text_field_checks;
import ui, ui::elements, ui::text_input, text::editing, text::composition, gpui, input, input::bindings, gpu, clipboard_checks, std::io, libc;
alias el = module ui::elements;
alias edit = module text::editing;
const ROOT = (el::Key)1;
const FIELD = (el::Key)2;
const ACTION = (ui::Action)50;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("FIELD CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn el::ElementId? field(el::Tree* tree)
{
    el::Key[2] path = {ROOT, FIELD}; return tree.find(path[..]);
}
fn void? build(el::Tree* tree, edit::Buffer* value, bool commit = true, bool enabled = true, float width = 200, text_input::Controller* controller = null)
{
    composition::Preview preview;
    String displayed = value.value()!;
    edit::Selection selected = value.selection()!;
    if (controller && controller.composition.active)
    {
        preview = controller.composition.preview(value)!;
        displayed = preview.value()!; selected = preview.selected;
    }
    tree.@frame({0, 0, width, 80}, el::box(ROOT, 0).column(0, 0); el::Frame f)
    {
        el::Element description = el::box(FIELD, 56).inset(8).bg(ui::rgb(0x123456))
            .text_field(ACTION, displayed, 20, selected, ui::rgb(0xffffff)).enabled(enabled);
        if (controller && controller.composition.active) description = description.marked_text(preview.marked);
        (void)f.add(f.root()!, description)!;
        f.layout()!; f.prepaint()!; f.paint()!;
        if (commit) f.commit()!;
    }!;
}
fn void? scroll_frame(el::Tree* tree, el::ScrollHandle handle={}, bool commit=true)
{
    el::Element root=el::box(ROOT,0).column(0,0).scroll_xy();
    if (handle.registry) root=root.track_scroll(handle);
    tree.@frame({0,0,100,80},root; el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box(FIELD,120).width(el::px(160)).inset(8)
            .text_field(ACTION,"Hello",20,{5,5},ui::rgb(0xffffff)))!;
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn void diagonal_field(gpui::App* app)
{
    el::Tree tree; tree.init(app)!!; scroll_frame(&tree)!!;
    el::ElementId id=field(&tree)!!; tree.focus(id)!!; scroll_frame(&tree)!!;
    ui::Rect before=tree.text_caret(id)!!;
    uint hit=tree.text_hit(id,before.x-1,before.y+before.height/2)!!.offset;
    (void)tree.scroll_by(1,1,{20,10})!!;
    check(@fault_is(tree.text_caret(id),el::STALE_LAYOUT), "Diagonal container scroll blocks stale shaped caret queries");
    scroll_frame(&tree)!!;
    ui::Rect after=tree.text_caret(id)!!;
    float expected_x=before.x-20; float epsilon=0.01;
    check(after.x > expected_x-epsilon && after.x < expected_x+epsilon && after.y == before.y-10 && after.height == before.height,
        "Native shaped caret follows both container scroll axes without changing font metrics");
    check(tree.text_hit(id,after.x-1,after.y+after.height/2)!!.offset == hit && tree.focused()!!.equals(id),
        "Native shaped hit offset and keyed field focus survive two-axis translation");
    input::TextInput target=tree.text_input(true)!!;
    check(target.valid() && target.composing && target.target.tree == id.tree && target.target.slot == id.slot &&
        target.x == after.x && target.y == after.y && target.width == after.width && target.height == after.height,
        "Copied IME target geometry shares the translated clipped caret without native side effects");
    gpu::validate_scene(tree.quads()!!,tree.text_pixels()!!)!!;
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    handle.set_offset({20,10})!!; scroll_frame(&tree,handle)!!;
    ui::Rect prior=tree.text_caret(id)!!;
    handle.set_offset({40,20})!!; scroll_frame(&tree,handle,false)!!;
    check(handle.info()!!.pending && handle.offset()!!.x == 20 && tree.text_caret(id)!!.x == prior.x,
        "Aborted handle request preserves native shaped caret geometry and pending offset");
    scroll_frame(&tree,handle)!!;
    ui::Rect queued=tree.text_caret(id)!!; expected_x=prior.x-20;
    check(!handle.info()!!.pending && queued.x > expected_x-epsilon && queued.x < expected_x+epsilon && queued.y == prior.y-10 && tree.text_input()!!.x == queued.x,
        "Committed owned-handle request translates shaped caret and copied native target together");
    handle.release()!!; tree.close()!!; registry.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    edit::Buffer value = edit::buffer("Hello 😀")!!;
    text_input::Controller* controller = mem::new(text_input::Controller);
    defer mem::free(controller);
    tree.@frame({0, 0, 200, 80}, el::box(ROOT, 0).column(0, 0); el::Frame frame)
    {
        check(@fault_is(frame.add(frame.root()!!, el::box(FIELD, 56)
            .text_field(ACTION, "A😀", 20, {2, 2}, ui::rgb(0xffffff))), el::INVALID_ELEMENT),
            "Editable description rejects selection inside encoded scalar before insertion");
    }!!;
    build(&tree, &value)!!;
    el::ElementId id = field(&tree)!!;
    tree.focus(id)!!; build(&tree, &value)!!;
    check(tree.edit_action()!! == ACTION && tree.text_value(id)!! == value.value()!!, "Only committed focused text field exposes editing action");
    check(tree.key(input::Key.SPACE, true)!! == (ui::Action)0 && tree.key(input::Key.SPACE, false)!! == (ui::Action)0,
        "Space in text target cannot arm button activation");
    input::Event event = {.kind = input::Kind.TEXT, .scalar = (input::Scalar)'!'};
    (void)tree.dispatch(event)!!;
    check(controller.dispatch(&tree, id, &value, event)!!.text_changed && value.value()!! == "Hello 😀!", "Focused controller edits its model");
    check(@fault_is(controller.dispatch(&tree, id, &value, event), text_input::STALE_TEXT), "Further input requires geometry rebuilt from current text");
    build(&tree, &value)!!;
    event = {.kind = input::Kind.PRESS, .x = 9, .y = 25};
    (void)tree.dispatch(event)!!; (void)controller.dispatch(&tree, id, &value, event)!!;
    check(value.selection()!!.caret == 0, "Click hit testing places caret using shaped geometry");
    build(&tree, &value)!!;
    event = {.kind = input::Kind.MOVE, .x = 250, .y = 25};
    (void)tree.dispatch(event)!!; (void)controller.dispatch(&tree, id, &value, event)!!;
    check(value.selection()!!.anchor == 0 && value.selection()!!.caret == value.length, "Captured drag extends selection to nearest text edge");
    build(&tree, &value)!!;
    bool highlight = false;
    foreach (quad : tree.quads()!!)
    {
        if (quad.r == ui::rgb(0x355a88).r)
        {
            highlight = true;
            check(quad.x >= 8 && quad.x + quad.width <= 192 && quad.y >= 8 && quad.y + quad.height <= 48,
                "Selection highlight shares field content clip");
        }
    }
    check(highlight, "Selected field emits highlighted regions");
    clipboard_checks::reset();
    event = {.kind = input::Kind.KEY_DOWN, .key = input::Key.C, .modifiers = input::CONTROL};
    (void)tree.dispatch(event)!!;
    check(!controller.dispatch(&tree, id, &value, event, clipboard_checks::service())!!.changed() &&
        (String)clipboard_checks::data[:clipboard_checks::length] == value.value()!!,
        "Focused Ctrl C routes exact selection to injected service");
    edit::Buffer unpublished = edit::buffer("Different unpublished text")!!;
    build(&tree, &unpublished, false)!!;
    check(tree.text_value(id)!! == value.value()!!, "Aborted rebuild preserves committed text hit source");
    tree.window_focus(false)!!;
    uint writes = clipboard_checks::writes;
    check(!controller.dispatch(&tree, id, &value, {.kind = input::Kind.KEY_DOWN, .key = input::Key.C, .modifiers = input::CONTROL},
        clipboard_checks::service())!!.changed() && clipboard_checks::writes == writes, "Unfocused clipboard shortcut never calls service");
    check(!controller.dispatch(&tree, id, &value, {.kind = input::Kind.TEXT, .scalar = (input::Scalar)'X'})!!.changed(), "Window blur prevents editing");
    tree.window_focus(true)!!;
    controller.history.clear(); value = edit::buffer()!!;
    build(&tree, &value)!!;
    bool caret = false;
    foreach (quad : tree.quads()!!) if (quad.width == 1 && quad.height > 1) caret = true;
    check(caret, "Empty focused field paints font-height caret");
    controller.history.clear(); value = edit::buffer("á👨‍👩‍👧‍👦")!!;
    (void)value.command(edit::Command.HOME)!!;
    build(&tree, &value)!!;
    event = {.kind = input::Kind.KEY_DOWN, .key = input::Key.RIGHT};
    (void)tree.dispatch(event)!!;
    (void)controller.dispatch(&tree, id, &value, event)!!;
    check(value.selection()!!.caret == 3, "Field navigation follows extended cluster boundary");
    build(&tree, &value)!!;
    (void)tree.dispatch(event)!!;
    (void)controller.dispatch(&tree, id, &value, event)!!;
    check(value.selection()!!.caret == value.length, "Field navigation crosses joined emoji as one unit");
    char[edit::LIMIT] long_text;
    foreach (&c : long_text) *c = 'W';
    value = edit::buffer((String)long_text[..])!!;
    build(&tree, &value)!!;
    caret = false;
    foreach (quad : tree.quads()!!)
    {
        if (quad.width == 1 && quad.height > 1 && quad.r == 1)
        {
            caret = true;
            check(quad.x >= 8 && quad.x + quad.width <= 192, "Long-line caret stays within field content");
        }
    }
    check(caret && tree.text_hit(id, 190, 25)!!.offset >= edit::LIMIT - 4, "Long line exceeds one atlas tile while caret reveal and hit testing share offset");
    build(&tree, &value, true, true, 5000)!!;
    uint tiles = 0;
    float prior_right = 8;
    foreach (quad : tree.quads()!!)
    {
        if (!quad.uw) continue;
        tiles++;
        check(quad.x >= prior_right - 0.01f && quad.x + quad.width <= 4992, "Visible atlas tiles cannot double-blend adjacent chunks");
        prior_right = quad.x + quad.width;
    }
    check(tiles >= 3, "Wide field supports several atlas tiles without duplicating cached text capacity");
    gpu::validate_scene(tree.quads()!!, tree.text_pixels()!!)!!;
    unpublished = edit::buffer("short")!!;
    build(&tree, &unpublished, false, true, 5000)!!;
    check(tree.text_hit(id, 4990, 25)!!.offset >= edit::LIMIT - 4, "Aborted shrink cannot replace committed horizontal hit offset");
    build(&tree, &value, true, false)!!;
    check(!tree.edit_action()!! && !tree.focused()!!.slot, "Disabling field retires editing focus");
    check(@fault_is(tree.text_hit(id, 10, 20), el::NOT_EDITABLE), "Disabled field cannot expose live editing hit target");
    value = edit::buffer("A")!!; *controller = {}; build(&tree, &value)!!;
    id = field(&tree)!!; tree.focus(id)!!;
    clipboard_checks::reset();
    event = {.kind = input::Kind.KEY_DOWN, .key = input::Key.C, .modifiers = input::CONTROL,
        .key_text = input::key_text(input::KeyTextMode.REPLAY, "é😀")!!};
    check(controller.dispatch(&tree, id, &value, event, clipboard_checks::service())!!.text_changed && value.value()!! == "Aé😀" &&
        !clipboard_checks::writes && !clipboard_checks::reads, "Owned replay text bypasses clipboard interpretation and inserts once");
    build(&tree, &value)!!;
    (void)controller.dispatch(&tree, id, &value, {.kind = input::Kind.KEY_DOWN, .key = input::Key.Z, .modifiers = input::CONTROL})!!;
    check(value.value()!! == "A", "Controller replay remains one undo transaction");
    (void)value.command(edit::Command.SELECT_ALL)!!; build(&tree, &value)!!;
    clipboard_checks::reset();
    input::Key[3] clipboard_keys = {input::Key.C, input::Key.X, input::Key.V};
    foreach (index, key : clipboard_keys)
    {
        event = {.kind = input::Kind.KEY_DOWN, .key = key, .modifiers = input::CONTROL,
            .key_text = input::key_text(input::KeyTextMode.PREFER_CHARACTER, "^")!!, .key_ticket = {1, (ulong)index + 1}};
        check(!controller.dispatch(&tree, id, &value, event, clipboard_checks::service())!!.changed() && value.value()!! == "A" &&
            !clipboard_checks::writes && !clipboard_checks::reads, "Character-preferred key bypasses default clipboard commands");
    }
    foreach (key : clipboard_keys)
    {
        event = {.kind = input::Kind.KEY_DOWN, .key = key, .modifiers = input::CONTROL | input::FUNCTION};
        check(!controller.dispatch(&tree, id, &value, event, clipboard_checks::service())!!.changed() && value.value()!! == "A" &&
            !clipboard_checks::writes && !clipboard_checks::reads, "Function modifier cannot invoke default copy/cut/paste");
    }
    event = {.kind = input::Kind.KEY_DOWN, .key = input::Key.C, .modifiers = input::CONTROL | input::FUNCTION,
        .key_text = input::key_text(input::KeyTextMode.REPLAY, "λ")!!};
    check(controller.dispatch(&tree, id, &value, event, clipboard_checks::service())!!.text_changed && value.value()!! == "λ" &&
        !clipboard_checks::writes && !clipboard_checks::reads, "Function-modified owned literal still replays without clipboard interpretation");
    build(&tree, &value)!!;
    bindings::Keymap* map = mem::new(bindings::Keymap); defer mem::free(map); map.timeout_policy = bindings::TimeoutPolicy.NEEDED;
    bindings::Stroke[2] sequence = {{input::Key.J, (input::Modifiers)0}, {input::Key.H, (input::Modifiers)0}};
    (void)map.bind_sequence(sequence[..], ACTION)!!;
    el::ChordResult* pending = mem::new(el::ChordResult); defer mem::free(pending);
    event = {.kind = input::Kind.KEY_DOWN, .key = input::Key.J,
        .key_text = input::key_text(input::KeyTextMode.PREVIEW, "j")!!, .key_ticket = {1, 1}};
    tree.key_chords(map, event, 0, pending)!!;
    check(pending.pending && tree.chord_status(0)!!.has_timeout && tree.chord_status(0)!!.remaining_ms == 1000,
        "Focused editable field requires literal timeout under needed policy");
    tree.expire_chords(map, 1000, pending)!!;
    check(pending.count == 1 && pending.storage[0].key.text.value()!! == "j" && value.value()!! == "λ",
        "Required timeout returns owned literal without inserting preview directly");
    tree.close()!!; diagonal_field(&app); app.close()!!;
    io::printn("Text field checks passed: focus routing, shaped caret/click/drag selection, clipped highlight, horizontal reveal, stale-text guard, atomic hit source, empty/disabled/blur");
}

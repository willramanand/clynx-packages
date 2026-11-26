module composing_field_checks;
import ui, ui::elements, ui::text_input, text::editing, text::composition, text_field_checks, input, gpui, gpui::entity, std::io, libc;
alias el = module ui::elements;
alias edit = module text::editing;
alias field = module text_field_checks;
alias EditStore = entity::Store{edit::Buffer};
alias EditEntity = entity::Entity{edit::Buffer};
alias EditContext = entity::Context{edit::Buffer};
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("COMPOSING FIELD CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void? show(el::Tree* tree, edit::Buffer* value, text_input::Controller* controller, bool commit = true)
{
    field::build(tree, value, commit, true, 200, controller)!;
}
fn edit::Change? send(el::Tree* tree, text_input::Controller* controller, edit::Buffer* value, input::Event event)
{
    (void)tree.dispatch(event)!;
    return controller.dispatch(tree, field::field(tree)!, value, event);
}
fn input::Event update(String value, uint anchor, uint caret) =>
    {.kind = input::Kind.COMPOSITION_UPDATE, .composition = input::composition(value, anchor, caret)!!};
fn input::Event result(String value) =>
    {.kind = input::Kind.COMPOSITION_COMMIT, .composition = input::composition(value, (uint)value.len, (uint)value.len)!!};
fn void? publish(el::Tree* tree, gpui::App* app, EditEntity entity, text_input::Controller* controller)
{
    entity.@update(app; EditContext context)
    {
        edit::Buffer buffer = context.read()!;
        text_input::Controller candidate = *controller;
        if (candidate.dispatch(tree, field::field(tree)!, &buffer, result("saved"))!.changed()) context.set(buffer)!;
        *controller = candidate;
    }!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    text_input::Controller* controller = mem::new(text_input::Controller);
    defer mem::free(controller);
    edit::Buffer value = edit::buffer("abc")!!;
    (void)value.select(3, 1)!!;
    show(&tree, &value, controller)!!;
    el::ElementId id = field::field(&tree)!!;
    tree.focus(id)!!; show(&tree, &value, controller)!!;
    input::TextInput settings = tree.text_input()!!;
    check(settings.valid() && settings.target.tree == id.tree && settings.target.generation == id.generation &&
        settings.target.slot == id.slot && settings.x >= 8 && settings.x + settings.width <= 192,
        "Native input settings carry exact keyed identity and clipped committed caret geometry");
    check(!send(&tree, controller, &value, result("unstarted"))!!.changed() && value.value()!! == "abc", "Final input requires an explicit eligible start");
    (void)send(&tree, controller, &value, {.kind = input::Kind.COMPOSITION_START})!!;
    show(&tree, &value, controller)!!;
    (void)send(&tree, controller, &value, update("に😀", 3, 7))!!;
    show(&tree, &value, controller)!!;
    check(tree.text_value(id)!! == "aに😀" && value.value()!! == "abc" && !controller.history.count, "Provisional display leaves committed model/history unchanged");
    settings = tree.text_input(controller.composing)!!;
    check(settings.valid() && settings.composing && settings.x >= 8 && settings.x + settings.width <= 192 && settings.y + settings.height <= 48,
        "Provisional native candidate anchor shares committed presentation clipping");
    ui::Rect prior_caret = tree.text_caret(id)!!;
    bool underline = false;
    foreach (quad : tree.quads()!!)
    {
        if (quad.height == 1 && quad.width > 1 && quad.r == 1)
        {
            underline = true;
            check(quad.x >= 8 && quad.x + quad.width <= 192 && quad.y >= 8 && quad.y + quad.height <= 48, "Underline shares content clip");
        }
    }
    check(underline, "Marked range emits a visible underline");
    (void)send(&tree, controller, &value, {.kind = input::Kind.KEY_DOWN, .key = input::Key.BACKSPACE})!!;
    check(value.value()!! == "abc" && controller.composition.preedit()!! == "に😀", "Composition owns edit keys");
    (void)send(&tree, controller, &value, {.kind = input::Kind.KEY_DOWN, .key = input::Key.ESCAPE, .modifiers = input::FUNCTION})!!;
    (void)send(&tree, controller, &value, {.kind = input::Kind.KEY_DOWN, .key = input::Key.TAB, .modifiers = input::FUNCTION})!!;
    check(controller.composing && controller.composition.preedit()!! == "に😀" && tree.focused()!!.equals(id),
        "Function-modified Escape/Tab cannot leak into composition cancellation or focus traversal");
    (void)send(&tree, controller, &value, update("new", 3, 3))!!;
    show(&tree, &value, controller, false)!!;
    check(tree.text_value(id)!! == "aに😀", "Aborted frame preserves previous display/geometry");
    check(tree.text_caret(id)!!.x == prior_caret.x, "Aborted preedit frame cannot publish a new native candidate anchor");
    check(@fault_is(send(&tree, controller, &value, result("final")), text_input::STALE_TEXT), "Input rejects unpublished provisional geometry");
    show(&tree, &value, controller)!!;
    check(send(&tree, controller, &value, result("仮名"))!!.text_changed && value.value()!! == "a仮名" && controller.history.count == 2, "Final result records one content edit");
    show(&tree, &value, controller)!!;
    (void)send(&tree, controller, &value, update("次", 3, 3))!!;
    show(&tree, &value, controller)!!;
    (void)send(&tree, controller, &value, result("次"))!!;
    show(&tree, &value, controller)!!;
    check(value.value()!! == "a仮名次", "Result can be followed by new preedit in the same lifecycle");
    (void)send(&tree, controller, &value, {.kind = input::Kind.COMPOSITION_END})!!;
    show(&tree, &value, controller)!!;
    input::Event undo = {.kind = input::Kind.KEY_DOWN, .key = input::Key.Z, .modifiers = input::CONTROL};
    (void)send(&tree, controller, &value, undo)!!; show(&tree, &value, controller)!!;
    check(value.value()!! == "a仮名", "First undo removes only second finalized result");
    (void)send(&tree, controller, &value, undo)!!; show(&tree, &value, controller)!!;
    check(value.value()!! == "abc" && value.selection()!!.anchor == 3 && value.selection()!!.caret == 1, "Undo restores captured directional selection");
    (void)send(&tree, controller, &value, {.kind = input::Kind.COMPOSITION_START})!!; show(&tree, &value, controller)!!;
    (void)send(&tree, controller, &value, update("á", 1, 1))!!; show(&tree, &value, controller)!!;
    check(tree.text_value(id)!! == "aá", "Provisional scalar caret inside a grapheme is valid presentation data");
    check(@fault_is(send(&tree, controller, &value, update("a\nb", 0, 0)), composition::INVALID_PREEDIT) && controller.composition.preedit()!! == "á", "Invalid update preserves prior session");
    (void)send(&tree, controller, &value, {.kind = input::Kind.KEY_DOWN, .key = input::Key.ESCAPE})!!; show(&tree, &value, controller)!!;
    check(!controller.composing && !send(&tree, controller, &value, result("late"))!!.changed() && value.value()!! == "abc", "Escape rejects late results");
    (void)send(&tree, controller, &value, {.kind = input::Kind.COMPOSITION_START})!!; show(&tree, &value, controller)!!;
    (void)send(&tree, controller, &value, update("provisional", 11, 11))!!; show(&tree, &value, controller)!!;
    (void)send(&tree, controller, &value, {.kind = input::Kind.PRESS, .x = 190, .y = 25})!!; show(&tree, &value, controller)!!;
    check(!controller.composing && value.value()!! == "abc" && value.selection()!!.caret == 3, "Click cancels preedit and maps display hit back to committed text");
    check(!send(&tree, controller, &value, result("late"))!!.changed(), "Click cancellation gates delayed final input");
    (void)send(&tree, controller, &value, {.kind = input::Kind.COMPOSITION_START})!!; show(&tree, &value, controller)!!;
    (void)send(&tree, controller, &value, {.kind = input::Kind.FOCUS_OUT})!!;
    check(!controller.composing && !controller.composition.active && value.value()!! == "abc", "Blur discards only preedit");
    check(!tree.text_input()!!.target.slot, "Unfocused window disables native composition association");
    tree.window_focus(true)!!; show(&tree, &value, controller)!!;
    (void)send(&tree, controller, &value, {.kind = input::Kind.COMPOSITION_START})!!; show(&tree, &value, controller)!!;
    (void)send(&tree, controller, &value, {.kind = input::Kind.RESIZE, .size = {200, 80}})!!; show(&tree, &value, controller)!!;
    check(!controller.composing && !send(&tree, controller, &value, result("late"))!!.changed(), "Resize rejects late results");
    (void)send(&tree, controller, &value, {.kind = input::Kind.COMPOSITION_START})!!; show(&tree, &value, controller)!!;
    (void)send(&tree, controller, &value, update("に", 3, 3))!!; show(&tree, &value, controller)!!;
    (void)send(&tree, controller, &value, {.kind = input::Kind.KEYBOARD_LAYOUT})!!; show(&tree, &value, controller)!!;
    check(!controller.composing && value.value()!! == "abc" && !send(&tree, controller, &value, result("late"))!!.changed(),
        "Keyboard layout notification discards only preedit and rejects late results");
    (void)send(&tree, controller, &value, {.kind = input::Kind.COMPOSITION_START})!!; show(&tree, &value, controller)!!;
    (void)send(&tree, controller, &value, {.kind = input::Kind.KEY_DOWN, .key = input::Key.TAB})!!; show(&tree, &value, controller)!!;
    check(!controller.composing, "One-target Tab wrap cancels composition authority");
    (void)send(&tree, controller, &value, {.kind = input::Kind.COMPOSITION_START})!!; show(&tree, &value, controller)!!;
    EditStore* store = mem::new(EditStore);
    store.init(&app)!!;
    EditEntity entity = store.new(value)!!;
    uint history_count = controller.history.count;
    app.pending_count = gpui::LIMIT;
    check(@fault_is(publish(&tree, &app, entity, controller), gpui::CAPACITY), "Entity admission can reject a staged final result");
    check(entity.read(&app)!!.value()!! == "abc" && controller.composition.active && controller.history.count == history_count,
        "Failed entity publication preserves original buffer, active session and history");
    app.pending_count = 0;
    entity.release()!!; store.close()!!; mem::free(store);
    tree.@frame({0, 0, 200, 80}, el::box(field::ROOT, 0).column(0, 0); el::Frame frame) { frame.finish()!!; }!!;
    check(!tree.focused()!!.slot, "Removing target retires its focus identity");
    field::build(&tree, &value)!!;
    el::ElementId replacement = field::field(&tree)!!;
    check(!replacement.equals(id), "Reappearing field receives a different generation");
    tree.focus(replacement)!!;
    check(!send(&tree, controller, &value, result("late"))!!.changed() && !controller.composing && value.value()!! == "abc",
        "Retired generation cannot pass composition authority to a replacement field");
    tree.close()!!; app.close()!!;
    io::printn("Composing field checks passed: provisional paint/clip, scalar caret, staged display, undo, key ownership, cancellation and late-result rejection");
}

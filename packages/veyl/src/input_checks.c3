module input_checks;
import input, ui, ui::elements, platform::raw @public, gpui, libc, std::io, std::math;
alias el = module ui::elements;
const ROOT = (el::Key)1;
excuse { EXPECTED_EXIT }
fn void check(bool condition, String message)
{
    if (!condition) { io::eprintfn("INPUT/FOCUS CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn el::Element button(el::Key key, uint action) => el::box(key, 30).bg(ui::rgb(0x445566)).on_click((ui::Action)action);
fn el::ElementId? id(el::Tree* tree, el::Key key)
{
    el::Key[2] path = {ROOT, key}; return tree.find(path[..]);
}
fn void? build(el::Tree* tree, bool reversed = false, bool omit = false, bool disabled = false, uint action = 1, float height = 120, bool commit = true)
{
    tree.@frame({0, 0, 100, height}, el::box(ROOT, 0).column(0, 0); el::Frame frame)
    {
        el::Node root = frame.root()!;
        if (reversed) (void)frame.add(root, button((el::Key)3, 2))!;
        if (!omit) (void)frame.add(root, button((el::Key)2, action).enabled(!disabled))!;
        if (!reversed) (void)frame.add(root, button((el::Key)3, 2))!;
        (void)frame.add(root, button((el::Key)4, 3).focusable(false))!;
        if (commit) frame.finish()!;
    }!;
}
fn void normalization()
{
    check(raw::verify_input_abi(), "Independent native/C3 facts must match");
    raw::Input native;
    native.width = 100; native.height = 120;
    native.count = 3;
    native.events[0] = {.kind = 2, .x = 1, .y = 10};
    native.events[1] = {.kind = 3, .x = 50, .y = 70};
    native.events[2] = {.kind = 4, .x = 5, .y = 20, .delta = -0.25f};
    input::Batch batch = raw::normalize(&native)!!;
    check(batch.events()!!.len == 3 && batch.storage[0].kind == input::Kind.PRESS && batch.storage[1].y == 70 && batch.storage[2].delta == -0.25f, "Owned typed batch preserves per-event data");
    native.events[1].kind = 999;
    check(@fault_is(raw::normalize(&native), input::INVALID_EVENT), "Invalid later packet rejects whole batch");
    native.events[1].kind = 3;
    native.events[1].modifiers = 8;
    check(@fault_is(raw::normalize(&native), input::INVALID_EVENT), "Unknown modifiers reject");
    native.events[1].modifiers = 0;
    native.events[1].kind = 6; native.events[1].key = 99;
    check(@fault_is(raw::normalize(&native), input::INVALID_EVENT), "Unknown key rejects before enum conversion");
    native.count = 129;
    check(@fault_is(raw::normalize(&native), input::INVALID_EVENT), "Raw count is checked before array access");
    native.overflow = 1;
    check(@fault_is(raw::normalize(&native), input::OVERFLOW), "Overflow cannot publish partial batch");
    batch.count = 129;
    check(@fault_is(batch.events(), input::INVALID_EVENT), "Public batch slice count checked");
    native.overflow = 0; native.count = 0;
    float infinity = (float)math::FLOAT_MAX; infinity *= 2;
    native.mouse_x = infinity;
    check(@fault_is(raw::normalize(&native), input::INVALID_EVENT), "Batch summary coordinates must also be finite");
}
fn void focus_and_activation()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    build(&tree)!!;
    el::ElementId first = id(&tree, (el::Key)2)!!;
    el::ElementId second = id(&tree, (el::Key)3)!!;
    el::ElementId excluded = id(&tree, (el::Key)4)!!;
    check(@fault_is(tree.focus(excluded), el::NOT_FOCUSABLE), "Nonfocusable action rejects programmatic focus");
    (void)tree.key(input::Key.TAB, true)!!;
    check(tree.focused()!!.equals(first), "First Tab selects first visible focus target");
    (void)tree.key(input::Key.TAB, true, true)!!;
    check(tree.focused()!!.equals(first), "Tab repeat cannot walk focus repeatedly");
    (void)tree.key(input::Key.TAB, true)!!;
    check(tree.focused()!!.equals(second), "Tab advances in committed order");
    (void)tree.key(input::Key.TAB, true, false, input::SHIFT)!!;
    check(tree.focused()!!.equals(first), "Shift+Tab reverses traversal");
    check(tree.key(input::Key.ENTER, false)!! == (ui::Action)0, "Keyup without down cannot activate");
    (void)tree.key(input::Key.ENTER, true)!!;
    (void)tree.key(input::Key.ENTER, true, true)!!;
    build(&tree, true)!!;
    check(tree.focused()!!.equals(first), "Reorder retains keyed focus/held action");
    check(tree.key(input::Key.ENTER, false)!! == (ui::Action)1 && tree.activations(first)!! == 1, "Matching release activates once after reorder");
    check(tree.key(input::Key.ENTER, false)!! == (ui::Action)0, "Second keyup cannot activate again");
    (void)tree.key(input::Key.SPACE, true)!!;
    tree.focus(second)!!;
    check(tree.key(input::Key.SPACE, false)!! == (ui::Action)0, "Focus change cancels held activation");
    (void)tree.key(input::Key.SPACE, true)!!;
    tree.window_focus(false)!!;
    check(tree.key(input::Key.SPACE, false)!! == (ui::Action)0, "Blur cancels held activation");
    tree.window_focus(true)!!;
    check(tree.focused()!!.equals(second) && tree.key(input::Key.SPACE, false)!! == (ui::Action)0, "Refocus retains logical target without resurrecting key hold");
    (void)tree.key(input::Key.ENTER, true, false, input::CONTROL)!!;
    check(tree.key(input::Key.ENTER, false)!! == (ui::Action)0, "Modified shortcut cannot arm button");
    tree.focus(first)!!;
    (void)tree.key(input::Key.SPACE, true)!!;
    build(&tree, false, false, false, 8)!!;
    check(tree.key(input::Key.SPACE, false)!! == (ui::Action)0, "Action replacement cannot inherit held key");
    build(&tree, false, false, true)!!;
    check(!tree.focused()!!.slot && @fault_is(tree.focus(first), el::NOT_FOCUSABLE), "Disabled action leaves focus/hit order");
    build(&tree)!!;
    (void)tree.dispatch({.kind = input::Kind.PRESS, .x = 1, .y = 1})!!;
    build(&tree, false, false, true)!!;
    build(&tree)!!;
    check(tree.dispatch({.kind = input::Kind.RELEASE, .x = 1, .y = 1})!! == (ui::Action)0,
        "Disable then re-enable cannot resurrect an earlier pointer press");
    build(&tree)!!; tree.focus(first)!!;
    build(&tree, false, true, false, 1, 120, false)!!;
    check(tree.focused()!!.equals(first), "Aborted candidate cannot clear current focus");
    build(&tree, false, true)!!;
    check(!tree.focused()!!.slot, "Removal retires focus");
    build(&tree)!!;
    check(@fault_is(tree.focus(first), el::STALE_ELEMENT), "Slot reuse cannot revive stale focus identity");
    first = id(&tree, (el::Key)2)!!;
    tree.focus(first)!!;
    build(&tree, true, false, false, 1, 30)!!;
    check(!tree.focused()!!.slot, "Fully clipped target leaves focus order");
    (void)tree.key(input::Key.TAB, true)!!;
    check(tree.focused()!!.equals(second), "Only visible target receives Tab");
    (void)tree.key(input::Key.ENTER, true)!!;
    (void)tree.key(input::Key.TAB, true)!!;
    check(tree.key(input::Key.ENTER, false)!! == (ui::Action)0, "Tab cancels held activation even when one target wraps to itself");
    tree.close()!!; app.close()!!;
}
fn void ordered_dispatch()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    build(&tree)!!;
    check(tree.dispatch({.kind = input::Kind.PRESS, .x = 1, .y = 1})!! == (ui::Action)0, "Press arms without activating");
    check(tree.dispatch({.kind = input::Kind.RELEASE, .x = 1, .y = 31})!! == (ui::Action)0, "Release uses its own position, not final batch coordinates");
    (void)tree.dispatch({.kind = input::Kind.PRESS, .x = 1, .y = 1})!!;
    check(tree.dispatch({.kind = input::Kind.RELEASE, .x = 1, .y = 1})!! == (ui::Action)1, "First ordered click activates");
    build(&tree, true)!!;
    (void)tree.dispatch({.kind = input::Kind.PRESS, .x = 1, .y = 1})!!;
    check(tree.dispatch({.kind = input::Kind.RELEASE, .x = 1, .y = 1})!! == (ui::Action)2, "Later event observes rebuilt order");
    (void)tree.dispatch({.kind = input::Kind.PRESS, .x = 1, .y = 1})!!;
    (void)tree.dispatch({.kind = input::Kind.CANCEL})!!;
    check(tree.dispatch({.kind = input::Kind.RELEASE, .x = 1, .y = 1})!! == (ui::Action)0, "Capture cancellation cannot fabricate release action");
    (void)tree.key(input::Key.ENTER, true)!!;
    (void)tree.dispatch({.kind = input::Kind.RESIZE, .size = {200, 100}})!!;
    check(@fault_is(tree.key(input::Key.ENTER, false), el::STALE_LAYOUT), "Resize blocks stale keyboard dispatch");
    build(&tree)!!;
    check(tree.key(input::Key.ENTER, false)!! == (ui::Action)0, "Resize cancels held keyboard state");
    tree.focus(id(&tree, (el::Key)2)!!)!!;
    build(&tree)!!;
    bool outline = false;
    foreach (q : tree.quads()!!)
    {
        if (q.r > 0.9f && q.g > 0.7f)
        {
            outline = true;
            check(q.x >= 0 && q.y >= 0 && q.x + q.width <= 100 && q.y + q.height <= 30, "Focus outline shares target clip");
        }
    }
    check(outline, "Focused target paints a visible outline");
    tree.close()!!; app.close()!!;
}
fn void run()
{
    normalization(); focus_and_activation(); ordered_dispatch();
    io::printfn("Ordered input/focus checks passed: %d native ABI facts, validation, traversal, keyed expiry, blur/repeat/cancel and release activation", raw::INPUT_FACTS.len);
}

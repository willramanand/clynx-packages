module action_checks;
import ui, ui::elements, gpui, std::io, libc;
alias el = module ui::elements;
const ROOT = (el::Key)1;
const MIDDLE = (el::Key)2;
const LEAF = (el::Key)3;
const SIBLING = (el::Key)4;
const ACTION = (ui::Action)7;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("ACTION CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn el::ElementId? leaf(el::Tree* tree)
{
    el::Key[3] path = {ROOT, MIDDLE, LEAF}; return tree.find(path[..]);
}
fn el::ElementId? root(el::Tree* tree)
{
    el::Key[1] path = {ROOT}; return tree.find(path[..]);
}
fn void? build(el::Tree* tree, bool commit = true, bool reversed = false, bool middle_enabled = true, bool include_leaf = true)
{
    tree.@frame({0, 0, 100, 150}, el::box(ROOT, 0).column(0, 0).capture_action(ACTION).on_action(ACTION); el::Frame frame)
    {
        el::Node parent = frame.root()!;
        if (reversed) (void)frame.add(parent, el::box(SIBLING, 20).on_click((ui::Action)8).on_action(ACTION))!;
        el::Node middle = frame.add(parent, el::box(MIDDLE, 60).column(0, 0).enabled(middle_enabled)
            .capture_action(ACTION).on_action(ACTION))!;
        if (include_leaf) (void)frame.add(middle, el::box(LEAF, 24).on_click(ACTION).capture_action(ACTION).on_action(ACTION))!;
        if (!reversed) (void)frame.add(parent, el::box(SIBLING, 20).on_click((ui::Action)8).on_action(ACTION))!;
        frame.layout()!; frame.prepaint()!; frame.paint()!;
        if (commit) frame.commit()!;
    }!;
}
fn uint? drain(el::Tree* tree, el::ActionRoute* route)
{
    uint count = 0;
    while (true)
    {
        el::ActionStep step = tree.next_action(route)!;
        if (!step.present) return count;
        count++; route.propagate();
    }
}
fn void run()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    build(&tree)!!;
    el::ElementId target = leaf(&tree)!!;
    el::ActionRoute unfocused = tree.action_route(ACTION)!!;
    check(unfocused.origin.equals(root(&tree)!!) && drain(&tree, &unfocused)!! == 2, "No focused element routes programmatic actions through the root");
    tree.focus(target)!!;
    el::ActionRoute route = tree.action_route(ACTION)!!;
    check(route.count == 6 && route.origin.equals(target), "Default action origin is keyed focus and includes only its ancestors");
    uint[6] expected_depth = {1, 2, 3, 3, 2, 1};
    for (uint i = 0; i < 6; i++)
    {
        el::ActionStep step = tree.next_action(&route)!!;
        check(step.present && step.entry.action == ACTION && step.entry.phase == (i < 3 ? el::ActionPhase.CAPTURE : el::ActionPhase.BUBBLE),
            "Action capture precedes bubble in the expected order");
        el::Key[3] path = {ROOT, MIDDLE, LEAF};
        check(step.entry.handler.equals(tree.find(path[:expected_depth[i]])!!), "Each delivery follows exact committed ancestry");
        route.propagate();
    }
    check(!tree.next_action(&route)!!.present, "Exhausted route has no further handler");
    route = tree.action_route(ACTION)!!;
    el::Key[2] moved_focus = {ROOT, SIBLING};
    tree.focus(tree.find(moved_focus[..])!!)!!;
    check(drain(&tree, &route)!! == 6 && route.origin.equals(target), "In-flight route keeps its captured origin when focus moves");
    route = tree.action_route(ACTION)!!;
    check(drain(&tree, &route)!! == 3, "A new dispatch observes the new focused ancestry");
    tree.focus(target)!!;
    route = tree.action_route(ACTION)!!;
    for (uint i = 0; i < 4; i++) check(tree.next_action(&route)!!.present, "Capture continues into the first bubble handler");
    check(!tree.next_action(&route)!!.present, "Bubble stops by default");
    route.propagate(); check(tree.next_action(&route)!!.present, "Explicit propagation resumes the ancestor bubble path");
    route = tree.action_route(ACTION)!!;
    check(tree.next_action(&route)!!.present, "First capture delivery available"); route.stop(); route.propagate();
    check(!tree.next_action(&route)!!.present, "Explicit stop cannot be undone by propagate");
    route = tree.action_route(ACTION, root(&tree)!!)!!;
    check(drain(&tree, &route)!! == 2, "Explicit programmatic origin can select the root instead of focused leaf");
    route = tree.action_route((ui::Action)99)!!;
    check(!tree.next_action(&route)!!.present, "Unhandled action is an empty route");
    check(@fault_is(tree.action_route((ui::Action)0), el::INVALID_ACTION), "Zero action cannot be dispatched");

    route = tree.action_route(ACTION)!!;
    build(&tree, false, true)!!;
    check(drain(&tree, &route)!! == 6 && leaf(&tree)!!.equals(target), "Aborted frame preserves action listeners, origin identity and route epoch");
    route = tree.action_route(ACTION)!!;
    build(&tree, true, true)!!;
    check(@fault_is(tree.next_action(&route), el::STALE_ROUTE), "Committed rebuild rejects previously captured route even when identities survive");
    check(leaf(&tree)!!.equals(target), "Keyed reorder preserves origin identity");
    route = tree.action_route(ACTION)!!;
    check(drain(&tree, &route)!! == 6, "Fresh reordered route retains ancestor order");
    build(&tree, true, false, false)!!;
    route = tree.action_route(ACTION, target)!!;
    check(drain(&tree, &route)!! == 4, "Disabled listener node is skipped without changing other declared ancestors");
    build(&tree)!!;
    route = tree.action_route(ACTION)!!;
    el::Key[2] sibling_path = {ROOT, SIBLING};
    route.entries[0].handler = tree.find(sibling_path[..])!!;
    check(@fault_is(tree.next_action(&route), el::INVALID_ROUTE), "A forged sibling cannot replace an ancestor delivery");
    route = tree.action_route(ACTION)!!; route.count = el::DEPTH * 2 + 1;
    check(@fault_is(tree.next_action(&route), el::INVALID_ROUTE), "Forged route count rejects before indexing");
    route = tree.action_route(ACTION)!!; route.cursor = route.count + 1;
    check(@fault_is(tree.next_action(&route), el::INVALID_ROUTE), "Forged cursor rejects before indexing");
    route = tree.action_route(ACTION)!!;
    tree.@frame({0, 0, 100, 150}, el::box(ROOT, 0).column(0, 0); el::Frame frame)
    {
        check(@fault_is(tree.next_action(&route), el::FRAME_BUSY), "Dispatch cannot inspect a partially built frame");
        check(@fault_is(frame.add(frame.root()!!, el::box((el::Key)8, 20).on_action(ACTION).on_action(ACTION)), el::INVALID_ELEMENT),
            "Duplicate action/phase declarations reject transactionally");
        el::Element too_many = el::box((el::Key)9, 20);
        for (uint i = 0; i <= el::ACTION_LISTENERS; i++) too_many = too_many.on_action((ui::Action)(i + 1));
        check(@fault_is(frame.add(frame.root()!!, too_many), el::INVALID_ELEMENT), "Listener capacity rejects without overflowing descriptor storage");
    }!!;
    check(drain(&tree, &route)!! == 6, "Failed/abandoned registration does not replace prior action state");

    el::Tree other; other.init(&app)!!; build(&other)!!;
    route = tree.action_route(ACTION)!!;
    check(@fault_is(other.next_action(&route), el::STALE_ROUTE), "A foreign tree cannot consume a route");
    other.close()!!;
    build(&tree, true, false, true, false)!!;
    check(@fault_is(tree.action_route(ACTION, target), el::STALE_ELEMENT), "Retired origin cannot be used for new dispatch");
    build(&tree)!!;
    check(!leaf(&tree)!!.equals(target), "Reappearing origin receives a new generation");
    el::ElementId deep;
    tree.@frame({0, 0, 100, 150}, el::box((el::Key)100, 0).column(0, 0).capture_action(ACTION).on_action(ACTION); el::Frame frame)
    {
        el::Node parent = frame.root()!!;
        for (uint i = 1; i < el::DEFAULT_DEPTH; i++) parent = frame.add(parent, el::box((el::Key)(100 + i), 1).column(0, 0).capture_action(ACTION).on_action(ACTION))!!;
        frame.layout()!!; frame.prepaint()!!; deep = frame.id(parent)!!; frame.paint()!!; frame.commit()!!;
    }!!;
    route = tree.action_route(ACTION, deep)!!;
    check(drain(&tree, &route)!! == el::DEFAULT_DEPTH * 2, "Maximum supported ancestor depth admits every capture/bubble delivery");
    tree.close()!!;
    check(@fault_is(tree.next_action(&route), el::TREE_CLOSED), "Closed tree rejects route use");
    app.close()!!;
    io::printn("Action checks passed: keyed capture/bubble order, default/explicit propagation, atomic listeners, stale/foreign routes, retirement and capacity");
}

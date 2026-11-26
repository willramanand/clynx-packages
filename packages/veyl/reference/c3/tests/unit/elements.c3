module element_checks;
import ui, ui::elements, gpu, gpui, ownership, std::io, std::math, libc;
alias el = module ui::elements;
const ROOT = (el::Key)1;
const FIRST = (el::Key)2;
const SECOND = (el::Key)3;
const ACTION = (ui::Action)7;
excuse { EXPECTED_EXIT }

fn void check(bool condition, String message)
{
    if (!condition) { io::eprintfn("ELEMENT CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn el::Element root() => el::box(ROOT, 0).column(10, 5).bg(ui::rgb(0x112233));
fn el::Element target(el::Key key, ui::Action action = ACTION) => el::box(key, 30).bg(ui::rgb(0x445566)).on_click(action);
fn el::ElementId? find(el::Tree* tree, el::Key key)
{
    el::Key[2] path = {ROOT, key};
    return tree.find(path[..]);
}
fn void? two(el::Tree* tree, bool reversed = false, bool omit_first = false, ui::Action action = ACTION)
{
    tree.@frame({0, 0, 200, 160}, root(); el::Frame frame)
    {
        el::Node parent = frame.root()!;
        if (reversed) (void)frame.add(parent, target(SECOND))!;
        if (!omit_first) (void)frame.add(parent, target(FIRST, action))!;
        if (!reversed) (void)frame.add(parent, target(SECOND))!;
        frame.finish()!;
    }!;
}
fn void? early_exit(el::Tree* tree)
{
    tree.@frame({0, 0, 200, 160}, root(); el::Frame frame)
    {
        (void)frame.add(frame.root()!, target((el::Key)99))!;
        return EXPECTED_EXIT~;
    }!;
}
fn ui::Action? press(el::Tree* tree, float y) => tree.pointer({10, y, true, false, true, false});
fn ui::Action? release(el::Tree* tree, float y) => tree.pointer({10, y, false, true, false, false});

fn void phases_and_text()
{
    gpui::App app;
    app.init()!!;
    el::Tree tree;
    tree.init(&app)!!;
    float infinity = (float)math::FLOAT_MAX;
    infinity *= 2;
    check(@fault_is(tree.pointer({.x = infinity, .y = 0}), el::INVALID_ELEMENT), "Nonfinite pointer coordinate rejected");
    check(@fault_is(app.close(), ownership::OWNERS_REMAIN), "App must outlive tree");
    el::Frame escaped;
    el::Node old_node;
    tree.@frame({0, 0, 200, 160}, root(); el::Frame frame)
    {
        escaped = frame; old_node = frame.root()!!;
        check(@fault_is(frame.paint(), el::WRONG_PHASE), "Cannot paint before prepaint");
        check(@fault_is(frame.commit(), el::WRONG_PHASE), "Cannot commit before paint");
        check(@fault_is(frame.bounds(old_node), el::WRONG_PHASE), "Layout bounds unavailable during build");
        check(@fault_is(tree.close(), el::FRAME_BUSY), "Cannot close active frame");
        check(@fault_is(two(&tree), el::FRAME_BUSY), "Cannot nest frames");
        char[1] label = {'A'};
        (void)frame.add(old_node, el::box(FIRST, 14).label((String)label[..], 1, ui::rgb(0xffffff)))!!;
        label[0] = 'B';
        (void)frame.add(old_node, el::box(SECOND, 14).label((String)label[..], 1, ui::rgb(0xffffff)))!!;
        label[0] = 'C';
        (void)frame.add(old_node, el::box((el::Key)4, 14).label((String)label[..], 1, ui::rgb(0xffffff)))!!;
        frame.layout()!!;
        check(@fault_is(frame.add(old_node, target((el::Key)4)), el::WRONG_PHASE), "Build is closed after layout");
        check(@fault_is(frame.layout(), el::WRONG_PHASE), "Layout executes once");
        frame.prepaint()!!;
        check(@fault_is(frame.prepaint(), el::WRONG_PHASE), "Prepaint executes once");
        frame.paint()!!;
        check(@fault_is(frame.paint(), el::WRONG_PHASE), "Paint executes once");
        frame.commit()!!;
        check(@fault_is(frame.root(), el::STALE_FRAME), "Commit consumes frame");
    }!!;
    ui::Scene* expected = mem::new(ui::Scene);
    defer mem::free(expected);
    expected.quad({0, 0, 200, 160}, ui::rgb(0x112233))!!;
    expected.text("A", 10, 13.5f, 1, ui::rgb(0xffffff))!!;
    expected.text("B", 10, 32.5f, 1, ui::rgb(0xffffff))!!;
    expected.text("C", 10, 51.5f, 1, ui::rgb(0xffffff))!!;
    gpu::Quad[] actual = tree.quads()!!;
    gpu::Quad[] reference = expected.paint();
    check(actual.len == reference.len, "Each copied label must paint exactly its own bytes");
    foreach (index, quad : actual)
    {
        check(quad.x == reference[index].x && quad.y == reference[index].y && quad.width == reference[index].width && quad.height == reference[index].height,
            "Copied text must preserve content and layout after caller changes buffer");
    }
    check(@fault_is(escaped.root(), el::STALE_FRAME), "Escaped frame must expire");
    tree.@frame({0, 0, 200, 160}, root(); el::Frame frame)
    {
        check(@fault_is(frame.add(old_node, target(FIRST)), el::STALE_NODE), "Frame reuse cannot revive transient node");
        check(@fault_is(escaped.layout(), el::STALE_FRAME), "Frame reuse cannot revive copied frame");
        // Normal scope exit without commit aborts too.
    }!!;
    el::Tree copied = tree;
    check(@fault_is(copied.quads(), el::TREE_MOVED), "Copied tree must reject use");
    tree.close()!!;
    check(@fault_is(tree.quads(), el::TREE_CLOSED), "Closed tree rejects use");
    app.close()!!;
}

fn void identity_and_pointer()
{
    gpui::App app;
    app.init()!!;
    el::Tree tree;
    tree.init(&app)!!;
    two(&tree)!!;
    el::ElementId first = find(&tree, FIRST)!!;
    el::ElementId second = find(&tree, SECOND)!!;
    check(tree.hit(10, 10)!!.id.equals(first), "Hit uses computed layout");
    check(!tree.hit(190, 10)!!.action, "Right edge is exclusive");
    (void)press(&tree, 10)!!;
    two(&tree, true)!!;
    check(find(&tree, FIRST)!!.equals(first) && find(&tree, SECOND)!!.equals(second), "Sibling reorder preserves keyed identity");
    check(release(&tree, 10)!! == (ui::Action)0, "Same action at old position must not redirect activation");
    (void)press(&tree, 45)!!;
    two(&tree)!!;
    check(release(&tree, 10)!! == ACTION && tree.activations(first)!! == 1, "Press follows identity to its new bounds");
    (void)press(&tree, 10)!!;
    (void)tree.pointer({10, 10, false, false, false, true})!!;
    check(release(&tree, 10)!! == (ui::Action)0, "Capture cancellation clears press");
    (void)press(&tree, 10)!!;
    two(&tree, false, true)!!;
    check(@fault_is(tree.activations(first), el::STALE_ELEMENT), "Omission retires identity");
    two(&tree)!!;
    el::ElementId reintroduced = find(&tree, FIRST)!!;
    check(!reintroduced.equals(first) && tree.activations(reintroduced)!! == 0, "Reappearance is a new generation/state");
    check(release(&tree, 10)!! == (ui::Action)0, "Removed press cannot revive on reappearance");
    (void)press(&tree, 10)!!;
    two(&tree, false, false, (ui::Action)8)!!;
    check(release(&tree, 10)!! == (ui::Action)0, "Changed action cannot inherit old press");
    tree.@frame({0, 0, 200, 160}, root(); el::Frame frame)
    {
        el::Node parent = frame.add(frame.root()!!, el::box((el::Key)9, 80).column(0, 0))!!;
        (void)frame.add(parent, target(FIRST))!!;
        frame.finish()!!;
    }!!;
    check(@fault_is(tree.activations(reintroduced), el::STALE_ELEMENT), "Reparenting retires old path");
    el::Key[3] path = {ROOT, (el::Key)9, FIRST};
    check(!tree.find(path[..])!!.equals(reintroduced), "Identity includes exact ancestor path");
    tree.close()!!;
    app.close()!!;
}

fn void failure_and_order()
{
    gpui::App app;
    app.init()!!;
    el::Tree tree;
    tree.init(&app, el::LEGACY_TREE_LIMITS)!!;
    two(&tree)!!;
    el::ElementId first = find(&tree, FIRST)!!;
    sz count = tree.quads()!!.len;
    check(@fault_is(early_exit(&tree), EXPECTED_EXIT), "Error exit propagates");
    check(find(&tree, FIRST)!!.equals(first) && tree.quads()!!.len == count, "Fault preserves committed output/identity");
    el::ElementId unpublished;
    tree.@frame({0, 0, 200, 160}, root(); el::Frame frame)
    {
        el::Node node = frame.add(frame.root()!!, target((el::Key)99))!!;
        frame.layout()!!; frame.prepaint()!!;
        unpublished = frame.id(node)!!;
    }!!;
    tree.@frame({0, 0, 200, 160}, root(); el::Frame frame)
    {
        (void)frame.add(frame.root()!!, target((el::Key)98))!!;
        frame.finish()!!;
    }!!;
    check(@fault_is(tree.activations(unpublished), el::STALE_ELEMENT), "Aborted generation cannot revive for another key");
    two(&tree)!!;
    first = find(&tree, FIRST)!!;
    // Keep the whole capacity fixture inside the new mandatory viewport clip.
    tree.@frame({0, 0, 30000, 160}, root(); el::Frame frame)
    {
        el::Node parent = frame.root()!!;
        (void)frame.add(parent, target(FIRST))!!;
        check(@fault_is(frame.add(parent, target(FIRST)), el::DUPLICATE_KEY), "Duplicate sibling key rejects before insertion");
        char[4096] text;
        foreach (&c : text) *c = 'W';
        (void)frame.add(parent, el::box(SECOND, 14).label((String)text[..], 1, ui::rgb(0xffffff)))!!;
        check(@fault_is(frame.add(parent, el::box((el::Key)4, 14).label("A", 1, ui::rgb(0xffffff))), el::CAPACITY), "Text arena exhaustion is explicit");
        frame.layout()!!; frame.prepaint()!!;
        check(@fault_is(frame.paint(), ui::SCENE_FULL), "Paint overflow is explicit");
        check(@fault_is(frame.commit(), el::WRONG_PHASE), "Failed paint cannot commit");
    }!!;
    check(find(&tree, FIRST)!!.equals(first) && tree.quads()!!.len == count, "Paint failure preserves prior frame");
    tree.@frame({0, 0, 200, 160}, el::box(ROOT, 0).column(0, 0); el::Frame frame)
    {
        el::Node root_node = frame.root()!!;
        el::Node a = frame.add(root_node, target(FIRST).column(0, 0))!!;
        (void)frame.add(root_node, target(SECOND))!!;
        // Added late, but remains inside its parent's subtree for paint/hit order.
        (void)frame.add(a, target((el::Key)4).bg(ui::rgb(0xff0000)))!!;
        (void)frame.add(a, target((el::Key)5).bg(ui::rgb(0x00ff00)))!!;
        frame.finish()!!;
    }!!;
    check(tree.hit(1, 31)!!.id.equals(find(&tree, SECOND)!!), "Hit order follows depth-first paint, not insertion order");
    check(tree.quads()!![3].r == ui::rgb(0x445566).r, "Sibling paints after complete preceding subtree");
    tree.close()!!;
    app.close()!!;
}

fn void capacity_and_validation()
{
    gpui::App app;
    app.init()!!;
    el::Tree tree;
    tree.init(&app,el::LEGACY_TREE_LIMITS)!!;
    tree.@frame({0, 0, 200, 160}, root(); el::Frame frame)
    {
        el::Node parent = frame.root()!!;
        check(@fault_is(frame.add(parent, el::box((el::Key)0, 2)), el::INVALID_ELEMENT), "Zero key rejected");
        check(@fault_is(frame.add(parent, el::box(FIRST, -1)), el::INVALID_ELEMENT), "Negative dimensions rejected");
        float infinity = (float)math::FLOAT_MAX;
        infinity *= 2;
        check(@fault_is(frame.add(parent, el::box(FIRST, infinity)), el::INVALID_ELEMENT), "Nonfinite dimensions rejected");
        for (uint i = 1; i < 64; i++) (void)frame.add(parent, target((el::Key)(i + 1)))!!;
        check(@fault_is(frame.add(parent, target((el::Key)65)), el::CAPACITY), "Node capacity is explicit");
        frame.finish()!!;
    }!!;
    tree.@frame({0, 0, 200, 160}, root(); el::Frame frame)
    {
        el::Node parent = frame.root()!!;
        for (uint i = 1; i < 16; i++) parent = frame.add(parent, el::box(FIRST, 100).column(0, 0))!!;
        check(@fault_is(frame.add(parent, target(FIRST)), el::CAPACITY), "Depth capacity is explicit");
    }!!;
    two(&tree)!!;
    tree.@frame({0, 0, 200, 160}, root(); el::Frame frame)
    {
        frame.finish()!!;
        tree.close()!!;
    }!!;
    app.close()!!;
}

fn void run()
{
    phases_and_text();
    identity_and_pointer();
    failure_and_order();
    capacity_and_validation();
    io::printn("Element checks passed: phase order/expiry, exact copied text, keyed reorder/reparent/reuse, pointer identity/cancel, atomic publish, paint/hit order, bounded capacity");
}

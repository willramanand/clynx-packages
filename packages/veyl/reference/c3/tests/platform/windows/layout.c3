// Actual CPU-only Taffy checks through the production typed C3 engine.
module layout_native_checks;
import gpui, ui::layout, ui::layout::measured, std::math, std::io, libc;
alias ly=module ui::layout;
struct Context { ly::LayoutId expected; uint calls; uint known_seen; }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("NATIVE LAYOUT CHECK FAILED: %s",message); libc::exit(1); }
}
fn void near(float actual, float expected, String message) { check(math::abs(actual-expected) < 0.001f,message); }
fn ly::Size? measure(Context* context, ly::LayoutId id, ly::Measurement input)
{
    context.calls++;
    check(id.owner == context.expected.owner && id.epoch == context.expected.epoch && id.index == context.expected.index && input.node == id.index,"C3 measured leaf identity survives private packet reordering");
    if (input.known.width.known)
    { check(input.known.width.pixels == 80,"native known width reaches typed callback"); context.known_seen++; }
    return {80,30};
}
fn void run()
{
    gpui::App* app=mem::new(gpui::App); defer mem::free(app); app.init()!!;
    ly::Registry registry; registry.init(app)!!; ly::Engine engine=registry.create()!!;
    ly::LayoutId[4] children;
    children[0]=engine.request({.width=ly::pixels(50),.height=ly::pixels(20),.grow=1})!!;
    children[1]=engine.request(engine.style(children[0])!!)!!;
    ly::LayoutId root=engine.request({.width=ly::pixels(330),.height=ly::pixels(60),.padding=10,.gap={10,0}},children[:2])!!;
    engine.compute(root,{ly::definite(330),ly::definite(60)})!!;
    near(engine.bounds(children[0])!!.x,10,"production flex padding");
    near(engine.bounds(children[0])!!.width,150,"production equal flex growth");
    near(engine.bounds(children[1])!!.x,170,"production flex gap");
    ly::Style style=engine.style(root)!!; style.direction=ly::Direction.ROW_REVERSE;
    engine.set_style(root,style)!!; engine.compute(root,{ly::definite(330),ly::definite(60)})!!;
    near(engine.bounds(children[0])!!.x,170,"production reversed flex");

    engine.clear()!!;
    for (uint index=0; index < 4; index++) { children[index]=engine.request({.height=ly::pixels(20)})!!; }
    root=engine.request({.display=ly::Display.GRID,.columns=2,.width=ly::pixels(220),.height=ly::pixels(100),.padding=5,.gap={10,10}},children[..])!!;
    engine.compute(root,{ly::definite(220),ly::definite(100)})!!;
    near(engine.bounds(children[0])!!.width,100,"production grid fractional tracks");
    near(engine.bounds(children[1])!!.x,115,"production grid gap");
    near(engine.bounds(children[2])!!.y,55,"production grid row placement");

    engine.clear()!!;
    ly::LayoutId leaf=engine.request({.width=ly::pixels(10),.height=ly::pixels(11)})!!;
    children[0]=leaf;
    ly::LayoutId nested=engine.request({.display=ly::Display.BLOCK,.width=ly::pixels(40),.height=ly::pixels(40),.padding=3},children[:1])!!;
    children[0]=nested;
    children[1]=engine.request({.width=ly::pixels(20),.height=ly::pixels(20)})!!;
    root=engine.request({.width=ly::pixels(100),.height=ly::pixels(80),.padding=2},children[:2])!!;
    engine.compute(root,{ly::definite(100),ly::definite(80)})!!;
    near(engine.relative_bounds(leaf)!!.x,3,"parent-relative production bounds");
    near(engine.bounds(leaf)!!.x,5,"absolute production bounds accumulate ancestors");
    near(engine.bounds(children[1])!!.x,42,"sibling order after nested subtree");

    engine.clear()!!;
    children[0]=engine.request_measured({.width=ly::pixels(80)})!!;
    children[1]=engine.request({.intrinsic={37,13},.height=ly::pixels(13)})!!;
    root=engine.request({.width=ly::pixels(200)},children[:2])!!;
    Context context={.expected=children[0]};
    measured::compute{Context}(engine,root,{ly::definite(200),ly::max_content()},&context,&measure)!!;
    near(engine.bounds(root)!!.height,30,"C3 measured height propagates through production kernel");
    near(engine.bounds(children[1])!!.width,37,"unmeasured intrinsic leaf avoids application callback");
    check(context.calls > 0 && context.known_seen > 0,"production kernel invokes typed measured leaf with known and intrinsic passes");

    engine.clear()!!;
    root=engine.request({.width=ly::pixels(90)})!!;
    engine.stretch_auto_size_to_fill(root,{200,60})!!;
    engine.compute(root,{ly::definite(200),ly::definite(60)})!!;
    near(engine.bounds(root)!!.width,90,"root fill preserves explicit width");
    near(engine.bounds(root)!!.height,60,"root fill resolves only auto height");
    ulong revision=engine.info()!!.revision;
    engine.stretch_auto_size_to_fill(root,{300,100})!!;
    check(engine.info()!!.revision == revision && engine.bounds(root)!!.width == 90,"root fill does not mutate already definite dimensions");

    engine.clear()!!;
    ly::LayoutId first=engine.request({.width=ly::pixels(10),.height=ly::pixels(5)})!!;
    ly::LayoutId second=engine.request({.width=ly::pixels(20),.height=ly::pixels(6)})!!;
    engine.compute(first,{ly::max_content(),ly::max_content()})!!;
    engine.compute(second,{ly::max_content(),ly::max_content()})!!;
    near(engine.bounds(first)!!.width,10,"independent roots retain their computed geometry");
    near(engine.bounds(second)!!.width,20,"second root uses its own style");
    engine.release()!!; registry.close()!!; app.close()!!;
    io::printn("Native layout V118 checks passed: production Taffy flex/grid/intrinsic/measured trees, typed IDs, absolute bounds, root fill and independent roots");
}

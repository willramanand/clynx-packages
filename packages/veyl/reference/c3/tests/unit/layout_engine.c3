module layout_engine_checks;
import gpui, ownership, ui::layout::measured, std::io, libc;
import ui::layout @public;
alias ly=module ui::layout;
struct Context { ly::Engine engine; ly::LayoutId root; uint calls; float height; bool fail; bool invalid; }
excuse { SAMPLE_FAILED }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("LAYOUT ENGINE CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn ly::Size? measure(Context* context, ly::LayoutId id, ly::Measurement input)
{
    context.calls++;
    check(id.owner == context.root.owner && id.epoch == context.root.epoch && id.index == context.root.index && input.node == id.index,"measured callback receives checked engine identity");
    check(context.engine.info()!!.busy,"solve marks engine busy before invoking callback");
    check(@fault_is(context.engine.clear(),ly::LAYOUT_BUSY) && @fault_is(context.engine.request({}),ly::LAYOUT_BUSY) &&
        @fault_is(context.engine.set_style(id,{}),ly::LAYOUT_BUSY) && @fault_is(context.engine.release(),ly::LAYOUT_BUSY),"callback cannot mutate or retire borrowed layout");
    if (context.fail || context.invalid) check(context.engine.bounds(id)!!.height == 10,"callback sees only previously published geometry");
    if (context.fail) return SAMPLE_FAILED~;
    if (context.invalid) return {80,bitcast(0x7fc00000U,float)};
    return {input.known.width.known ? input.known.width.pixels : 80,context.height};
}
fn void run()
{
    gpui::App* app=mem::new(gpui::App); defer mem::free(app); app.init()!!;
    ly::Registry registry; registry.init(app)!!;
    ly::Engine engine=registry.create()!!;
    ly::Engine copy=engine;
    ly::Engine clone=engine.clone()!!;
    ly::WeakEngine weak=engine.downgrade()!!;
    check(@fault_is(registry.close(),ownership::OWNERS_REMAIN) && @fault_is(app.close(),ownership::OWNERS_REMAIN),"registry and app outlive live layout leases");
    ly::Registry moved=registry;
    check(@fault_is(moved.create(),ownership::REGISTRY_MOVED),"moved layout registry rejected");
    ly::Style style={.width=ly::pixels(80),.height=ly::pixels(20)};
    ly::LayoutId child=engine.request(style)!!;
    ly::LayoutId[2] duplicate={child,child};
    ulong revision=engine.info()!!.revision;
    check(@fault_is(engine.request(style,duplicate[..]),ly::INVALID_CHILD) && engine.info()!!.nodes == 1 && engine.info()!!.revision == revision,"duplicate children reject atomically");
    ly::LayoutId[1] children={child};
    ly::LayoutId root=engine.request(style,children[..])!!;
    check(@fault_is(engine.request(style,children[..]),ly::INVALID_CHILD) && engine.info()!!.nodes == 2,"already parented child cannot be admitted twice");
    check(@fault_is(engine.compute(child,{ly::definite(80),ly::definite(20)}),ly::NOT_ROOT),"non-root compute is explicit rejection");
    engine.compute(root,{ly::definite(80),ly::definite(20)})!!;
    check(engine.bounds(root)!!.width == 80,"root geometry available after solve");
    ly::Style invalid=style; invalid.width.value=-1;
    revision=engine.info()!!.revision;
    check(@fault_is(engine.set_style(root,invalid),ly::INVALID_STYLE) && engine.info()!!.revision == revision && engine.bounds(root)!!.width == 80,"invalid style preserves model and geometry");
    ly::Engine other=registry.create()!!;
    (void)other.request(style)!!; (void)other.request(style)!!;
    check(@fault_is(other.style(root),ly::STALE_LAYOUT_ID) && @fault_is(other.request(style,children[..]),ly::STALE_LAYOUT_ID),"foreign layout identity rejected before mutation");
    style.width=ly::pixels(90); engine.set_style(root,style)!!;
    check(@fault_is(engine.bounds(root),ly::STALE_GEOMETRY) && @fault_is(engine.relative_bounds(child),ly::STALE_GEOMETRY),"style edits invalidate geometry across dependent nodes");
    engine.compute(root,{ly::definite(90),ly::definite(20)})!!;
    check(engine.bounds(root)!!.width == 90,"recomputed geometry reflects copied style edit");
    engine.clear()!!;
    check(@fault_is(engine.style(root),ly::STALE_LAYOUT_ID) && !engine.info()!!.nodes,"clear retires old layout IDs");
    root=engine.request_measured({.width=ly::pixels(80)})!!;
    check(root.index == child.index && @fault_is(engine.style(child),ly::STALE_LAYOUT_ID),"reused node index cannot revive pre-clear epoch");
    check(@fault_is(engine.compute(root,{ly::max_content(),ly::max_content()}),ly::MEASUREMENT_REQUIRED) && !engine.info()!!.busy,"measured leaf requires a callback and releases busy guard on admission failure");
    Context context={.engine=engine,.root=root,.height=10};
    measured::compute{Context}(engine,root,{ly::max_content(),ly::max_content()},&context,&measure)!!;
    check(context.calls > 0 && engine.bounds(root)!!.height == 10 && !engine.info()!!.busy,"typed measurement publishes geometry and releases busy guard");
    context.calls=0; context.fail=true; context.height=30;
    check(@fault_is(measured::compute{Context}(engine,root,{ly::max_content(),ly::max_content()},&context,&measure),SAMPLE_FAILED) && context.calls == 1 && engine.bounds(root)!!.height == 10 && !engine.info()!!.busy,"callback fault preserves original error and previously valid geometry");
    context.fail=false; context.invalid=true; context.calls=0;
    check(@fault_is(measured::compute{Context}(engine,root,{ly::max_content(),ly::max_content()},&context,&measure),ly::INVALID_MEASUREMENT) && context.calls == 1 && engine.bounds(root)!!.height == 10,"invalid callback result cannot replace valid geometry");
    context.invalid=false;
    measured::compute{Context}(engine,root,{ly::max_content(),ly::max_content()},&context,&measure)!!;
    check(engine.bounds(root)!!.height == 30,"fresh measured solve recovers after failure");
    ulong identity=registry.app_identity; registry.app_identity++;
    check(@fault_is(engine.info(),gpui::WRONG_APP),"reused app identity cannot adopt layout authority"); registry.app_identity=identity;
    uint thread=app.thread; app.thread=uint::max;
    check(@fault_is(engine.info(),gpui::WRONG_THREAD),"layout access checks app thread"); app.thread=thread;
    engine.release()!!;
    check(@fault_is(copy.info(),ownership::STALE_HANDLE) && clone.info()!!.nodes == 1,"assignment aliases lease and explicit clone remains owned");
    ly::Engine upgraded=weak.upgrade()!!; ly::Engine taken=upgraded.take();
    check(@fault_is(upgraded.info(),ownership::STALE_HANDLE) && taken.info()!!.nodes == 1,"take clears source without implicit retain");
    clone.release()!!; taken.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"final release retires weak authority");
    other.release()!!;
    ly::Engine reused=registry.create()!!;
    check(@fault_is(reused.style(root),ly::STALE_LAYOUT_ID) && @fault_is(weak.upgrade(),ownership::STALE_HANDLE),"slot reuse cannot revive old layout or weak IDs");
    ly::LayoutId deep=reused.request({})!!;
    for (uint index=0; index < ly::DEPTH_LIMIT+1; index++)
    { ly::LayoutId[1] child_id={deep}; deep=reused.request({},child_id[..])!!; }
    ly::LayoutId unaffected=reused.request({.width=ly::pixels(10),.height=ly::pixels(5)})!!;
    reused.compute(unaffected,{ly::max_content(),ly::max_content()})!!;
    check(@fault_is(reused.compute(deep,{ly::max_content(),ly::max_content()}),ly::CAPACITY) && !reused.info()!!.busy &&
        reused.bounds(unaffected)!!.width == 10,"depth admission fails before backend and preserves independent geometry");
    reused.clear()!!;
    for (uint index=0; index < ly::NODE_LIMIT; index++) { (void)reused.request({})!!; }
    revision=reused.info()!!.revision;
    check(@fault_is(reused.request({}),ly::CAPACITY) && reused.info()!!.nodes == ly::NODE_LIMIT && reused.info()!!.revision == revision,"node capacity leaves accepted forest unchanged");
    reused.release()!!; registry.close()!!;
    check(@fault_is(weak.upgrade(),ly::REGISTRY_CLOSED),"closed registry rejects access while its storage remains valid");
    app.close()!!;
    io::printn("Layout engine V118 ownership checks passed: explicit leases, checked node epochs/parents, atomic style/geometry, callback busy guards and failure recovery");
}

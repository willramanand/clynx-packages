module scroll_handle_checks;
import gpui, ui, input, ownership, image, std::io, std::math, libc;
import ui::elements @public;
alias el = module ui::elements;
const ROOT=(el::Key)1;
excuse { EARLY_EXIT }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("SCROLL HANDLE CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn el::ElementId item_id(el::Tree* tree, uint key)
{
    el::Key[2] path={ROOT,(el::Key)key}; return tree.find(path[..])!!;
}
fn void? list(el::Tree* tree, el::ScrollHandle handle, uint count=6, bool commit=true, bool reverse=false, bool reorder=false, bool tracked=true)
{
    el::Element root=el::box(ROOT,0).column(0,0).reverse(reverse).scroll_y();
    if (tracked) root=root.track_scroll(handle);
    tree.@frame({0,0,100,60},root; el::Frame frame)
    {
        for (uint i=0;i<count;i++)
        {
            uint key=i;
            if (reorder && i == 0) key=count-1;
            if (reorder && i == count-1) key=0;
            (void)frame.add(frame.root()!,el::box((el::Key)(key+2),20).bg(ui::rgb(0x123456)).on_click((ui::Action)(key+1)))!;
        }
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn void basics(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!;
    el::ScrollHandle handle=registry.create()!!;
    el::ScrollHandle alias_copy=handle; el::ScrollHandle clone=handle.clone()!!;
    el::WeakScrollHandle weak=handle.downgrade()!!;
    handle.release()!!; check(@fault_is(alias_copy.info(),ownership::STALE_HANDLE), "Assignment aliases lease; explicit clone retains resource");
    handle=clone.take(); check(!clone.registry, "Explicit take clears source");
    check(@fault_is(registry.close(),ownership::OWNERS_REMAIN) && @fault_is(app.close(),ownership::OWNERS_REMAIN), "Registry/app precheck live handle and registry ownership");
    handle.scroll_to_item(5)!!;
    check(handle.info()!!.pending && !handle.info()!!.bound && !handle.info()!!.children, "Item request can be queued before first tracked layout");
    el::Tree tree; tree.init(app)!!; list(&tree,handle)!!;
    check(handle.info()!!.bound && !handle.info()!!.pending && handle.offset()!!.y == 60 && handle.children_count()!! == 6 && tree.hit(1,41)!!.action == (ui::Action)6, "Prebind request reveals last child and publishes geometry/ownership on commit");
    check(handle.child_bounds(0)!!.y == -60 && @fault_is(handle.child_bounds(6),el::STALE_ELEMENT), "Copied child bounds include fully clipped children and checked indices");
    handle.set_offset({99,30})!!; list(&tree,handle,6,false)!!;
    check(handle.offset()!!.y == 60 && handle.info()!!.pending && handle.child_bounds(0)!!.y == -60, "Aborted prepaint preserves old snapshot and unconsumed request");
    list(&tree,handle)!!;
    check(handle.offset()!!.x == 0 && handle.offset()!!.y == 30 && !handle.info()!!.pending && tree.hit(1,1)!!.action == (ui::Action)2, "Committed offset clamps disabled axis and updates painted hit geometry");
    handle.scroll_to_top()!!; list(&tree,handle)!!; check(!handle.offset()!!.y, "Physical top queues minimum offset");
    handle.scroll_to_bottom()!!; list(&tree,handle)!!; check(handle.offset()!!.y == 60, "Physical bottom queues maximum offset");
    (void)tree.scroll(1,1,-5)!!;
    check(handle.offset()!!.y == 55 && @fault_is(handle.bounds(),el::STALE_LAYOUT) && @fault_is(handle.child_bounds(0),el::STALE_LAYOUT), "Offset query reflects wheel state while copied geometry rejects stale layout");
    list(&tree,handle)!!;
    handle.release()!!;
    el::ScrollHandle upgraded=weak.upgrade()!!;
    check(upgraded.info()!!.bound, "Tree binding holds independent owner after external release");
    upgraded.release()!!; tree.close()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE), "Tree close releases final binding pin");
    registry.close()!!;
}
fn void frame_pin(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::WeakScrollHandle weak=handle.downgrade()!!; el::Tree tree; tree.init(app)!!;
    tree.@frame({0,0,100,60},el::box(ROOT,0).column(0,0).scroll_y().track_scroll(handle); el::Frame frame)
    {
        handle.release()!!;
        el::ScrollHandle temporary=weak.upgrade()!!;
        check(!temporary.info()!!.bound && @fault_is(registry.close(),ownership::OWNERS_REMAIN), "Frame capture owns resource after caller release and before first commit");
        temporary.release()!!;
        (void)frame.add(frame.root()!!,el::box((el::Key)2,20))!!; frame.finish()!!;
    }!!;
    el::ScrollHandle temporary=weak.upgrade()!!;
    check(temporary.info()!!.bound && temporary.children_count()!! == 1, "Commit transfers surviving frame pin into binding owner");
    temporary.release()!!; tree.close()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE), "Tree teardown retires resource after final frame/binding pin"); registry.close()!!;
}
fn void keyed_and_pending(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; list(&tree,handle)!!;
    el::ElementId last=item_id(&tree,7); handle.reveal(last)!!;
    list(&tree,handle,6,true,false,true)!!;
    check(item_id(&tree,7).equals(last) && !handle.offset()!!.y, "Queued key follows retained identity across reorder rather than old index");
    handle.scroll_to_item(5)!!; list(&tree,handle,6,true,false,true)!!;
    check(handle.offset()!!.y == 60 && tree.hit(1,41)!!.action == (ui::Action)1, "Index request intentionally follows current declaration order");
    handle.reveal(last)!!; list(&tree,handle,2)!!;
    check(!handle.info()!!.pending && handle.info()!!.error == el::STALE_ELEMENT, "Removed keyed target consumes request with checked stale error");
    list(&tree,handle)!!;
    check(!item_id(&tree,7).equals(last) && !handle.offset()!!.y && @fault_is(handle.reveal(last),el::STALE_ELEMENT), "Reappearing key cannot inherit stale reveal authority");
    handle.scroll_to_item(20)!!; list(&tree,handle)!!;
    check(handle.info()!!.pending, "Unavailable future child index remains pending");
    list(&tree,handle,21)!!;
    check(!handle.info()!!.pending && handle.offset()!!.y == 360, "Pending item request applies once later content contains index");
    list(&tree,handle,6,true,true)!!;
    handle.scroll_to_top()!!; list(&tree,handle,6,true,true)!!;
    check(handle.offset()!!.y == -60, "Reverse physical top selects signed minimum");
    handle.scroll_to_bottom()!!; list(&tree,handle,6,true,true)!!;
    check(!handle.offset()!!.y, "Reverse physical bottom selects maximum zero");
    handle.reveal(item_id(&tree,7))!!; list(&tree,handle,6,true,true)!!;
    check(handle.offset()!!.y == -60, "Nearest reveal reaches reversed leading child");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void? nested_frame(el::Tree* tree, el::ScrollHandle outer, el::ScrollHandle inner)
{
    tree.@frame({0,0,100,80},el::box(ROOT,0).column(0,0).scroll_xy().track_scroll(outer); el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)9,100))!;
        el::Node group=frame.add(frame.root()!,el::box((el::Key)2,60).width(el::px(160)).row(0,0).scroll_x().track_scroll(inner))!;
        for (uint i=0;i<10;i++) (void)frame.add(group,el::box((el::Key)(i+3),20).width(el::px(20)).bg(ui::rgb(0x345678)).on_click((ui::Action)(i+1)))!;
        frame.finish()!;
    }!;
}
fn void nested(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!;
    el::ScrollHandle outer=registry.create()!!; el::ScrollHandle inner=registry.create()!!;
    el::Tree tree; tree.init(app)!!; nested_frame(&tree,outer,inner)!!;
    el::Key[3] path={ROOT,(el::Key)2,(el::Key)12}; el::ElementId target=tree.find(path[..])!!;
    check(tree.reveal(target)!! == 2, "Nested key reveal queues each tracked ancestor");
    nested_frame(&tree,outer,inner)!!;
    check(inner.offset()!!.x == 40 && outer.offset()!!.x == 60 && outer.offset()!!.y == 40 && tree.hit(90,65)!!.id.equals(target), "Inner scroll settles before outer projection reveals the same descendant in both axes");
    el::scroll_data(outer)!!.revision=ulong::max;
    check(@fault_is(tree.reveal(target),el::GENERATION_EXHAUSTED) && !inner.info()!!.pending && !outer.info()!!.pending, "Nested request prechecks all revisions before queueing any ancestor");
    el::scroll_data(outer)!!.revision=10;
    check(@fault_is(inner.reveal(item_id(&tree,9)),el::NOT_SCROLL_DESCENDANT), "Handle rejects a live target outside its subtree");
    tree.close()!!; outer.release()!!; inner.release()!!; registry.close()!!;
}
fn void rebinding(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree first; first.init(app)!!; el::Tree second; second.init(app)!!;
    handle.set_offset({0,40})!!; list(&first,handle)!!;
    check(@fault_is(list(&second,handle),el::SCROLL_ALREADY_TRACKED), "One handle cannot bind two trees simultaneously");
    list(&first,handle,6,true,false,false,false)!!;
    check(!handle.info()!!.bound && handle.offset()!!.y == 40, "Committed omission releases binding while retaining handle state");
    list(&second,handle)!!;
    check(handle.offset()!!.y == 40, "Handle-owned offset survives rebinding into a different keyed tree");
    (void)second.scroll(1,1,5)!!; second.close()!!; first.close()!!;
    check(handle.offset()!!.y == 45 && @fault_is(handle.child_bounds(0),el::STALE_LAYOUT), "Detach retains latest logical offset while refusing geometry made stale by wheel input");
    el::Tree third; third.init(app)!!; list(&third,handle)!!;
    check(handle.offset()!!.y == 45 && handle.child_bounds(0)!!.y == -45, "Rebinding republishes coherent geometry for retained logical offset"); third.close()!!;
    check(!handle.info()!!.bound && handle.children_count()!! == 6, "External owner retains last copied snapshot after tree close");
    handle.release()!!; registry.close()!!;
}
fn void? early_fault(el::Tree* tree, el::ScrollHandle handle)
{
    tree.@frame({0,0,100,60},el::box(ROOT,0).column(0,0).scroll_y().track_scroll(handle); el::Frame frame)
    {
        for (uint i=0;i<6;i++) (void)frame.add(frame.root()!,el::box((el::Key)(i+2),20))!;
        frame.layout()!; frame.prepaint()!; return EARLY_EXIT~;
    }!;
}
fn void? plane(el::Tree* tree, el::ScrollHandle handle)
{
    tree.@frame({0,0,100,100},el::box(ROOT,0).column(0,0).scroll_xy().track_scroll(handle); el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,300).width(el::px(300)).absolute())!;
        (void)frame.add(frame.root()!,el::box((el::Key)3,20).width(el::px(20)).absolute().left(el::px(120)).top(el::px(160)))!;
        frame.finish()!;
    }!;
}
fn void alignment_and_commit(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; plane(&tree,handle)!!;
    float[4] xs={40,120,80,40}; float[4] ys={80,160,120,80};
    for (uint i=0;i<4;i++)
    {
        handle.set_offset({})!!; plane(&tree,handle)!!;
        handle.reveal_item(1,{(el::RevealAlign)i,(el::RevealAlign)i})!!; plane(&tree,handle)!!;
        check(handle.offset()!!.x == xs[i] && handle.offset()!!.y == ys[i], "Nearest/start/center/end reveal uses physical edges independently in both axes");
    }
    handle.scroll_to_item(0)!!; plane(&tree,handle)!!;
    check(!handle.offset()!!.x && !handle.offset()!!.y, "Oversized nearest target aligns physical start like pinned GPUI behavior");
    handle.scroll_to_item(0)!!; plane(&tree,handle)!!;
    check(!handle.offset()!!.x && !handle.offset()!!.y, "Oversized nearest alignment is stable across repeated requests");
    list(&tree,handle)!!; el::ElementId first=item_id(&tree,2); tree.focus(first)!!;
    handle.set_offset({0,5})!!;
    check(@fault_is(early_fault(&tree,handle),EARLY_EXIT) && handle.info()!!.pending && !handle.offset()!!.y && !el::scroll_data(handle)!!.staging_tree,
        "Fault after candidate request application releases captures without publishing offset or consuming request");
    (void)tree.key(input::Key.ENTER,true)!!; list(&tree,handle,6,false)!!;
    check(tree.key(input::Key.ENTER,false)!! == (ui::Action)1, "Aborted queued scroll does not cancel held activation on committed geometry");
    (void)tree.key(input::Key.ENTER,true)!!; list(&tree,handle)!!;
    check(tree.focused()!!.equals(first) && !tree.key(input::Key.ENTER,false)!!, "Committed queued scroll cancels held activation even when keyed focus remains visible");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void guards_and_capacity(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    tree.@frame({0,0,100,60},el::box(ROOT,0).column(0,0).scroll_y().track_scroll(handle); el::Frame frame)
    {
        check(@fault_is(handle.set_offset({0,10}),el::FRAME_BUSY), "Active frame reservations block request mutation");
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)2,20).column(0,0).scroll_y().track_scroll(handle)),el::SCROLL_ALREADY_TRACKED), "Duplicate tracker admission rejects before extra capture");
    }!!;
    check(!handle.info()!!.bound && !el::scroll_data(handle)!!.staging_tree, "Aborted frame releases capture reservation and pin");
    float infinity=math::FLOAT_MAX; infinity*=2;
    check(@fault_is(handle.set_offset({0,infinity}),el::INVALID_ELEMENT) && !handle.info()!!.pending, "Invalid second offset component preserves request state");
    el::RevealAlign invalid; *((uint*)&invalid)=99;
    check(@fault_is(handle.reveal_item(0,{invalid,el::RevealAlign.NEAREST}),el::INVALID_ELEMENT), "Forged alignment rejects through runtime guard");
    uint thread=app.thread; app.thread++;
    check(@fault_is(handle.info(),gpui::WRONG_THREAD) && @fault_is(handle.clone(),gpui::WRONG_THREAD), "Handle access and retain validate owning app thread"); app.thread=thread;
    el::ScrollRegistry moved=registry;
    check(@fault_is(moved.close(),ownership::REGISTRY_MOVED), "Copied registry cannot take ownership authority");
    gpui::App other; other.init()!!; el::ScrollRegistry foreign_registry; foreign_registry.init(&other)!!;
    el::ScrollHandle foreign=foreign_registry.create()!!;
    check(@fault_is(list(&tree,foreign),gpui::WRONG_APP) && !foreign.info()!!.bound, "Foreign app tracker fails without publishing a binding");
    el::ScrollHandle forged=handle; forged.registry=&foreign_registry;
    check(@fault_is(forged.info(),ownership::STALE_HANDLE), "Foreign wrapper/token pairing rejects before payload access");
    foreign.release()!!; foreign_registry.close()!!; other.close()!!;
    list(&tree,handle)!!;
    tree.@frame({0,0,100,60},el::box(ROOT,0).column(0,0).scroll_y(); el::Frame frame)
    {
        check(@fault_is(handle.set_offset({0,10}),el::FRAME_BUSY) && !handle.info()!!.pending,
            "Bound-tree active frame blocks request mutation even when its candidate omits the tracker");
    }!!;
    list(&tree,handle,6,true,false,false,false)!!;
    el::ScrollHandle[255] clones;
    foreach (&entry : clones) *entry=handle.clone()!!;
    check(@fault_is(list(&tree,handle),ownership::CAPACITY) && !tree.state.active && !el::scroll_data(handle)!!.staging_tree, "Capture lease exhaustion leaves frame and request reservation unchanged");
    image::Registry images; images.init()!!; char[4] pixels={255,0,0,255};
    image::Owner picture=image::rgba(&images,1,1,pixels[..])!!;
    tree.@frame({0,0,100,60},el::box(ROOT,0).column(0,0); el::Frame frame)
    {
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)2,20).column(0,0).scroll_y().track_scroll(handle).picture(picture)),ownership::CAPACITY) &&
            tree.state.staging.images.count == 0, "Failed tracker admission cannot consume staging image capacity");
    }!!;
    foreach (&entry : clones) entry.release()!!;
    image::Owner stale=picture; picture.release()!!;
    tree.@frame({0,0,100,60},el::box(ROOT,0).column(0,0); el::Frame frame)
    {
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)2,20).column(0,0).scroll_y().track_scroll(handle).picture(stale)),ownership::STALE_HANDLE) &&
            !el::scroll_data(handle)!!.staging_tree, "Later image failure releases staged scroll capture and reservation");
    }!!;
    images.close()!!;
    list(&tree,handle)!!; tree.close()!!;
    el::WeakScrollHandle old=handle.downgrade()!!; handle.release()!!;
    el::ScrollHandle[64] owners; foreach (&entry : owners) *entry=registry.create()!!;
    check(@fault_is(registry.create(),ownership::CAPACITY) && @fault_is(old.upgrade(),ownership::STALE_HANDLE), "Object capacity and slot reuse preserve stale weak rejection");
    foreach (&entry : owners) entry.release()!!;
    registry.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    basics(&app); frame_pin(&app); keyed_and_pending(&app); nested(&app); rebinding(&app); alignment_and_commit(&app); guards_and_capacity(&app);
    app.close()!!;
    io::printn("Scroll handle V102 checks passed: explicit leases/binding pins, queued prebind/reveal requests, nested keyed projection, snapshot rollback, rebind/reuse/capacity and teardown");
}

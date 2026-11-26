module uniform_deco_checks;
import gpui, ui, image, platform, std::io, libc;
import ui::elements @public;
alias el=module ui::elements;
excuse { DECORATION_FAILED }
struct Stats { uint calls; el::UniformDecoration context; el::ElementId marker; }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("UNIFORM DECORATION CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn Stats? draw(el::Tree* tree, el::ScrollHandle handle, uint count=1000000, bool flipped=false, bool commit=true,
    bool fail=false, bool marker_present=true, el::ScrollHandle outer={}, float row_inset=0)
{
    Stats stats; el::Element root=el::box((el::Key)1,0).column(0,0);
    if (outer.registry) root=root.scroll_y().track_scroll(outer);
    tree.@frame({10,20,80,64},root; el::Frame frame)
    {
        if (outer.registry) (void)frame.add(frame.root()!,el::box((el::Key)9,100))!;
        el::Node list=frame.uniform_list(frame.root()!,el::box((el::Key)2,64).inset(2),{count,20,1,flipped},handle)!;
        el::Node decoration=frame.uniform_decoration(list,(el::Key)50)!;
        check(@fault_is(frame.add(decoration,el::box((el::Key)99,1)),el::WRONG_PHASE),"Declared decoration builds only in its post-model scope");
        frame.layout()!; el::Node first_row;
        frame.@uniform_rows(list; uint index, el::Node row)
        {
            if (!first_row.frame.tree) first_row=row;
            (void)frame.add(row,el::box((el::Key)7,20-row_inset).relative().top(el::px(row_inset)).bg(ui::rgb(0x225588)).on_click((ui::Action)(index+1)))!;
        }!;
        frame.prepaint()!;
        el::ElementId row_id; if (first_row.frame.tree) row_id=frame.id(first_row)!;
        el::ElementId deco_id=frame.id(decoration)!;
        check(@fault_is(frame.paint(),el::WRONG_PHASE),"Unbuilt declared decoration prevents scene publication");
        el::Node marker;
        frame.@decorate_uniform(decoration; el::UniformDecoration context, el::Node overlay)
        {
            stats.calls++; stats.context=context;
            check(@fault_is(frame.add(frame.root()!,el::box((el::Key)99,1)),el::WRONG_PHASE) && @fault_is(frame.layout(),el::WRONG_PHASE),
                "Decoration builder cannot mutate source ancestors or enter layout");
            uint logical=context.flipped ? context.end-1 : context.first;
            ui::Rect row=context.row_bounds(logical)!;
            if (marker_present)
            {
                marker=frame.add(overlay,el::box((el::Key)7,5).absolute().top(el::px(row.y+5)).width(el::percent(1)).bg(ui::rgb(0xff0000)).on_click((ui::Action)900))!;
            }
            (void)frame.add(overlay,el::box((el::Key)8,5).absolute().left(el::px(-4)).top(el::px(-2)).width(el::px(100)).bg(ui::rgb(0x00ff00)).on_click((ui::Action)901))!;
            if (fail) return DECORATION_FAILED~;
        }!;
        frame.prepaint()!;
        check(frame.id(decoration)!.equals(deco_id) && (!first_row.frame.tree || frame.id(first_row)!.equals(row_id)),
            "Incremental prepaint keeps already issued row/root IDs stable");
        if (marker.frame.tree) stats.marker=frame.id(marker)!;
        frame.paint()!; if (commit) frame.commit()!;
    }!;
    return stats;
}
fn void geometry_identity_and_rollback(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    Stats stats=draw(&tree,handle)!!;
    check(stats.calls == 1 && stats.context.first == 0 && stats.context.end == 3 && stats.context.viewport.width == 76 &&
        stats.context.viewport.height == 60 && handle.children_count()!! == 1000000 && handle.max_offset()!!.y == 19999940,
        "Decoration receives strict logical range/viewport after requests; roots do not alter model count or extent");
    check(tree.hit(20,28)!!.action == (ui::Action)900 && tree.hit(13,23)!!.action == (ui::Action)901 && !tree.hit(11,23)!!.action && tree.hit(20,40)!!.action == (ui::Action)1,
        "Decoration hit order follows rows and clips to padded content while uncovered row input remains available");
    check(tree.quads()!![^1].y == 22 && tree.quads()!![^1].height == 3 && tree.quads()!![^1].width == 76,
        "Decoration paint follows rows and remaps negative/overflowing geometry to content viewport");
    el::ElementId marker=stats.marker;
    handle.set_offset({0,10000005})!!; stats=draw(&tree,handle)!!;
    check(stats.marker.equals(marker) && stats.context.first == 500000 && stats.context.end == 500004 && stats.context.row_bounds(500000)!!.y == -5 &&
        tree.hit(20,26)!!.id.equals(marker),"Reserved old decoration slots preserve identity across a changed materialized row set at large offset");
    handle.reveal(marker)!!; stats=draw(&tree,handle)!!;
    check(!handle.info()!!.pending && !handle.info()!!.error && handle.offset()!!.y == 10000005 && stats.marker.equals(marker),
        "Keyed reveal waits for a decoration subtree and does not treat it as a model row");
    handle.scroll_to_top()!!;
    check(@fault_is(draw(&tree,handle,1000000,false,true,true),DECORATION_FAILED) && handle.info()!!.pending && handle.offset()!!.y == 10000005 && tree.hit(20,26)!!.id.equals(marker),
        "Failed decoration retains scene, identity, offset and pending request");
    (void)draw(&tree,handle,1000000,false,false)!!;
    check(handle.info()!!.pending && handle.offset()!!.y == 10000005,"Painted abort retains previous frame and request");
    stats=draw(&tree,handle)!!;
    check(!handle.info()!!.pending && !handle.offset()!!.y && stats.marker.equals(marker),"Successful retry publishes decoration and pending model scroll atomically");
    handle.reveal(marker)!!; (void)draw(&tree,handle,1000000,false,true,false,false)!!;
    check(!handle.info()!!.pending && handle.info()!!.error == el::STALE_ELEMENT,"Omitted decoration child retires its key authority after final build");
    stats=draw(&tree,handle)!!;
    check(!stats.marker.equals(marker) && @fault_is(handle.reveal(marker),el::STALE_ELEMENT),"Reappearing decoration key receives a new generation");
    handle.scroll_to_top()!!; stats=draw(&tree,handle,100,true)!!;
    check(stats.context.first == 97 && stats.context.end == 100 && stats.context.flipped && stats.context.row_bounds(99)!!.y == 0,
        "Flipped decorations receive ascending logical range and physical row-coordinate helpers");
    stats=draw(&tree,handle,0)!!;
    check(!stats.calls && !handle.children_count()!! && !tree.quads()!!.len,"Empty list skips decoration callback and retires old decoration output");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void nested_reveal(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!; el::ScrollHandle outer=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    handle.set_offset({0,10000000})!!; Stats stats=draw(&tree,handle,1000000,false,true,false,true,outer)!!;
    check(tree.reveal(stats.marker,{.y=el::RevealAlign.START})!! == 2,"Decoration child can request reveal through tracked list and outer ancestors");
    Stats next=draw(&tree,handle,1000000,false,true,false,true,outer)!!;
    check(handle.offset()!!.y == 10000000 && outer.offset()!!.y == 100 && next.marker.equals(stats.marker) && tree.hit(20,28)!!.id.equals(stats.marker),
        "Deferred outer reveal projects viewport-fixed decoration without subtracting the owner's virtual scroll base");
    tree.close()!!; handle.release()!!; outer.release()!!; registry.close()!!;
}
fn void settled_model_context(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    (void)draw(&tree,handle,1000000,false,true,false,true,{},5)!!;
    el::Key[4] path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)7};
    handle.reveal(tree.find(path[..])!!,{.y=el::RevealAlign.START})!!;
    Stats stats=draw(&tree,handle,1000000,false,true,false,true,{},5)!!;
    check(stats.context.offset.y == 5 && stats.context.first == 0 && stats.context.end == 4 && handle.offset()!!.y == 5,
        "Decoration computes after exact inset-child reveal, not from coarse row plan or overscan range");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void multiple_roots(gpui::App* app)
{
    image::Registry images; images.init()!!; char[4] pixels={255,255,255,255};
    image::Owner picture=image::rgba(&images,1,1,pixels[..])!!;
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; el::ElementId[2] retained;
    for (uint pass=0;pass<2;pass++)
    {
        tree.@frame({0,0,60,40},el::box((el::Key)1,0).column(0,0); el::Frame frame)
        {
            el::Node list=frame.uniform_list(frame.root()!!,el::box((el::Key)2,40),{100,20,0,false},handle)!!;
            el::Node[2] roots; roots[0]=frame.uniform_decoration(list,(el::Key)50)!!; roots[1]=frame.uniform_decoration(list,(el::Key)51)!!;
            frame.layout()!!; frame.@uniform_rows(list; uint index, el::Node row) { (void)index; (void)row; }!!;
            frame.prepaint()!!;
            for (uint i=0;i<2;i++)
            {
                uint which=pass ? i : 1-i; el::Node child;
                frame.@decorate_uniform(roots[which]; el::UniformDecoration context, el::Node overlay)
                {
                    (void)context;
                    el::Element description=el::box((el::Key)7,10).width(el::px(30)).on_click((ui::Action)(910+which)).bg(ui::rgb(0xff0000)).picture(picture);
                    description=platform::capabilities().shaped_text ? description.shaped_label("guide",10,ui::rgb(0xffffff)) : description.label("guide",1,ui::rgb(0xffffff));
                    child=frame.add(overlay,description)!!;
                }!!;
                frame.prepaint()!!;
                if (!i) check(@fault_is(frame.paint(),el::WRONG_PHASE),"Every declared root must finish before paint");
                el::ElementId id=frame.id(child)!!;
                if (pass) { check(id.equals(retained[which]),"Root-specific reservations preserve child IDs across reversed build order"); }
                else { retained[which]=id; }
            }
            frame.paint()!!; frame.commit()!!;
        }!!;
        check(tree.hit(5,5)!!.action == (ui::Action)911,"Decoration declaration order controls paint/hits independently of build order");
        check(tree.state.scene.images.count == 1 && (!platform::capabilities().shaped_text || tree.state.scene.atlas.count == 1),
            "Repeated decoration layout preserves admitted image runs and prepares one shared actual text atlas entry");
    }
    tree.close()!!; handle.release()!!; registry.close()!!; picture.release()!!; images.close()!!;
}
fn void nested_lists(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle outer=registry.create()!!; el::ScrollHandle inner=registry.create()!!;
    el::Tree tree; tree.init(app)!!; inner.set_offset({10,5000000})!!; el::ElementId retained;
    for (uint pass=0;pass<2;pass++)
    {
        tree.@frame({10,20,80,64},el::box((el::Key)1,0).column(0,0); el::Frame frame)
        {
            el::Node list=frame.uniform_list(frame.root()!!,el::box((el::Key)2,64).inset(2),{100,20,0,false},outer)!!;
            el::Node decoration=frame.uniform_decoration(list,(el::Key)50)!!;
            frame.layout()!!; frame.@uniform_rows(list; uint index, el::Node row) { (void)index; (void)row; }!!;
            frame.prepaint()!!; el::Node nested; el::Node nested_deco;
            frame.@decorate_uniform(decoration; el::UniformDecoration context, el::Node overlay)
            {
                (void)context;
                nested=frame.uniform_list(overlay,el::box((el::Key)9,40),{1000000,10,0,false},inner,
                    {.horizontal=el::UniformWidth.UNCONSTRAINED,.content_width=120})!!;
                nested_deco=frame.uniform_decoration(nested,(el::Key)51)!!;
            }!!;
            check(@fault_is(frame.prepaint(),el::WRONG_PHASE),"A nested virtual list must materialize before incremental prepaint");
            frame.@uniform_rows(nested; uint index, el::Node row)
            {
                (void)frame.add(row,el::box((el::Key)7,10).on_click((ui::Action)(index+100)).bg(ui::rgb(0x225588)))!!;
            }!!;
            frame.prepaint()!!; el::Node marker;
            frame.@decorate_uniform(nested_deco; el::UniformDecoration context, el::Node overlay)
            {
                check(context.first == 500000 && context.end == 500004 && context.offset.x == 10 && context.offset.y == 5000000,
                    "Nested decoration observes its own resolved model scroll and logical range");
                marker=frame.add(overlay,el::box((el::Key)7,4).width(el::px(30)).on_click((ui::Action)999).bg(ui::rgb(0xff0000)))!!;
            }!!;
            frame.prepaint()!!;
            el::ElementId id=frame.id(marker)!!;
            if (pass) { check(id.equals(retained),"Nested pending root reservations survive completed outer decoration scope"); }
            else { retained=id; }
            frame.paint()!!; frame.commit()!!;
        }!!;
        check(inner.info()!!.bound && !inner.info()!!.pending && inner.offset()!!.x == 10 && inner.offset()!!.y == 5000000 &&
            outer.children_count()!! == 100 && outer.max_offset()!!.y == 1940 && tree.hit(20,24)!!.id.equals(retained),
            "Nested tracker pins/offsets publish with overlay geometry while decoration content leaves owner extent unchanged");
    }
    tree.close()!!; outer.release()!!; inner.release()!!; registry.close()!!;
}
fn void? partial(el::Frame frame, el::Node root)
{
    frame.@decorate_uniform(root; el::UniformDecoration context, el::Node overlay)
    {
        (void)context; (void)frame.add(overlay,el::box((el::Key)7,5))!;
        return DECORATION_FAILED~;
    }!;
}
fn void failures_and_capacity(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app,el::LEGACY_TREE_LIMITS)!!; Stats stats=draw(&tree,handle)!!;
    tree.@frame({10,20,80,64},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.uniform_list(frame.root()!!,el::box((el::Key)2,64),{100,20,0,false},handle)!!;
        el::Node root=frame.uniform_decoration(list,(el::Key)50)!!;
        check(@fault_is(frame.uniform_decoration(list,(el::Key)50),el::DUPLICATE_KEY),"Duplicate decoration keys reject before subtree mutation");
        frame.layout()!!; frame.@uniform_rows(list; uint index, el::Node row) { (void)index; (void)row; }!!;
        frame.prepaint()!!;
        check(@fault_is(partial(frame,root),DECORATION_FAILED),"Decoration callback propagates its own fault");
        frame.prepaint()!!;
        check(@fault_is(partial(frame,root),el::WRONG_PHASE),"A failed decoration root cannot retry and publish its partial subtree");
        check(@fault_is(frame.paint(),el::WRONG_PHASE),"Caught callback failure cannot publish partial decoration through another prepaint");
    }!!;
    check(tree.hit(20,28)!!.id.equals(stats.marker),"Caught failed frame retains previously committed overlay");
    tree.@frame({0,0,10,10},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.uniform_list(frame.root()!!,el::box((el::Key)2,10),{0,1,0,false},handle)!!;
        for (uint i=0;i<61;i++) (void)frame.add(frame.root()!!,el::box((el::Key)(100+i),0))!!;
        check(@fault_is(frame.uniform_decoration(list,(el::Key)50),el::CAPACITY) && tree.state.node_count == 63 && !tree.state.nodes[list.index].uniform_deco_group_index,
            "New decoration namespace/root admission preflights both nodes and leaves capacity unchanged on failure");
        frame.layout()!!; frame.@uniform_rows(list; uint index, el::Node row) { (void)index; (void)row; }!!;
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!; geometry_identity_and_rollback(&app); nested_reveal(&app); settled_model_context(&app); multiple_roots(&app); nested_lists(&app); failures_and_capacity(&app); app.close()!!;
    io::printn("Uniform decoration V108 checks passed: final-range overlays, clipped paint/hit order, large-offset helpers, incremental stable IDs/reservations and keyed reveal, transactional rollback");
}

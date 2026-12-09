module uniform_flip_checks;
import gpui, ui, ownership, std::io, libc;
import ui::elements @public;
alias el=module ui::elements;
enum Failure { NONE, MEASURE, ROWS, DECORATION }
excuse { MEASURE_FAILED, ROW_FAILED, DECORATION_FAILED }
struct Result { bool previous; el::UniformDecoration context; el::ElementId marker; }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("UNIFORM FLIP CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn Result? draw(el::Tree* tree, el::ScrollHandle handle, bool flipped, uint count=100, float height=20, float viewport=100,
    bool measured=false, bool commit=true, Failure failure=Failure.NONE, bool decoration=true, float origin=20)
{
    Result result; result.previous=handle.uniform_flipped()!;
    tree.@frame({10,origin,80,viewport},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list; el::UniformListOptions wide={.horizontal=el::UniformWidth.UNCONSTRAINED,.content_width=200};
        if (measured) { list=source.measured_uniform_list(source.root()!,el::box((el::Key)2,viewport),{count,0,0,flipped},handle,wide)!; }
        else { list=source.uniform_list(source.root()!,el::box((el::Key)2,viewport),{count,height,0,flipped},handle,wide)!; }
        el::Node guide; if (decoration) guide=source.uniform_decoration(list,(el::Key)50)!;
        source.layout()!;
        if (measured)
        {
            source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node row)
            {
                (void)frame.add(row,el::box((el::Key)7,height).width(el::px(200)).on_click((ui::Action)(index+1)).bg(ui::rgb(0x225588)))!;
                if (frame.tree != tree && failure == Failure.MEASURE) return MEASURE_FAILED~;
                if (frame.tree == tree && failure == Failure.ROWS) return ROW_FAILED~;
            }!;
        }
        else
        {
            source.@uniform_rows(list; uint index, el::Node row)
            {
                (void)source.add(row,el::box((el::Key)7,height).width(el::px(200)).on_click((ui::Action)(index+1)).bg(ui::rgb(0x225588)))!;
                if (failure == Failure.ROWS) return ROW_FAILED~;
            }!;
        }
        source.prepaint()!;
        check(handle.uniform_flipped()! == result.previous,"Candidate direction does not publish before commit");
        if (decoration)
        {
            el::Node marker;
            source.@decorate_uniform(guide; el::UniformDecoration context, el::Node overlay)
            {
                result.context=context;
                marker=source.add(overlay,el::box((el::Key)7,1).width(el::px(1)).on_click((ui::Action)900).bg(ui::rgb(0xff0000)))!;
                if (failure == Failure.DECORATION) return DECORATION_FAILED~;
            }!;
            source.prepaint()!;
            if (marker.frame.tree) result.marker=source.id(marker)!;
        }
        check(handle.uniform_flipped()! == result.previous,"Incremental decoration prepaint cannot apply or publish reflection twice");
        source.paint()!; if (commit) source.commit()!;
    }!;
    return result;
}
fn void initial_and_reflection(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    check(!handle.uniform_flipped()!!,"Unknown uniform history starts with false direction");
    el::Tree tree; tree.init(app)!!;
    Result aborted=draw(&tree,handle,true,100,20,100,false,false)!!;
    check(!handle.uniform_flipped()!! && !handle.info()!!.bound,"Aborted first flipped frame does not initialize committed direction history");
    Result result=draw(&tree,handle,true)!!;
    uint[8] visible;
    check(!result.previous && handle.uniform_flipped()!! && handle.offset()!!.y == 1900 && handle.top_item()!! == 4 && handle.bottom_item()!! == 0 &&
        handle.visible_items(visible[..])!! == 5 && visible[0] == 4 && visible[4] == 0 && tree.hit(20,110)!!.action == (ui::Action)1,
        "Initially flipped list starts at physical bottom with logical beginning visible");
    check(!result.marker.equals(aborted.marker),"Aborted initial decoration authority cannot revive when direction finally commits");
    handle.set_offset({35,45})!!; (void)draw(&tree,handle,false)!!;
    el::Key[4] path={(el::Key)1,(el::Key)2,(el::Key)3,(el::Key)7}; el::ElementId retained=tree.find(path[..])!!; tree.focus(retained)!!;
    result=draw(&tree,handle,true)!!;
    check(!result.previous && handle.offset()!!.x == 35 && handle.offset()!!.y == 1855 && handle.uniform_flipped()!! &&
        handle.visible_items(visible[..])!! == 6 && visible[0] == 7 && visible[5] == 2 && tree.find(path[..])!!.equals(retained) && tree.focused()!!.equals(retained),
        "Direction change reflects current viewport and preserves logical span, element identity, focus and horizontal position");
    check(result.context.flipped && result.context.offset.y == 1855 && result.context.first == 2 && result.context.end == 8,
        "Decoration context sees reflected final logical range and position");
    result=draw(&tree,handle,false)!!;
    check(result.previous && !handle.uniform_flipped()!! && handle.offset()!!.y == 45 && tree.find(path[..])!!.equals(retained),
        "Reverse transition restores representable physical offset without reissuing retained row IDs");
    (void)tree.scroll_by(20,25,{0,7})!!;
    check(!handle.uniform_flipped()!! && @fault_is(handle.uniform_info(),el::STALE_LAYOUT),"Direction history remains queryable while world geometry is stale");
    (void)draw(&tree,handle,true)!!;
    check(handle.offset()!!.y == 1848,"Reflection uses live keyed offset after input rather than old committed geometry offset");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void old_geometry_and_requests(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; handle.set_offset({35,45})!!; (void)draw(&tree,handle,false)!!;
    (void)draw(&tree,handle,true,20)!!;
    check(handle.offset()!!.y == 300 && handle.max_offset()!!.y == 300,"Reflection of old geometry clamps against a simultaneously smaller fresh model range");
    handle.set_offset({35,45})!!; (void)draw(&tree,handle,false)!!;
    (void)draw(&tree,handle,true,150,30,120,true)!!;
    check(handle.offset()!!.y == 1855 && handle.offset()!!.x == 35,"Combined count/height/viewport change reflects using previous committed dimensions before fresh-range clamp");
    (void)draw(&tree,handle,false,150,30,120,true)!!;
    check(handle.offset()!!.y == 2525,"Next transition uses the newly committed measurement and viewport history");
    handle.set_offset({35,45})!!; (void)draw(&tree,handle,false)!!;
    handle.restore_anchor({2,-50},el::ScrollAxis.HORIZONTAL)!!; (void)draw(&tree,handle,true)!!;
    check(handle.offset()!!.x == 50 && handle.offset()!!.y == 1855,"Horizontal-only request leaves the new reflected y intact");
    handle.set_offset({35,45})!!; (void)draw(&tree,handle,false)!!;
    handle.restore_anchor({7,-5})!!; (void)draw(&tree,handle,true)!!;
    check(handle.offset()!!.y == 1845 && handle.logical_scroll_top()!!.index == 7 && handle.logical_scroll_top()!!.offset == -5,
        "Explicit vertical anchor takes precedence over reflection using new physical mapping");
    handle.scroll_to_top()!!; (void)draw(&tree,handle,false)!!;
    check(!handle.offset()!!.y,"Physical endpoint request overrides reflection");
    handle.scroll_uniform_to(10,{.strategy=el::UniformScrollStrategy.TOP,.strict=true})!!; (void)draw(&tree,handle,true)!!;
    check(handle.offset()!!.y == 1780 && handle.top_item()!! == 10,"Typed logical strategy evaluates after initial reflection");
    handle.set_offset({35,45})!!; Result result=draw(&tree,handle,false)!!;
    handle.reveal(result.marker)!!; result=draw(&tree,handle,true)!!;
    check(handle.offset()!!.y == 1855 && !handle.info()!!.pending && !handle.info()!!.error,"Decoration reveal preserves reflected model position through deferred prepaint");
    handle.set_offset({35,45})!!; (void)draw(&tree,handle,false)!!;
    handle.scroll_uniform_to(200,{.strategy=el::UniformScrollStrategy.TOP,.strict=true})!!;
    (void)draw(&tree,handle,true)!!;
    check(handle.info()!!.pending && handle.offset()!!.y == 1855 && handle.uniform_flipped()!!,"Missing future target can wait while new direction and reflected viewport commit");
    (void)draw(&tree,handle,true,300)!!;
    check(!handle.info()!!.pending && handle.offset()!!.y == 1980 && handle.top_item()!! == 200,"Pending target resolves after count growth without reflecting unchanged direction again");
    tree.close()!!; handle.release()!!; registry.close()!!;
    el::ScrollRegistry fresh_registry; fresh_registry.init(app)!!; el::ScrollHandle fresh=fresh_registry.create()!!;
    el::Tree fresh_tree; fresh_tree.init(app)!!; fresh.set_offset({35,25})!!; (void)draw(&fresh_tree,fresh,true)!!;
    check(fresh.offset()!!.y == 25 && fresh.offset()!!.x == 35,"Explicit prebind physical offset overrides initial flipped maximum");
    fresh_tree.close()!!; fresh.release()!!; fresh_registry.close()!!;
}
fn void rollback(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app,el::LEGACY_TREE_LIMITS)!!;
    handle.set_offset({35,45})!!; (void)draw(&tree,handle,false)!!;
    (void)draw(&tree,handle,true,100,20,100,false,false)!!;
    check(!handle.uniform_flipped()!! && handle.offset()!!.y == 45,"Painted abort preserves old direction and offset");
    (void)draw(&tree,handle,true)!!; check(handle.offset()!!.y == 1855,"Aborted reflection retries from original committed history");
    for (uint i=1;i<=3;i++)
    {
        handle.set_offset({35,45})!!; (void)draw(&tree,handle,false)!!;
        handle.scroll_uniform_to(200,{.strict=true})!!;
        uint resources=app.live_resources; fault expected=i == 1 ? MEASURE_FAILED : i == 2 ? ROW_FAILED : DECORATION_FAILED;
        check(@fault_is(draw(&tree,handle,true,100,30,120,true,true,(Failure)i),expected) && !handle.uniform_flipped()!! &&
            handle.offset()!!.y == 45 && handle.info()!!.pending && app.live_resources == resources,
            "Measurement/row/decoration failure leaves history, request and temporary resource counts unchanged");
        (void)draw(&tree,handle,true)!!;
        check(handle.offset()!!.y == 1855 && handle.info()!!.pending && handle.uniform_flipped()!!,"Failure retry reflects with old geometry rather than partially measured dimensions");
    }
    handle.set_offset({35,45})!!; (void)draw(&tree,handle,false)!!; handle.scroll_uniform_to(200)!!;
    check(@fault_is(draw(&tree,handle,true,100,1,1000),el::CAPACITY) && !handle.uniform_flipped()!! && handle.offset()!!.y == 45 && handle.info()!!.pending,
        "Visible-row capacity failure cannot publish flip history");
    (void)draw(&tree,handle,true)!!; check(handle.offset()!!.y == 1855 && handle.uniform_flipped()!!,"Capacity retry retains exactly one reflection");
    tree.close()!!; el::ScrollHandle stale=handle; handle.release()!!;
    check(@fault_is(stale.uniform_flipped(),ownership::STALE_HANDLE),"Logical history getter validates retired lease before payload access"); registry.close()!!;
}
fn void omission_and_rebinding(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; handle.set_offset({35,45})!!; (void)draw(&tree,handle,false)!!; (void)draw(&tree,handle,true)!!;
    tree.@frame({10,20,80,100},el::box((el::Key)1,0).column(0,0); el::Frame frame) { frame.finish()!!; }!!;
    check(!handle.info()!!.bound && handle.uniform_flipped()!! && handle.offset()!!.y == 1855,"Omission releases binding while preserving independent flip history and logical offset");
    (void)draw(&tree,handle,false)!!;
    check(handle.offset()!!.y == 45 && !handle.uniform_flipped()!!,"Same-tree rebind can reflect retained history after omission");
    (void)draw(&tree,handle,true)!!; tree.close()!!;
    check(handle.uniform_flipped()!! && !handle.info()!!.bound,"Closed tree is not owned by retained uniform history");
    el::Tree replacement; replacement.init(app)!!; (void)draw(&replacement,handle,false)!!;
    check(handle.offset()!!.y == 45 && !handle.uniform_flipped()!!,"New tree rebind uses handle-owned old uniform dimensions for reflection");
    (void)draw(&replacement,handle,true)!!;
    handle.set_offset({35,200})!!;
    replacement.@frame({10,20,80,100},el::box((el::Key)1,0).column(0,0).scroll_xy().track_scroll(handle); el::Frame frame)
    {
        for (uint i=0;i<20;i++) (void)frame.add(frame.root()!!,el::box((el::Key)(i+2),20).width(el::px(200)))!!;
        frame.finish()!!;
    }!!;
    check(handle.uniform_flipped()!! && handle.offset()!!.y == 200 && @fault_is(handle.uniform_info(),el::INVALID_ELEMENT),
        "Regular binding replaces current geometry but retains last committed uniform direction history");
    (void)draw(&replacement,handle,false)!!;
    check(handle.offset()!!.y == 1700 && handle.offset()!!.x == 35 && !handle.uniform_flipped()!!,
        "Uniform reflection after regular binding uses current base offset and last uniform dimensions");
    replacement.close()!!; handle.release()!!; registry.close()!!;
}
fn void empty_growth_and_rounding(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    (void)draw(&tree,handle,true,0)!!;
    check(handle.uniform_flipped()!! && !handle.offset()!!.y && !handle.children_count()!!,"Empty uniform commit records direction without creating scroll range");
    (void)draw(&tree,handle,true)!!;
    check(!handle.offset()!!.y && handle.top_item()!! == 99,"Unchanged direction after empty commit does not reapply initial placement or invent tail following");
    handle.scroll_uniform_to(0,{.strategy=el::UniformScrollStrategy.BOTTOM,.strict=true})!!; (void)draw(&tree,handle,true)!!;
    check(handle.offset()!!.y == 1900 && handle.bottom_item()!! == 0,"Explicit logical beginning request can follow newly populated content");
    (void)draw(&tree,handle,true,120)!!;
    check(handle.offset()!!.y == 1900 && handle.top_item()!! == 24 && handle.bottom_item()!! == 20,"Same-direction model growth retains physical offset rather than automatically following tail");
    (void)draw(&tree,handle,true,120,20,120)!!;
    check(handle.offset()!!.y == 1900,"Same-direction viewport resize retains offset unless new range clamps it");
    tree.close()!!; handle.release()!!;
    el::ScrollHandle tiny=registry.create()!!; el::Tree tiny_tree; tiny_tree.init(app)!!;
    Result result=draw(&tiny_tree,tiny,true,7999999,1.25,3.25,false,true,Failure.NONE,true,20.25)!!;
    check(tiny.offset()!!.y == 9999995 && tiny.child_bounds(0)!!.y == 22.75f && result.context.first == 0 && result.context.end == 3,
        "Initial flipped maximum uses existing downward-rounded float range and preserves fractional nearby geometry");
    result=draw(&tiny_tree,tiny,false,7999999,1.25,3.25,false,true,Failure.NONE,true,20.25)!!;
    check(tiny.offset()!!.y == 0.75f && tiny.child_bounds(0)!!.y == 19.5f && result.context.first == 0 && result.context.end == 3 &&
        tiny_tree.hit(20,20.25)!!.action == (ui::Action)1,
        "Reflection uses exact stored content/viewport dimensions instead of rounded maximum, retaining partial logical edge rows");
    (void)draw(&tiny_tree,tiny,true,7999999,1.25,3.25,false,true,Failure.NONE,true,20.25)!!;
    check(tiny.offset()!!.y == 9999995,"Representable inverse reflection survives large-coordinate round trip");
    uint thread=app.thread; app.thread++;
    check(@fault_is(tiny.uniform_flipped(),gpui::WRONG_THREAD),"Logical direction getter validates App thread even without world geometry access"); app.thread=thread;
    tiny_tree.close()!!; tiny.release()!!; registry.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!; initial_and_reflection(&app); old_geometry_and_requests(&app); rollback(&app); omission_and_rebinding(&app); empty_growth_and_rounding(&app); app.close()!!;
    io::printn("Uniform flip V110 checks passed: initial logical beginning, reflected logical span/identity/focus, live input and old geometry, request precedence, commit-only history and failure rollback");
}

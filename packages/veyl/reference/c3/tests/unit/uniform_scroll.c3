module uniform_scroll_checks;
import gpui, ui, ownership, std::io, libc;
import ui::elements @public;
alias el=module ui::elements;
excuse { ROW_FAILED }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("UNIFORM SCROLL CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void? draw(el::Tree* tree, el::ScrollHandle handle, uint count=100, float height=20, float viewport=100,
    bool flipped=false, bool commit=true, bool measured=false, bool decoration=false, float expected=-1, bool fail=false)
{
    tree.@frame({10,20,80,viewport},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list;
        el::UniformListOptions wide={.horizontal=el::UniformWidth.UNCONSTRAINED,.content_width=180};
        if (measured) { list=source.measured_uniform_list(source.root()!,el::box((el::Key)2,viewport),{count,0,0,flipped},handle,wide)!; }
        else { list=source.uniform_list(source.root()!,el::box((el::Key)2,viewport),{count,height,0,flipped},handle,wide)!; }
        el::Node guide; if (decoration) guide=source.uniform_decoration(list,(el::Key)50)!;
        source.layout()!;
        if (measured)
        {
            source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node row)
            {
                (void)frame.add(row,el::box((el::Key)7,height).width(el::px(180)).bg(ui::rgb(0x225588)).on_click((ui::Action)(index+1)))!;
                if (fail && frame.tree == tree) return ROW_FAILED~;
            }!;
        }
        else
        {
            source.@uniform_rows(list; uint index, el::Node row)
            {
                check(@fault_is(handle.scroll_uniform_to(0),el::FRAME_BUSY),"Uniform request mutation is blocked during active row construction");
                (void)source.add(row,el::box((el::Key)7,height).width(el::px(180)).bg(ui::rgb(0x225588)).on_click((ui::Action)(index+1)))!;
                if (fail) return ROW_FAILED~;
            }!;
        }
        source.prepaint()!;
        if (decoration)
        {
            source.@decorate_uniform(guide; el::UniformDecoration context, el::Node overlay)
            {
                if (expected >= 0) check(context.offset.y == expected,"Decoration observes final vertical strategy position before incremental prepaint");
                (void)source.add(overlay,el::box((el::Key)7,1).width(el::px(1)).bg(ui::rgb(0xff0000)))!;
            }!;
            source.prepaint()!;
        }
        source.paint()!; if (commit) source.commit()!;
    }!;
}
fn void expect_position(el::Tree* tree, el::ScrollHandle handle, uint index, el::UniformScrollOptions options, float expected,
    float base=100, uint count=100, float height=20, float viewport=100, bool flipped=false)
{
    handle.set_offset({35,base})!!; draw(tree,handle,count,height,viewport,flipped)!!;
    handle.scroll_uniform_to(index,options)!!;
    draw(tree,handle,count,height,viewport,flipped,true,false,true,expected)!!;
    check(handle.offset()!!.x == 35 && handle.offset()!!.y == expected && !handle.info()!!.pending && !handle.info()!!.error,
        "Strategy result matches expected physical vertical position, leaves x unchanged and consumes only at commit");
}
fn void strategies(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    float[4] strict={100,160,120,80};
    for (uint i=0;i<4;i++)
    {
        el::UniformScrollStrategy strategy=(el::UniformScrollStrategy)i;
        expect_position(&tree,handle,8,{.strategy=strategy},100);
        expect_position(&tree,handle,8,{.strategy=strategy,.strict=true},strict[i]);
    }
    expect_position(&tree,handle,10,{.strategy=el::UniformScrollStrategy.TOP,.offset_rows=2,.strict=true},160,0);
    expect_position(&tree,handle,10,{.strategy=el::UniformScrollStrategy.CENTER,.offset_rows=2,.strict=true},140,0);
    expect_position(&tree,handle,10,{.strategy=el::UniformScrollStrategy.BOTTOM,.offset_rows=2,.strict=true},120,0);
    expect_position(&tree,handle,10,{.strategy=el::UniformScrollStrategy.NEAREST,.offset_rows=2},120,0);
    expect_position(&tree,handle,3,{.strategy=el::UniformScrollStrategy.BOTTOM,.offset_rows=2},0,40);
    expect_position(&tree,handle,8,{.strategy=el::UniformScrollStrategy.CENTER,.offset_rows=4},80,100);
    expect_position(&tree,handle,0,{.strategy=el::UniformScrollStrategy.CENTER,.strict=true},0,100);
    expect_position(&tree,handle,99,{.strategy=el::UniformScrollStrategy.CENTER,.strict=true},1900,0);
    expect_position(&tree,handle,999999,{.strategy=el::UniformScrollStrategy.CENTER,.offset_rows=uint::max,.strict=true},0,0,1000000);
    expect_position(&tree,handle,24,{.strategy=el::UniformScrollStrategy.TOP,.offset_rows=1,.strict=true},1480,0,100,20,100,true);
    check(handle.child_bounds(24)!!.y == 40 && tree.hit(20,45)!!.action == (ui::Action)25,
        "Flipped logical target maps to physical row before strategy and row-offset placement");
    expect_position(&tree,handle,0,{},60,0,100,120,60);
    expect_position(&tree,handle,0,{.strict=true},0,60,100,120,60);
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void measured_and_rollback(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app,el::LEGACY_TREE_LIMITS)!!; handle.set_offset({35,0})!!; draw(&tree,handle)!!;
    handle.scroll_uniform_to(10,{.strategy=el::UniformScrollStrategy.TOP,.offset_rows=2,.strict=true})!!;
    check(@fault_is(draw(&tree,handle,100,30,100,false,true,true,false,-1,true),ROW_FAILED) && handle.info()!!.pending &&
        !handle.offset()!!.y && handle.uniform_info()!!.spec.item_height == 20,"Failed measured row build preserves request and old height/offset");
    draw(&tree,handle,100,30,100,false,false,true,true,240)!!;
    check(handle.info()!!.pending && !handle.offset()!!.y && handle.uniform_info()!!.spec.item_height == 20,"Painted abort keeps typed request and committed measurement");
    draw(&tree,handle,100,30,100,false,true,true,true,240)!!;
    check(!handle.info()!!.pending && handle.offset()!!.x == 35 && handle.offset()!!.y == 240 && handle.uniform_info()!!.spec.item_height == 30,
        "Row offset uses freshly measured height, then request/measurement publish together with stable incremental prepaint");
    handle.set_offset({35,100})!!; draw(&tree,handle)!!;
    handle.scroll_uniform_to(50,{.strategy=el::UniformScrollStrategy.CENTER,.offset_rows=1,.strict=true})!!;
    check(@fault_is(draw(&tree,handle,100,1,1000),el::CAPACITY) && handle.info()!!.pending && handle.offset()!!.y == 100 &&
        handle.uniform_info()!!.spec.item_height == 20,"Visible-capacity failure preserves queued strategy and old model geometry");
    draw(&tree,handle)!!; check(handle.offset()!!.y == 950 && !handle.info()!!.pending,"Capacity retry uses original strategy/row-offset policy");
    handle.set_offset({35,100})!!; draw(&tree,handle)!!;
    handle.scroll_uniform_to(8,{.strategy=el::UniformScrollStrategy.TOP})!!;
    (void)tree.scroll_by(20,25,{0,15})!!;
    draw(&tree,handle)!!;
    check(handle.offset()!!.y == 115 && !handle.info()!!.pending,"Nonstrict policy uses current keyed scroll after input, not the previous geometry snapshot");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void future_and_replacement(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    handle.scroll_uniform_to(1000,{.strategy=el::UniformScrollStrategy.TOP,.strict=true})!!;
    draw(&tree,handle,0)!!; check(handle.info()!!.pending && !handle.children_count()!!,"Empty prebind model retains future strategy request");
    draw(&tree,handle,100)!!; check(handle.info()!!.pending,"Unavailable future index waits without changing strategy");
    draw(&tree,handle,1001)!!;
    check(!handle.info()!!.pending && handle.offset()!!.y == 19920,"Future target resolves and clamps once new model includes it");
    handle.scroll_uniform_to(99,{.strategy=el::UniformScrollStrategy.TOP,.strict=true})!!; handle.set_offset({12,55})!!;
    draw(&tree,handle)!!;
    check(handle.offset()!!.x == 12 && handle.offset()!!.y == 55,"Later generic offset replaces pending typed uniform strategy");
    handle.set_offset({35,100})!!; draw(&tree,handle)!!;
    handle.set_offset({13,77})!!; handle.scroll_uniform_to(10,{.strategy=el::UniformScrollStrategy.TOP,.strict=true})!!;
    draw(&tree,handle)!!;
    check(handle.offset()!!.x == 35 && handle.offset()!!.y == 200,"Later uniform request replaces uncommitted offset and preserves committed x");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void? regular(el::Tree* tree, el::ScrollHandle handle, bool commit=true)
{
    tree.@frame({0,0,80,100},el::box((el::Key)1,0).column(0,0).scroll_y().track_scroll(handle); el::Frame frame)
    {
        for (uint i=0;i<10;i++) (void)frame.add(frame.root()!,el::box((el::Key)(i+2),20))!;
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn void guards_and_binding(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    handle.scroll_uniform_to(5,{.strategy=el::UniformScrollStrategy.TOP})!!;
    regular(&tree,handle,false)!!; check(handle.info()!!.pending,"Aborted nonuniform binding cannot consume typed request");
    regular(&tree,handle)!!;
    check(!handle.info()!!.pending && handle.info()!!.error == el::NOT_UNIFORM_LIST,"Prebind typed request gets explicit mismatch diagnostic on nonuniform commit");
    ulong revision=el::scroll_data(handle)!!.revision;
    check(@fault_is(handle.scroll_uniform_to(1),el::NOT_UNIFORM_LIST) && el::scroll_data(handle)!!.revision == revision,
        "Already bound nonuniform target rejects immediately without replacing state");
    draw(&tree,handle)!!; handle.scroll_uniform_to(10,{.strategy=el::UniformScrollStrategy.CENTER,.offset_rows=2,.strict=true})!!;
    revision=el::scroll_data(handle)!!.revision;
    el::UniformScrollStrategy bad; *((uint*)&bad)=99;
    check(@fault_is(handle.scroll_uniform_to(0,{.strategy=bad}),el::INVALID_ELEMENT) && el::scroll_data(handle)!!.revision == revision &&
        el::scroll_data(handle)!!.index == 10 && handle.info()!!.pending,"Invalid strategy preserves earlier queued policy and revision");
    uint thread=app.thread; app.thread++;
    check(@fault_is(handle.scroll_uniform_to(0),gpui::WRONG_THREAD),"New request API checks App thread before payload access"); app.thread=thread;
    el::scroll_data(handle)!!.revision=ulong::max;
    check(@fault_is(handle.scroll_uniform_to(0),el::GENERATION_EXHAUSTED),"Exhausted revision rejects before queue mutation"); el::scroll_data(handle)!!.revision=revision;
    el::ScrollHandle copied=handle; el::ScrollHandle clone=handle.clone()!!; handle.release()!!;
    check(@fault_is(copied.scroll_uniform_to(0),ownership::STALE_HANDLE),"Assignment aliases a lease; new API rejects retired copied authority"); handle=clone.take();
    draw(&tree,handle)!!;
    check(handle.offset()!!.y == 140 && !handle.info()!!.pending,"Valid retained owner applies preserved policy after guard failures");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!; strategies(&app); measured_and_rollback(&app); future_and_replacement(&app); guards_and_binding(&app); app.close()!!;
    io::printn("Uniform scroll V109 checks passed: four strict/non-strict strategies, row offsets, flipped/oversized edges, fresh measurement, future/latest requests and binding/lifetime rollback");
}

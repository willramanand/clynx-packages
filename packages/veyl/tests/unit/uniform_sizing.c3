module uniform_sizing_checks;
import gpui, ui, std::io, libc;
import ui::elements @public;
alias el=module ui::elements;
struct Result { ui::Rect bounds; uint rows; }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("UNIFORM SIZING CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn Result? fixed(el::Tree* tree, el::ScrollHandle handle, el::UniformSizing sizing, el::Element description,
    uint count=1000000, bool row_parent=false, el::Align alignment=el::Align.STRETCH, bool commit=true)
{
    Result result;
    el::Element root=el::box((el::Key)1,0);
    root=row_parent ? root.row(0,0) : root.column(0,0);
    tree.@frame({10,20,80,60},root.align(alignment); el::Frame frame)
    {
        el::Node list=frame.uniform_list(frame.root()!,description,{count,20,0,false},handle,{.sizing=sizing})!;
        frame.layout()!;
        frame.@uniform_rows(list; uint index, el::Node item)
        {
            result.rows++;
            (void)frame.add(item,el::box((el::Key)7,20).on_click((ui::Action)(index+1)).bg(ui::rgb(0x225588)))!;
        }!;
        result.bounds=frame.bounds(list)!;
        frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
    return result;
}
fn void preferred_and_styles(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    el::Element content=el::box((el::Key)2,0).height(el::content());
    Result result=fixed(&tree,handle,el::UniformSizing.AUTO,content)!!;
    check(result.bounds.height == 0 && !result.rows && handle.uniform_info()!!.options.sizing == el::UniformSizing.AUTO,
        "Auto does not derive an unstyled box height from model rows");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content)!!;
    check(result.bounds.height == 60 && result.rows == 3 && handle.max_offset()!!.y == 19999940 && tree.hit(20,25)!!.action == (ui::Action)1,
        "Infer caps a million-row preferred height to assigned space and materializes the actual viewport");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content,2)!!;
    check(result.bounds.height == 40 && result.rows == 2 && !handle.max_offset()!!.y,"Small inferred content stays below available height");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content,0)!!;
    check(!result.bounds.height && !result.rows && !handle.children_count()!!,"Empty inferred model contributes zero content size");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content.inset(2).height(el::content().between(15,100)),0)!!;
    check(result.bounds.height == 15 && handle.bounds()!!.height == 11 && !result.rows,"Empty model still honors padding and minimum box size");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content.height(el::content().between(50,100)),1)!!;
    check(result.bounds.height == 50 && result.rows == 1,"Minimum constraint can exceed inferred content preference");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content.height(el::content().between(0,35)))!!;
    check(result.bounds.height == 35 && result.rows == 2,"Maximum constraint bounds inferred border height before row selection");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content.height(el::px(100)),2)!!;
    check(result.bounds.height == 100 && result.rows == 2,"Explicit pixel height wins over inferred content and available height");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content.height(el::percent(0.5)))!!;
    check(result.bounds.height == 30 && result.rows == 2,"Explicit percentage height resolves through ordinary layout");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content.inset(4),2)!!;
    check(result.bounds.height == 48 && handle.bounds()!!.height == 40 && result.rows == 2,"List padding contributes to preferred border size");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content.inset(4),3)!!;
    check(result.bounds.height == 60 && handle.bounds()!!.height == 52 && handle.max_offset()!!.y == 8,"Available cap applies to border size and range uses remaining content viewport");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content.margin_top(el::margin_px(5)).margin_bottom(el::margin_px(7)))!!;
    check(result.bounds.y == 25 && result.bounds.height == 48,"Flow inference subtracts resolved physical margins from available height");
    result=fixed(&tree,handle,el::UniformSizing.AUTO,content.grow())!!;
    check(result.bounds.height == 60 && result.rows == 3,"Auto can fill parent through explicit flex growth");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content.width(el::px(60)),2,true,el::Align.START)!!;
    check(result.bounds.height == 40,"Row parent nonstretch alignment preserves inferred preferred height");
    result=fixed(&tree,handle,el::UniformSizing.AUTO,content.width(el::px(60)),2,true)!!;
    check(result.bounds.height == 60,"Row parent cross stretch supplies an Auto box independently of model preference");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content.width(el::px(60)),2,true)!!;
    check(result.bounds.height == 60,"Explicit parent cross-stretch retains precedence over inferred preference");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void placement_and_rollback(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    el::Element content=el::box((el::Key)2,0).height(el::content()).width(el::px(60));
    Result result=fixed(&tree,handle,el::UniformSizing.INFER,content.absolute().top(el::px(15)))!!;
    check(result.bounds.y == 35 && result.bounds.height == 45,"Single absolute top anchor reduces available inferred height");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content.absolute().bottom(el::px(10)))!!;
    check(result.bounds.y == 20 && result.bounds.height == 50,"Single absolute bottom anchor caps preferred height and positions within containing box");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content.absolute().top(el::px(5)).bottom(el::px(10)),1)!!;
    check(result.bounds.y == 25 && result.bounds.height == 45,"Opposing absolute anchors stretch independently of small content preference");
    result=fixed(&tree,handle,el::UniformSizing.INFER,content)!!;
    el::Key[4] path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)7}; el::ElementId first=tree.find(path[..])!!;
    handle.scroll_to_top_of_item(500000)!!;
    (void)fixed(&tree,handle,el::UniformSizing.AUTO,content,1000000,false,el::Align.STRETCH,false)!!;
    check(handle.info()!!.pending && handle.uniform_info()!!.options.sizing == el::UniformSizing.INFER && handle.bounds()!!.height == 60 && tree.find(path[..])!!.equals(first),
        "Painted aborted sizing change preserves viewport, retained identity and pending jump");
    (void)fixed(&tree,handle,el::UniformSizing.INFER,content)!!;
    check(handle.offset()!!.y == 10000000 && handle.top_item()!! == 500000 && !handle.info()!!.pending,"Commit resolves preserved request using final inferred viewport");
    el::UniformSizing bad; *((uint*)&bad)=99;
    check(@fault_is(fixed(&tree,handle,bad,content),el::INVALID_ELEMENT) && handle.offset()!!.y == 10000000,"Forged sizing mode rejects without altering committed scroll state");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void measured_intrinsic(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; uint samples=0; uint rows=0;
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0).align(el::Align.START); el::Frame source)
    {
        el::Node list=source.measured_uniform_list(source.root()!!,el::box((el::Key)2,0).width(el::content()).height(el::content()),
            {1000000,0,0,false},handle,{.sizing=el::UniformSizing.INFER})!!;
        source.layout()!!;
        check(!source.bounds(list)!!.width,"Initially unresolved content width has no artificial viewport allocation");
        source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node item)
        {
            (void)index;
            if (frame.tree != &tree) { samples++; }
            else { rows++; }
            (void)frame.add(item,el::box((el::Key)7,0).height(el::content()).inset(2).label("row",1,ui::rgb(0xffffff)).on_click((ui::Action)1))!!;
        }!!;
        check(source.bounds(list)!!.width == 22 && source.bounds(list)!!.height == 60 && samples == 1 && rows == 6,
            "Fit-list Infer resolves natural content width before measuring row height without rebuilding sample callback");
        source.prepaint()!!; source.paint()!!; source.commit()!!;
    }!!;
    check(handle.uniform_info()!!.measurement.natural_width == 22 && handle.uniform_info()!!.measurement.width == 22 && handle.uniform_info()!!.measurement.height == 11,
        "Committed measurement distinguishes natural width from assigned sample width");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void responsive_reconciliation(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; uint samples=0; uint rows=0;
    tree.@frame({0,0,120,60},el::box((el::Key)1,0).column(0,0).wrap(); el::Frame source)
    {
        el::Node list=source.measured_uniform_list(source.root()!!,el::box((el::Key)2,0).width(el::content()).height(el::content()),
            {1,0,0,false},handle,{.sizing=el::UniformSizing.INFER})!!;
        (void)source.add(source.root()!!,el::box((el::Key)9,40).width(el::px(50)))!!;
        source.layout()!!;
        source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node item)
        {
            (void)index;
            if (frame.tree != &tree) { samples++; }
            else { rows++; }
            el::Node wrap=frame.add(item,el::box((el::Key)7,0).height(el::content()).width(el::percent(0.4)).row(0,2).wrap(3))!!;
            for (uint i=0;i<4;i++)
            {
                (void)frame.add(wrap,el::box((el::Key)(10+i),10).width(el::px(20)).bg(ui::rgb(0x225588)).on_click((ui::Action)(i+1)))!!;
            }
        }!!;
        check(samples == 1 && rows == 1 && source.bounds(list)!!.width == 86 && source.bounds(list)!!.height == 49,
            "Column wrapping changes assigned width and row height; bounded reconciliation reuses one sample graph");
        source.prepaint()!!; source.paint()!!; source.commit()!!;
    }!!;
    check(handle.uniform_info()!!.measurement.width == 86 && handle.uniform_info()!!.measurement.natural_width == 86 &&
        handle.uniform_info()!!.measurement.height == 49 && tree.hit(5,14)!!.action == (ui::Action)2,
        "Final responsive measurement drives actual row wrapping, range and hit geometry");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void intrinsic_contexts(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    for (uint mode=0;mode<3;mode++)
    {
        tree.@frame({0,0,80,60},el::box((el::Key)1,0).column(0,0); el::Frame source)
        {
            el::Element group=el::box((el::Key)8,0).height(el::content()).width(el::px(60));
            group=mode == 0 ? group.row(0,0).wrap() : group.column(0,0);
            if (mode == 2) group=group.height(el::content().between(0,50));
            el::Node parent=source.add(source.root()!!,group)!!;
            el::Node list=source.uniform_list(parent,el::box((el::Key)2,0).height(el::content()).width(el::px(20)),
                {mode ? 4 : 2,20,0,false},handle,{.sizing=el::UniformSizing.INFER})!!;
            if (!mode) (void)source.add(parent,el::box((el::Key)9,10).width(el::px(40)))!!;
            source.layout()!!;
            source.@uniform_rows(list; uint index, el::Node item)
            {
                (void)source.add(item,el::box((el::Key)7,20).on_click((ui::Action)(index+1)).bg(ui::rgb(0x225588)))!!;
            }!!;
            float expected=mode == 0 ? 40 : mode == 1 ? 80 : 50;
            check(source.bounds(parent)!!.height == expected && source.bounds(list)!!.height == expected,
                "Intrinsic row-wrap cross size stays unbounded; content parent carries full model preference until constrained");
            source.prepaint()!!; source.paint()!!; source.commit()!!;
        }!!;
        check(handle.bounds()!!.height == (mode == 0 ? 40 : mode == 1 ? 80 : 50) && handle.max_offset()!!.y == (mode == 2 ? 30 : 0),
            "Scroll range uses assigned local viewport rather than ancestor clip or intrinsic measurement placeholder");
    }
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void flex_siblings(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    for (uint mode=0;mode<3;mode++)
    {
        tree.@frame({0,0,80,100},el::box((el::Key)1,0).column(0,0); el::Frame source)
        {
            (void)source.add(source.root()!!,el::box((el::Key)8,20))!!;
            el::Element description=el::box((el::Key)2,0).height(el::content());
            description=mode == 1 ? description.shrink() : description.grow();
            el::Node list=source.uniform_list(source.root()!!,description,{mode == 2 ? 1 : 1000000,20,0,false},handle,
                {.sizing=mode ? el::UniformSizing.INFER : el::UniformSizing.AUTO})!!;
            el::Node footer=source.add(source.root()!!,el::box((el::Key)9,10))!!;
            source.layout()!!;
            source.@uniform_rows(list; uint index, el::Node item) { (void)index; (void)item; }!!;
            check(source.bounds(list)!!.height == 70 && source.bounds(footer)!!.y == 90,
                "Auto growth, Infer shrink and explicit Infer growth share remaining header/footer space through existing flex weights");
            source.prepaint()!!; source.paint()!!; source.commit()!!;
        }!!;
    }
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!; preferred_and_styles(&app); placement_and_rollback(&app); measured_intrinsic(&app); responsive_reconciliation(&app); intrinsic_contexts(&app); flex_siblings(&app); app.close()!!;
    io::printn("Uniform sizing V107 checks passed: Auto/Infer, available height/constraints/styles, margins/anchors, measured natural width and responsive reconciliation, commit-only rollback");
}

module uniform_measure_checks;
import gpui, ui, image, platform, ownership, std::io, libc;
import ui::elements @public;
alias el=module ui::elements;
excuse { SAMPLE_FAILED, ROW_FAILED }
struct Stats { uint samples, rows, sample_index; }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("UNIFORM MEASUREMENT CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn Stats? draw(el::Tree* tree, el::ScrollHandle handle, uint count=1000000, uint selected=2, float width=60,
    bool wrapped=false, bool commit=true, bool sample_fail=false, bool row_fail=false)
{
    Stats stats;
    tree.@frame({10,20,width,64},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list=source.measured_uniform_list(source.root()!,el::box((el::Key)2,64).inset(2),{count,selected,1,false},handle)!;
        source.layout()!;
        uint resources=tree.app.live_resources;
        source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node row)
        {
            bool sample=frame.tree != tree;
            if (sample) { stats.samples++; stats.sample_index=index; }
            else { stats.rows++; }
            check(@fault_is(frame.layout(),el::WRONG_PHASE) && @fault_is(frame.prepaint(),el::WRONG_PHASE),
                "Sample and visible builders stay in bounded build scope");
            check(@fault_is(source.add(source.root()!,el::box((el::Key)99,1)),el::WRONG_PHASE),
                "Shared builder cannot mutate source ancestors during sample or visible scopes");
            if (wrapped)
            {
                el::Node wrap=frame.add(row,el::box((el::Key)7,0).height(el::content()).width(el::percent(1)).row(0,2).wrap(3))!;
                for (uint i=0;i<4;i++) (void)frame.add(wrap,el::box((el::Key)(i+10),10).width(el::px(20)).bg(ui::rgb(0x123456)))!;
            }
            else
            {
                (void)frame.add(row,el::box((el::Key)7,10+(float)(index%3)*5).label("row",1,ui::rgb(0xffffff)).on_click((ui::Action)(index+1)))!;
            }
            if (sample && sample_fail) return SAMPLE_FAILED~;
            if (!sample && row_fail) return ROW_FAILED~;
        }!;
        check(tree.app.live_resources == resources,"Temporary sample tree detaches its app resource before visible publication");
        check(el::validate_frame(source)!.node_count == 2+stats.rows*(wrapped ? 6 : 2) &&
            el::validate_frame(source)!.text_count == (sz)(wrapped ? 0 : stats.rows*3),
            "Representative nodes/text are excluded from the actual frame budgets");
        source.prepaint()!; source.paint()!; if (commit) source.commit()!;
    }!;
    return stats;
}
fn void selection_and_responsive(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; uint resources=app.live_resources;
    Stats stats=draw(&tree,handle)!!;
    el::UniformListInfo info=handle.uniform_info()!!;
    check(stats.samples == 1 && stats.rows == 4 && stats.sample_index == 2 && info.measurement.enabled &&
        info.measurement.index == 2 && info.measurement.width == 56 && info.measurement.height == 20 && info.spec.item_height == 20,
        "One selected representative row determines the full million-row model height at padded content width");
    check(handle.children_count()!! == 1000000 && handle.max_offset()!!.y == 19999940 && app.live_resources == resources,
        "Sample resources close and logical range publishes measured height");
    handle.scroll_to_top_of_item(500000)!!; stats=draw(&tree,handle)!!;
    check(stats.samples == 1 && stats.rows == 5 && handle.offset()!!.y == 10000000 && handle.top_item()!! == 500000,
        "Pending distant index is resolved after fresh representative measurement");
    stats=draw(&tree,handle,3,999)!!;
    check(stats.sample_index == 2 && handle.uniform_info()!!.measurement.index == 2,"Out-of-range representative index clamps to final model row");
    stats=draw(&tree,handle,0,999)!!;
    check(!stats.samples && !stats.rows && !handle.children_count()!! && handle.uniform_info()!!.measurement.height == 0 &&
        handle.uniform_info()!!.measurement.width == 0,"Empty model skips both sample and visible builder and publishes zero measurement");
    handle.scroll_to_top()!!; stats=draw(&tree,handle,1000000,0,50,true)!!;
    check(stats.samples == 1 && handle.uniform_info()!!.measurement.width == 46 && handle.uniform_info()!!.measurement.height == 23,
        "Representative wrap layout resolves two rows at assigned content width");
    handle.restore_anchor({5,-3})!!;
    (void)draw(&tree,handle,1000000,0,25,true)!!;
    check(handle.uniform_info()!!.measurement.width == 21 && handle.uniform_info()!!.measurement.height == 49 &&
        handle.logical_scroll_top()!!.index == 5 && handle.logical_scroll_top()!!.offset == -3,
        "Width change remeasures responsive row height before queued logical anchor restoration");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void failures(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; (void)draw(&tree,handle)!!;
    uint resources=app.live_resources; el::UniformListInfo prior=handle.uniform_info()!!;
    handle.scroll_to_top_of_item(500000)!!;
    check(@fault_is(draw(&tree,handle,1000000,1,60,false,true,true),SAMPLE_FAILED) &&
        handle.info()!!.pending && !handle.offset()!!.y && app.live_resources == resources && handle.uniform_info()!!.measurement.height == prior.measurement.height,
        "Sample failure releases temporary resources without consuming pending request or publishing metadata");
    check(@fault_is(draw(&tree,handle,1000000,1,60,false,true,false,true),ROW_FAILED) && handle.info()!!.pending && app.live_resources == resources &&
        handle.uniform_info()!!.measurement.height == 20,
        "Visible builder failure after sample also preserves source output and resources");
    (void)draw(&tree,handle,1000000,1,60,false,false)!!;
    check(handle.info()!!.pending && !handle.offset()!!.y && handle.uniform_info()!!.measurement.height == 20,"Painted abort preserves old measured snapshot and pending index");
    (void)draw(&tree,handle,1000000,1)!!;
    check(!handle.info()!!.pending && handle.offset()!!.y == 7500000 && handle.uniform_info()!!.measurement.height == 15,
        "Successful measured retry publishes changed sample and resolves index against the new height together");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn uint leases(el::ScrollRegistry* registry)
{
    uint count=0;
    foreach (entry : registry.leases.leases) if (entry.alive) count++;
    return count;
}
fn void image_and_binding(gpui::App* app)
{
    image::Registry images; images.init()!!; char[192] pixels;
    foreach (&pixel : pixels) *pixel=255;
    image::Owner picture=image::rgba(&images,4,12,pixels[..])!!;
    el::ScrollRegistry registry; registry.init(app)!!;
    el::ScrollHandle outer=registry.create()!!; el::ScrollHandle inner=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    for (uint pass=0;pass<2;pass++)
    {
        inner.set_offset({0,20})!!;
        tree.@frame({0,0,60,40},el::box((el::Key)1,0).column(0,0); el::Frame source)
        {
            el::Node list=source.measured_uniform_list(source.root()!!,el::box((el::Key)2,40),{1,0,0,false},outer)!!;
            source.layout()!!; uint before=leases(&registry);
            source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node row)
            {
                (void)index;
                (void)frame.add(row,el::box((el::Key)7,0).height(el::content()).column(2,0).picture(picture)
                    .label("row",1,ui::rgb(0xffffff)).scroll_y().track_scroll(inner))!!;
                check(inner.info()!!.pending,"Sample/build never consumes nested scroll requests");
                if (frame.tree != &tree)
                {
                    check(leases(&registry) == before && !el::scroll_data(inner)!!.staging_tree &&
                        el::scroll_data(inner)!!.bound_tree == (pass ? &tree : null) && tree.state.staging.images.count == 0,
                        "Image sample owns separate atlas and validates nested tracker without cloning/capturing/rebinding it");
                    frame.tree.state.uniform_build=false; frame.layout()!!;
                    check(@fault_is(frame.prepaint(),el::WRONG_PHASE),"Even a laid-out sample frame cannot publish IDs, actions, hits or scroll bindings");
                    frame.tree.state.phase=el::Phase.BUILD; frame.tree.state.uniform_build=true;
                }
                else { check(leases(&registry) == before+1,"Actual row alone acquires nested tracker frame pin"); }
            }!!;
            check(tree.state.staging.images.count == 1 && tree.state.text_count == 3,"Only actual image/text occupies source staging atlas and text arena");
            source.prepaint()!!; source.paint()!!; source.commit()!!;
        }!!;
        check(outer.uniform_info()!!.measurement.height == 16 && !inner.info()!!.pending && inner.info()!!.bound && leases(&registry) == 4,
            "Natural image plus padding determines row height; actual commit alone publishes nested binding and request");
    }
    picture.release()!!; tree.close()!!; outer.release()!!; inner.release()!!; registry.close()!!; images.close()!!;
}
fn void? fail_measure(el::Frame source, el::Node list, bool zero=false)
{
    source.@measure_uniform(list; el::Frame frame, uint index, el::Node row)
    {
        (void)index;
        if (!zero) return SAMPLE_FAILED~;
        (void)frame.add(row,el::box((el::Key)7,0))!;
    }!;
}
fn void? premature_rows(el::Frame source, el::Node list)
{
    source.@uniform_rows(list; uint index, el::Node row) { (void)index; (void)row; }!;
}
fn void caught_and_two_phase(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; (void)draw(&tree,handle)!!;
    uint resources=app.live_resources;
    tree.@frame({0,0,60,40},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list=source.measured_uniform_list(source.root()!!,el::box((el::Key)2,40),{100,0,0,false},handle)!!;
        source.layout()!!;
        check(@fault_is(premature_rows(source,list),el::WRONG_PHASE),"Measured list cannot materialize before successful measurement");
        check(@fault_is(fail_measure(source,list),SAMPLE_FAILED) && @fault_is(source.prepaint(),el::WRONG_PHASE) && app.live_resources == resources,
            "Caught sample failure cannot publish incomplete source and drops temporary app resource");
        check(@fault_is(fail_measure(source,list,true),el::INVALID_ELEMENT) && @fault_is(source.prepaint(),el::WRONG_PHASE),
            "Zero-height representative rejects before accepting measurement");
    }!!;
    check(handle.uniform_info()!!.measurement.height == 20,"Failed/caught sample preserves previous committed measurement");
    tree.@frame({0,0,60,40},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list=source.measured_uniform_list(source.root()!!,el::box((el::Key)2,0).height(el::content().between(0,40)),{100,50,0,false},handle,{.sizing=el::UniformSizing.INFER})!!;
        source.layout()!!;
        source.@measure_uniform(list; el::Frame frame, uint index, el::Node row)
        {
            check(index == 50,"Separate measurement scope receives selected model index");
            (void)frame.add(row,el::box((el::Key)7,10))!!;
        }!!;
        check(source.bounds(list)!!.height == 40,"Representative extent participates in constrained intrinsic list sizing before rows");
        source.@uniform_rows(list; uint index, el::Node row)
        {
            (void)index;
            (void)source.add(row,el::box((el::Key)7,10))!!;
        }!!;
        source.prepaint()!!; source.paint()!!; source.commit()!!;
    }!!;
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void native_text(gpui::App* app)
{
    if (!platform::capabilities().shaped_text) return;
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    tree.@frame({0,0,140,60},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list=source.measured_uniform_list(source.root()!!,el::box((el::Key)2,60),{10,4,0,false},handle)!!;
        source.layout()!!;
        source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node row)
        {
            (void)index;
            (void)frame.add(row,el::box((el::Key)7,0).height(el::content()).inset(3).shaped_label("Measured row",16,ui::rgb(0xffffff)))!!;
        }!!;
        source.prepaint()!!; source.paint()!!; source.commit()!!;
    }!!;
    check(handle.uniform_info()!!.measurement.height > 10 && tree.state.scene.atlas.count == 1 && tree.quads()!!.len > 0,
        "Selected native shaper determines representative height and only actual frame text atlas supplies paint");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void? coupled(el::Tree* tree, el::ScrollHandle fixed, el::ScrollHandle measured, bool late)
{
    tree.@frame({0,0,60,100},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node a=source.uniform_list(source.root()!,el::box((el::Key)2,0).grow(),{100,10,0,false},fixed)!;
        el::Node b=source.measured_uniform_list(source.root()!,el::box((el::Key)3,0).height(el::content()),{2,0,0,false},measured,{.sizing=el::UniformSizing.INFER})!;
        source.layout()!;
        if (late) source.@uniform_rows(a; uint index, el::Node row) { (void)index; (void)row; }!;
        source.@measure_uniform(b; el::Frame frame, uint index, el::Node row)
        {
            (void)index; (void)frame.add(row,el::box((el::Key)7,20))!;
        }!;
        if (!late) source.@uniform_rows(a; uint index, el::Node row) { (void)index; (void)row; }!;
        source.@uniform_rows(b; uint index, el::Node row) { (void)index; (void)source.add(row,el::box((el::Key)7,20))!; }!;
        source.prepaint()!; source.paint()!; source.commit()!;
    }!;
}
fn void viewport_dependencies(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle fixed=registry.create()!!; el::ScrollHandle measured=registry.create()!!;
    el::Tree tree; tree.init(app)!!; fixed.scroll_to_top_of_item(5)!!;
    check(@fault_is(coupled(&tree,fixed,measured,true),el::LAYOUT_UNSTABLE) && fixed.info()!!.pending && !fixed.info()!!.bound,
        "Later sibling measurement changing an already materialized viewport rejects before publishing stale rows/offsets");
    coupled(&tree,fixed,measured,false)!!;
    check(fixed.bounds()!!.height == 60 && measured.bounds()!!.height == 40 && fixed.top_item()!! == 5 && !fixed.info()!!.pending,
        "Measuring coupled siblings before materialization resolves intrinsic/flex viewports and pending index correctly");
    tree.close()!!; fixed.release()!!; measured.release()!!; registry.close()!!;
}
fn void? sample_tracker(el::Frame source, el::Node list, el::ScrollHandle nested)
{
    source.@measure_uniform(list; el::Frame frame, uint index, el::Node row)
    {
        (void)index;
        (void)frame.add(row,el::box((el::Key)7,10).column(0,0).scroll_y().track_scroll(nested))!;
    }!;
}
fn void tracker_guards(gpui::App* app)
{
    gpui::App other; other.init()!!; el::ScrollRegistry foreign_registry; foreign_registry.init(&other)!!;
    el::ScrollHandle foreign=foreign_registry.create()!!;
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::ScrollHandle stale=registry.create()!!; el::ScrollHandle old=stale; stale.release()!!;
    el::Tree tree; tree.init(app)!!; uint resources=app.live_resources;
    tree.@frame({0,0,60,40},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list=source.measured_uniform_list(source.root()!!,el::box((el::Key)2,40),{1,0,0,false},handle)!!;
        source.layout()!!;
        check(@fault_is(sample_tracker(source,list,foreign),gpui::WRONG_APP) && @fault_is(sample_tracker(source,list,old),ownership::STALE_HANDLE) &&
            app.live_resources == resources && !el::scroll_data(foreign)!!.staging_tree && !foreign.info()!!.bound,
            "Nonbinding sample trackers still validate app and lease identity and clean temporary frames on rejection");
    }!!;
    tree.close()!!; handle.release()!!; registry.close()!!; foreign.release()!!; foreign_registry.close()!!; other.close()!!;
}
fn void budget_boundary(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; char[4093] filler; foreach (&byte : filler) *byte='x';
    tree.@frame({0,0,60,30},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        for (uint i=0;i<58;i++)
        {
            el::Element description=el::box((el::Key)(100+i),0);
            if (!i) description=description.label((String)filler[..],1,ui::rgb(0xffffff));
            (void)source.add(source.root()!!,description)!!;
        }
        el::Node list=source.measured_uniform_list(source.root()!!,el::box((el::Key)2,20),{1,0,0,false},handle)!!;
        source.layout()!!;
        source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node row)
        {
            (void)index;
            (void)frame.add(row,el::box((el::Key)7,10).label("row",1,ui::rgb(0xffffff)))!!;
        }!!;
        check(tree.state.node_count == 62 && tree.state.text_count == 4096,"Representative construction succeeds beside full source text arena without consuming source node/text capacity");
        source.prepaint()!!; source.paint()!!; source.commit()!!;
    }!!;
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!; selection_and_responsive(&app); failures(&app); image_and_binding(&app); caught_and_two_phase(&app); native_text(&app); viewport_dependencies(&app); tracker_guards(&app); budget_boundary(&app); app.close()!!;
    io::printn("Uniform measurement V105 checks passed: selected/empty sample, responsive sizing, isolated budgets, measured index/anchor requests and transactional cleanup");
}

module variable_discovery_checks;
import gpui, ui, ui::list, ui::elements, std::io, libc;
alias li=module ui::list;
alias el=module ui::elements;
excuse { SAMPLE_FAILED, ROW_FAILED }
struct Counts { uint samples, rows, first, last; el::ElementId marker; }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("VARIABLE DISCOVERY CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn float row_height(uint index) => (float)(index%3+1)*10;
fn Counts? draw(el::Tree* tree, li::State model, el::ScrollHandle handle, float height=60, bool commit=true,
    uint failure=0, el::VariableListOptions options={}, bool infer=false, bool zero=false, float width=80, float scale=1, bool marker=false)
{
    Counts counts;
    tree.@frame({10,20,width,height},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Element description=el::box((el::Key)2,height); if (infer) description.height_size=el::content();
        el::Node list=source.variable_list(source.root()!,description,model,handle,options)!;
        el::Node leaf;
        source.layout()!;
        source.@measured_variable_rows(list; el::Frame frame, uint index, el::Node row)
        {
            bool sample=frame.tree != tree;
            if (sample)
            {
                if (!counts.samples) counts.first=index;
                counts.last=index; counts.samples++;
            }
            else { counts.rows++; }
            (void)frame.add(row,el::box((el::Key)7,zero ? 0 : row_height(index)*scale).width(el::px(200)).bg(ui::rgb(0x225588)).on_click((ui::Action)(index+1)))!;
            if (marker && index == 500)
            {
                el::Node target=frame.add(row,el::box((el::Key)8,2).width(el::px(10)).absolute().top(el::px(row_height(index)*scale-2)).on_click((ui::Action)900))!;
                if (!sample) leaf=target;
            }
            if (failure == 1 && sample) return SAMPLE_FAILED~;
            if (failure == 2 && !sample) return ROW_FAILED~;
        }!;
        source.prepaint()!; if (leaf.frame.tree) counts.marker=source.id(leaf)!;
        source.paint()!; if (commit) source.commit()!;
    }!;
    return counts;
}
fn void lazy_start_and_jump(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(1000)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; Counts counts=draw(&tree,model,handle)!!;
    check(counts.samples == 4 && counts.rows == 3 && model.summary()!!.unknown == 996 && model.summary()!!.height == 70 &&
        handle.info()!!.estimated && handle.variable_info()!!.unknown == 996 && handle.variable_info()!!.known_height == 70,
        "Unknown list discovers only viewport and positive frontier, preserving unknown offscreen rows and estimated extent metadata");
    check(handle.top_item()!! == 0 && handle.bottom_item()!! == 2 && handle.child_bounds(2)!!.y == 50 && tree.hit(20,55)!!.action == (ui::Action)3 &&
        @fault_is(handle.child_bounds(500),li::UNKNOWN_HEIGHT),"Discovered visible geometry agrees with hits while unknown row geometry rejects");
    el::ScrollResult2D moved=tree.scroll_by(20,25,{0,12})!!;
    check(moved.consumed.y == 10 && moved.remaining.y == 2 && @fault_is(handle.bounds(),el::STALE_LAYOUT),
        "Partial model uses only known pixel extent without inventing motion through unknown content");
    counts=draw(&tree,model,handle)!!;
    check(counts.samples == 4 && handle.offset()!!.y == 10 && handle.top_item()!! == 1 && model.summary()!!.unknown == 995,
        "Scrolling to discovered frontier extends real known geometry on next frame");
    handle.scroll_to_top_of_item(500)!!; counts=draw(&tree,model,handle)!!;
    check(counts.samples == 5 && counts.first == 500 && counts.rows == 3 && handle.top_item()!! == 500 && handle.child_bounds(500)!!.y == 20 &&
        tree.hit(20,25)!!.action == (ui::Action)501 && model.summary()!!.unknown == 990 && !handle.info()!!.pending,
        "Logical jump samples distant viewport directly without callbacks for preceding unknown rows");
    check(@fault_is(model.prefix_height(500),li::UNKNOWN_HEIGHT) && @fault_is(handle.child_bounds(0),li::UNKNOWN_HEIGHT) && handle.child_bounds(499)!!.y == 0,
        "Absolute prefix and bounds across unknown gap reject while contiguous viewport-relative bounds remain available");
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void targets_and_backfill(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(1000)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; handle.scroll_to_bottom()!!; Counts counts=draw(&tree,model,handle)!!;
    check(counts.samples <= 6 && handle.bottom_item()!! == 999 && handle.child_bounds(999)!!.y+handle.child_bounds(999)!!.height == 80 &&
        model.summary()!!.unknown > 990,"End request walks backward to fill viewport without measuring unknown prefix");
    model.reset(1000)!!; handle.reveal_item(500,{.y=el::RevealAlign.CENTER})!!; counts=draw(&tree,model,handle)!!;
    check(counts.first == 500 && handle.child_bounds(500)!!.y == 35 && handle.child_bounds(500)!!.height == 30 && model.summary()!!.unknown > 990,
        "Center target measures itself then leading/trailing rows using actual target height");
    model.reset(1000)!!; handle.reveal_item(0,{.y=el::RevealAlign.CENTER})!!; counts=draw(&tree,model,handle)!!;
    check(!handle.offset()!!.y && handle.top_item()!! == 0 && handle.bottom_item()!! == 2,
        "Near-start center clamping extends trailing coverage after leading backfill reaches model start");
    model.reset(1000)!!; handle.set_offset({0,100})!!; counts=draw(&tree,model,handle)!!;
    check(handle.offset()!!.y == 100 && model.prefix_height(9)!! == 180 && handle.top_item()!! == 5 && counts.samples == 10,
        "Physical pixel target discovers required prefix rather than assigning arbitrary offscreen estimates");
    model.reset(3)!!; handle.scroll_to_top_of_item(5)!!; (void)draw(&tree,model,handle)!!;
    check(handle.info()!!.pending,"Future target remains queued while current unknown model becomes measurable");
    model.splice(3,3,5)!!; (void)draw(&tree,model,handle)!!;
    check(!handle.info()!!.pending && handle.top_item()!! == 5,"Newly inserted unknown target resolves without caller-provided uniform hints");
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void modes_and_failure(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(20)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app,el::LEGACY_TREE_LIMITS)!!; ulong revision=model.revision()!!; uint resources=app.live_resources;
    (void)draw(&tree,model,handle,60,false)!!;
    check(model.revision()!! == revision && model.summary()!!.unknown == 20 && !handle.info()!!.bound,"Painted discovery abort preserves all original unknowns and unbound snapshot");
    handle.scroll_to_top_of_item(10)!!;
    check(@fault_is(draw(&tree,model,handle,60,true,1),SAMPLE_FAILED) && model.summary()!!.unknown == 20 && model.revision()!! == revision &&
        handle.info()!!.pending && app.live_resources == resources,"Sample failure cleans isolated tree/candidate and preserves unknowns and request");
    check(@fault_is(draw(&tree,model,handle,60,true,2),ROW_FAILED) && model.summary()!!.unknown == 20 && handle.info()!!.pending,
        "Actual builder failure cannot publish completed discovery samples");
    (void)draw(&tree,model,handle)!!;
    check(model.revision()!! == revision+1 && !handle.info()!!.pending,"Valid retry publishes one discovery revision with scene and request");
    model.reset(20)!!; el::VariableListOptions all={.measuring=el::ListMeasuring.ALL}; Counts counts=draw(&tree,model,handle,60,true,0,all)!!;
    check(counts.samples == 20 && counts.rows == 3 && !model.summary()!!.unknown && model.summary()!!.measured == 20 && !handle.info()!!.estimated &&
        handle.max_offset()!!.y == 330,"Explicit all-item measurement discovers complete extent before visible materialization");
    model.reset(20)!!; all.horizontal=el::ListWidth.UNCONSTRAINED;
    counts=draw(&tree,model,handle,60,true,0,all)!!;
    check(counts.samples == 40 && handle.max_offset()!!.x == 120 && !handle.info()!!.estimated,
        "All-item measurement reconciles natural-width change and marks complete fresh cache");
    model.reset(96)!!; all.horizontal=el::ListWidth.FIT_LIST; counts=draw(&tree,model,handle,60,true,0,all)!!;
    check(counts.samples == 96 && model.summary()!!.measured == 96 && handle.max_offset()!!.y == 1860,
        "Explicit all mode exceeds the visible-only sample budget without exceeding actual frame materialization limits");
    model.reset(1000)!!; revision=model.revision()!!; handle.set_offset({0,1000000})!!;
    check(@fault_is(draw(&tree,model,handle),el::CAPACITY) && model.revision()!! == revision && model.summary()!!.unknown == 1000 && handle.info()!!.pending,
        "Discovery sample budget rejects distant physical prefix traversal atomically rather than publishing a partial incorrect position");
    el::Tree wide; wide.init(app)!!; el::ScrollHandle wide_handle=scrolls.create()!!; wide_handle.set_offset({0,1000000})!!;
    check(@fault_is(draw(&wide,model,wide_handle),el::CAPACITY) && model.revision()!! == revision && model.summary()!!.unknown == 1000,
        "Discovery sample budget is fixed (VARIABLE_SAMPLE_BUDGET), not scaled by the default tree node cap");
    wide.close()!!; wide_handle.release()!!;
    handle.scroll_to_top()!!; (void)draw(&tree,model,handle)!!;
    model.reset(5)!!; counts=draw(&tree,model,handle,60,true,0,{},false,true)!!;
    check(counts.samples == 5 && !counts.rows && !model.summary()!!.unknown && !model.summary()!!.height && !handle.info()!!.estimated,
        "Actual zero-height discovery reaches known empty geometry without fabricated positive hints");
    model.reset(1000)!!; counts=draw(&tree,model,handle,60,true,0,{.sizing=el::ListSizing.INFER},true)!!;
    check(counts.samples == 4 && handle.bounds()!!.height == 60 && model.summary()!!.unknown == 996,
        "Infer sizing bootstraps unknown content and grows to available height through frontier discovery");
    model.reset(1000)!!; handle.scroll_to_top_of_item(500)!!; counts=draw(&tree,model,handle,0)!!;
    check(!counts.samples && !counts.rows && handle.info()!!.pending && model.summary()!!.unknown == 1000,
        "Zero viewport skips unknown sampling and retains unresolved request");
    (void)draw(&tree,model,handle)!!; check(handle.top_item()!! == 500 && !handle.info()!!.pending,"Restored viewport resolves retained logical request");
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void nearest_with_unknown_gap(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(3)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; (void)draw(&tree,model,handle)!!;
    model.splice(1,1,500)!!; handle.reveal_item(501)!!; Counts counts=draw(&tree,model,handle)!!;
    check(counts.first == 501 && handle.child_bounds(501)!!.y >= 20 && handle.child_bounds(501)!!.y+handle.child_bounds(501)!!.height <= 80 &&
        !handle.info()!!.pending && model.summary()!!.unknown > 490,
        "Nearest reveal cannot classify a known target across an unknown inserted gap as already visible");
    model.reset(1000)!!; handle.reveal_item(500)!!; counts=draw(&tree,model,handle,60,true,0,{},false,false,80,3)!!;
    check(counts.first == 500 && handle.child_bounds(500)!!.height == 90 && handle.child_bounds(500)!!.y == 20,
        "Nearest reveal aligns oversized freshly discovered row at its start");
    model.reset(1000)!!; handle.scroll_to_top_of_item(500)!!;
    counts=draw(&tree,model,handle,60,true,0,{},false,false,80,3,true)!!;
    handle.reveal(counts.marker,{.y=el::RevealAlign.CENTER})!!;
    Counts? rendered=draw(&tree,model,handle,60,true,0,{},false,false,80,3,true);
    if (catch err=rendered) { check(false,"Keyed reveal must materialize adjacent rows exposed by exact descendant alignment"); }
    check(tree.hit(15,50)!!.action == (ui::Action)900 && !handle.info()!!.pending,
        "Deferred exact keyed alignment agrees with final hit geometry after unknown-row discovery");
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!; lazy_start_and_jump(&app); targets_and_backfill(&app); modes_and_failure(&app); nearest_with_unknown_gap(&app); app.close()!!;
    io::printn("Variable discovery V113 checks passed: lazy unknown viewport/target/end traversal, prefix/zero/Infer discovery, explicit all-item measurement, estimated geometry and commit-only failure rollback");
}

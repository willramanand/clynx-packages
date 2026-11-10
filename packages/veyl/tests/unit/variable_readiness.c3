module variable_readiness_checks;
import gpui, ui, ui::list, ui::elements, std::io, libc;
alias li=module ui::list;
alias el=module ui::elements;
excuse { SAMPLE_FAILED, ROW_FAILED }
struct Counts { uint samples, rows; bool[128] seen; el::Frame frame; el::Node row; }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("VARIABLE READINESS CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn Counts? draw(el::Tree* tree, li::State model, el::ScrollHandle handle, el::VariableListOptions options={},
    uint not_ready=uint::max, bool declare=true, bool commit=true, uint failure=0, bool zero=false,
    float width=80, float height=60, bool mismatch=false, float extra=0, uint provisional_first=0)
{
    Counts counts;
    tree.@frame({10,20,width,height},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list=source.variable_list(source.root()!,el::box((el::Key)2,height),model,handle,options)!;
        source.layout()!;
        source.@measured_variable_rows(list; el::Frame frame, uint index, el::Node row)
        {
            bool sample=frame.tree != tree;
            if (sample)
            {
                counts.samples++; if (index < 128) counts.seen[index]=true;
            }
            else { counts.rows++; counts.frame=frame; counts.row=row; }
            check(@fault_is(frame.variable_row_ready(frame.root()!,true),el::WRONG_PHASE),"Readiness declaration cannot target frame root outside current row");
            el::Node foreign=row; foreign.frame.epoch++;
            check(@fault_is(frame.variable_row_ready(foreign,true),el::STALE_NODE),"Readiness validates row provenance before changing declaration");
            if (declare)
            {
                bool ready=(index != not_ready || (!sample && mismatch)) && counts.samples > provisional_first;
                frame.variable_row_ready(row,ready)!;
                check(@fault_is(frame.variable_row_ready(row,!ready),el::WRONG_PHASE),"Readiness declaration is single-shot within each row scope");
            }
            float size=zero ? 0 : 20+(index == 50 ? extra : 0);
            (void)frame.add(row,el::box((el::Key)7,size).width(el::px(200)).bg(ui::rgb(0x225588)).on_click((ui::Action)(index+1)))!;
            if (failure == 1 && sample) return SAMPLE_FAILED~;
            if (failure == 2 && !sample) return ROW_FAILED~;
        }!;
        if (counts.rows) check(@fault_is(source.variable_row_ready(counts.row,true),el::WRONG_PHASE),"Readiness expires when the row build scope ends");
        source.prepaint()!; source.paint()!; if (commit) source.commit()!;
    }!;
    return counts;
}
fn void visible_hints_and_zero(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(1000)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; Counts counts=draw(&tree,model,handle,{},1)!!;
    check(counts.samples == 4 && counts.rows == 3 && model.item(1)!!.known && !model.item(1)!!.measured &&
        model.item(1)!!.size.height == 20 && model.summary()!!.unknown == 996 && handle.variable_info()!!.provisional && handle.info()!!.estimated,
        "Not-ready sample publishes known size hint without claiming a completed measurement or full-model extent");
    check(@fault_is(counts.frame.variable_row_ready(counts.row,true),el::STALE_FRAME),"Copied actual frame readiness authority expires after frame scope");
    uint thread=app.thread; app.thread++;
    check(@fault_is(counts.frame.variable_row_ready(counts.row,true),gpui::WRONG_THREAD),"Readiness checks App thread before copied frame authority"); app.thread=thread;
    ulong revision=model.revision()!!; (void)app.take_redraw()!!;
    counts=draw(&tree,model,handle,{},1)!!;
    check(counts.samples == 3 && counts.seen[1] && model.revision()!! == revision && !app.take_redraw()!! && handle.variable_info()!!.provisional,
        "Unchanged provisional rows retry once per frame without consuming another revision or forcing a redraw loop");
    counts=draw(&tree,model,handle)!!;
    check(model.item(1)!!.measured && model.revision()!! == revision+1 && !handle.variable_info()!!.provisional && handle.info()!!.estimated,
        "Readiness promotion clears provisional frame status while unknown offscreen rows keep extent estimated");
    model.reset(5)!!;
    counts=draw(&tree,model,handle,{},2,true,true,0,true)!!;
    check(counts.samples == 5 && !counts.rows && !model.summary()!!.unknown && !model.item(2)!!.measured && handle.variable_info()!!.provisional,
        "Zero-size not-ready sample stays known and provisional rather than disappearing as a finished measurement");
    revision=model.revision()!!; (void)app.take_redraw()!!;
    counts=draw(&tree,model,handle,{},2,true,true,0,true)!!;
    check(counts.samples == 1 && counts.seen[2] && model.revision()!! == revision && !app.take_redraw()!!,
        "A zero-height provisional hint is retried on a later frame without same-frame spinning");
    counts=draw(&tree,model,handle,{},uint::max,true,true,0,true)!!;
    check(counts.samples == 1 && model.item(2)!!.measured && !handle.info()!!.estimated && !handle.variable_info()!!.provisional,
        "Zero-height readiness can complete the whole model");
    model.reset(3)!!; counts=draw(&tree,model,handle,{},uint::max,false)!!;
    check(model.summary()!!.measured == 3 && !handle.variable_info()!!.provisional,"Omitted readiness declaration preserves default ready behavior");
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void cached_all_and_invalidation(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(96)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; el::VariableListOptions all={.measuring=el::ListMeasuring.ALL};
    Counts counts=draw(&tree,model,handle,all)!!;
    check(counts.samples == 96 && counts.rows == 3 && model.summary()!!.measured == 96 && !handle.info()!!.estimated,
        "Initial ALL pass measures every item and renders only the visible rows");
    ulong revision=model.revision()!!; counts=draw(&tree,model,handle,all)!!;
    check(counts.samples == 3 && counts.seen[0] && counts.seen[2] && !counts.seen[50] && !counts.seen[80] && model.revision()!! == revision,
        "Unchanged ALL frame reuses completed offscreen cache and samples visible rows afresh");
    counts=draw(&tree,model,handle,all,uint::max,true,true,0,false,80,120)!!;
    check(counts.samples == 6 && counts.rows == 6 && !counts.seen[50],"Height-only resize samples fresh expanded viewport without discarding offscreen cache");
    model.remeasure_items(50,51)!!; counts=draw(&tree,model,handle,all,uint::max,true,true,0,false,80,60,false,10)!!;
    check(counts.samples == 4 && counts.seen[50] && !counts.seen[80] && model.item(50)!!.size.height == 30 && handle.max_offset()!!.y == 1870,
        "Selective invalidation remeasures one offscreen item and updates complete extent");
    model.remeasure_items(50,51)!!; counts=draw(&tree,model,handle,all,50)!!;
    check(counts.samples == 4 && !model.item(50)!!.measured && handle.variable_info()!!.provisional && handle.info()!!.estimated,
        "ALL not-ready offscreen item retains a hint and marks the current measurement pass provisional");
    revision=model.revision()!!; counts=draw(&tree,model,handle,all,50)!!;
    check(counts.samples == 4 && counts.seen[50] && model.revision()!! == revision,"ALL retries provisional offscreen item once alongside visible samples");
    counts=draw(&tree,model,handle,all)!!;
    check(counts.samples == 4 && model.summary()!!.measured == 96 && !handle.variable_info()!!.provisional && !handle.info()!!.estimated,
        "Later offscreen readiness completes cache without remeasuring every completed row");
    model.splice(20,20,2)!!; counts=draw(&tree,model,handle,all)!!;
    check(counts.samples == 5 && counts.seen[20] && counts.seen[21] && !counts.seen[80] && model.summary()!!.measured == 98,
        "Splice preserves completed survivors and schedules only inserted unknown rows plus visible rows");
    counts=draw(&tree,model,handle,all,uint::max,true,true,0,false,100)!!;
    check(counts.samples == 98 && model.summary()!!.measured == 98,"Width invalidation remeasures every item before reusing the full cache");
    all.horizontal=el::ListWidth.UNCONSTRAINED;
    counts=draw(&tree,model,handle,all,uint::max,true,true,0,false,100)!!;
    check(counts.samples == 196 && handle.max_offset()!!.x == 100,"Mode and natural-width changes each invalidate incompatible completed dimensions");
    model.remeasure()!!; counts=draw(&tree,model,handle,all,uint::max,true,true,0,false,100)!!;
    check(counts.samples == 98,"Explicit full invalidation reruns complete measurement at unchanged constraint");
    model.reset(20)!!; counts=draw(&tree,model,handle,all,uint::max,true,true,0,false,80,60,false,0,20)!!;
    check(counts.samples == 40 && model.summary()!!.measured == 20 && !handle.variable_info()!!.provisional && !handle.info()!!.estimated,
        "Provisional samples from superseded width cannot poison final complete measurement metadata");
    model.reset(96)!!; counts=draw(&tree,model,handle)!!;
    check(counts.samples == 4 && model.summary()!!.measured == 4,"Visible discovery caches real frontier measurements");
    all.horizontal=el::ListWidth.FIT_LIST; counts=draw(&tree,model,handle,all)!!;
    check(counts.samples == 95 && model.summary()!!.measured == 96 && !counts.seen[3],
        "Switching to ALL reuses completed frontier cache while filling unknown rows and refreshing the viewport");
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void rollback_and_scope(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(20)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; el::VariableListOptions all={.measuring=el::ListMeasuring.ALL};
    (void)draw(&tree,model,handle,all)!!;
    el::ElementId old=tree.hit(20,25)!!.id; ulong revision=model.revision()!!;
    (void)draw(&tree,model,handle,all,1,true,false)!!;
    check(model.revision()!! == revision && model.item(1)!!.measured && !handle.variable_info()!!.provisional && tree.hit(20,25)!!.id.equals(old),
        "Painted abort cannot publish provisional flags or revised cache");
    handle.scroll_to_top_of_item(1)!!; uint resources=app.live_resources;
    check(@fault_is(draw(&tree,model,handle,all,1,true,true,1),SAMPLE_FAILED) && model.revision()!! == revision && handle.info()!!.pending && app.live_resources == resources,
        "Sample fault drops candidate readiness and preserves queued request");
    check(@fault_is(draw(&tree,model,handle,all,1,true,true,2),ROW_FAILED) && model.revision()!! == revision && handle.info()!!.pending,
        "Actual builder fault cannot publish earlier provisional samples");
    check(@fault_is(draw(&tree,model,handle,all,1,true,true,0,false,80,60,true),el::LAYOUT_UNSTABLE) && model.revision()!! == revision &&
        handle.info()!!.pending && !handle.variable_info()!!.provisional,"Contradictory actual readiness rejects the frame rather than publishing incompatible sample metadata");
    (void)draw(&tree,model,handle,all)!!;
    check(!handle.info()!!.pending && model.summary()!!.measured == 20,"Consistent retry consumes request with complete measurements");
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list=source.variable_list(source.root()!!,el::box((el::Key)2,60),model,handle)!!; source.layout()!!;
        source.@variable_rows(list; uint index, el::Node row)
        {
            (void)index;
            check(@fault_is(source.variable_row_ready(row,false),el::WRONG_PHASE),"Cached-only builder cannot declare fresh measurement readiness");
        }!!;
        source.prepaint()!!; source.paint()!!; source.commit()!!;
    }!!;
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!; visible_hints_and_zero(&app); cached_all_and_invalidation(&app); rollback_and_scope(&app); app.close()!!;
    io::printn("Variable readiness V114 checks passed: scoped declarations, provisional/zero retries, completed offscreen cache reuse, selective invalidation, fresh visible samples and transactional fault/mismatch rollback");
}

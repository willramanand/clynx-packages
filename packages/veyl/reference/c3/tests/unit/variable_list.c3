module variable_list_checks;
import gpui, ui, ui::list, ui::elements, ownership, std::io, libc;
alias el=module ui::elements;
alias li=module ui::list;
excuse { SAMPLE_FAILED, ROW_FAILED }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("VARIABLE LIST CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn float height_at(uint index) => (float)(index%3+1)*10;
struct Counts { uint samples, rows; }
fn Counts? draw(el::Tree* tree, li::State model, el::ScrollHandle handle, bool measured=false, float height=60,
    bool commit=true, uint failure=0, float scale=1, float width=80, el::VariableListOptions options={}, bool infer=false)
{
    Counts counts;
    tree.@frame({10,20,width,height},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Element description=el::box((el::Key)2,height);
        if (infer) description.height_size=el::content();
        el::Node list=frame.variable_list(frame.root()!,description,model,handle,options)!;
        check(@fault_is(model.reset(1),li::FRAME_BUSY) && @fault_is(frame.add(list,el::box((el::Key)8,1)),el::WRONG_PHASE),
            "Captured model cannot mutate and rows cannot bypass the virtual builder");
        frame.layout()!;
        if (measured)
        {
            frame.@measured_variable_rows(list; el::Frame target, uint index, el::Node row)
            {
                bool sample=target.tree != tree;
                if (sample) { counts.samples++; } else { counts.rows++; }
                (void)target.add(row,el::box((el::Key)7,height_at(index)*scale).width(el::px(200)).bg(ui::rgb(0x225588)).on_click((ui::Action)(index+1)))!;
                if (sample && failure == 1) return SAMPLE_FAILED~;
                if (!sample && failure == 2) return ROW_FAILED~;
            }!;
        }
        else
        {
            frame.@variable_rows(list; uint index, el::Node row)
            {
                counts.rows++;
                (void)frame.add(row,el::box((el::Key)7,model.item(index)!.size.height*scale).width(el::px(200)).bg(ui::rgb(0x225588)).on_click((ui::Action)(index+1)))!;
                if (failure) return ROW_FAILED~;
            }!;
        }
        frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
    return counts;
}
fn li::State? create(li::Registry* registry, uint count)
{
    li::State model=registry.create(count)!; defer catch model.release()!!;
    li::Size[li::ITEM_LIMIT] sizes;
    for (uint i=0;i<count;i++) sizes[i]={200,height_at(i)};
    model.cache_measurements(0,sizes[:count])!;
    return model;
}
fn void geometry_and_requests(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=create(&models,1000)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!;
    Counts counts=draw(&tree,model,handle)!!;
    check(counts.rows == 3 && handle.children_count()!! == 1000 && handle.max_offset()!!.y == 19930 && handle.top_item()!! == 0 && handle.bottom_item()!! == 2,
        "Thousand variable rows materialize only viewport rows and expose full model extent/count");
    uint[8] visible; check(handle.visible_items(visible[..])!! == 3 && visible[0] == 0 && visible[2] == 2 && handle.child_bounds(2)!!.y == 50 &&
        tree.hit(20,55)!!.action == (ui::Action)3,"Variable prefixes define shared row bounds and hit geometry");
    handle.set_offset({0,5})!!; (void)draw(&tree,model,handle)!!;
    check(handle.logical_scroll_top()!!.index == 0 && handle.logical_scroll_top()!!.offset == -5 && handle.visible_items(visible[..])!! == 4,
        "Partial edge rows use full-model logical anchor and strict visible range");
    handle.scroll_to_top_of_item(500)!!; counts=draw(&tree,model,handle)!!;
    check(counts.rows == 3 && handle.offset()!!.y == 9990 && handle.top_item()!! == 500 && handle.child_bounds(500)!!.y == 20 &&
        tree.hit(20,25)!!.action == (ui::Action)501,"Distant index request jumps through prefix sums without rendering preceding rows");
    el::ElementId leaf=tree.hit(20,25)!!.id; handle.reveal(leaf,{.y=el::RevealAlign.CENTER})!!;
    (void)draw(&tree,model,handle)!!;
    check(!handle.info()!!.pending && !handle.info()!!.error && handle.offset()!!.y == 9975,
        "Keyed descendant reveal resolves model-local ID namespace and final child alignment");
    handle.restore_anchor({500,-5})!!; (void)draw(&tree,model,handle)!!;
    check(handle.offset()!!.y == 9995 && handle.logical_scroll_top()!!.index == 500 && handle.logical_scroll_top()!!.offset == -5,
        "Explicit model index anchor takes precedence over retained logical position");
    handle.scroll_to_bottom()!!; (void)draw(&tree,model,handle)!!;
    check(handle.offset()!!.y == 19930 && handle.bottom_item()!! == 999,"Bottom request uses the full varying-height model");
    handle.scroll_to_top()!!; (void)draw(&tree,model,handle)!!;
    (void)tree.scroll_by(20,25,{0,12})!!;
    check(@fault_is(handle.top_item(),el::STALE_LAYOUT),"Live scroll blocks stale world geometry");
    (void)draw(&tree,model,handle)!!;
    check(handle.offset()!!.y == 12 && handle.top_item()!! == 1 && handle.logical_scroll_top()!!.offset == -2,
        "Next frame plans from current live scroll offset");
    uint[1] short_output={99};
    check(@fault_is(handle.visible_items(short_output[..]),el::CAPACITY) && short_output[0] == 99,"Short visible output cannot partially publish");
    handle.scroll_to_top_of_item(1005)!!; (void)draw(&tree,model,handle)!!;
    check(handle.info()!!.pending,"Future variable index request stays pending");
    model.splice(1000,1000,10)!!; model.hint_uniform_height(20)!!;
    (void)draw(&tree,model,handle)!!;
    check(!handle.info()!!.pending && handle.top_item()!! == 1005,"Future target resolves after model growth and hint admission");
    tree.close()!!; model.release()!!; models.close()!!;
    check(handle.children_count()!! == 1010 && handle.child_bounds(1005)!!.height == 20,"Detached scroll geometry owns copied values after model registry closes");
    handle.release()!!; scrolls.close()!!;
}
fn void edits_and_identity(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=create(&models,100)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; handle.set_offset({0,45})!!; (void)draw(&tree,model,handle)!!;
    el::ElementId retained=tree.hit(20,25)!!.id; tree.focus(retained)!!; li::ItemId row=model.item(2)!!.id;
    model.splice(0,0,2)!!; model.hint_uniform_height(15)!!;
    (void)draw(&tree,model,handle)!!;
    check(handle.offset()!!.y == 75 && handle.top_item()!! == 4 && model.item(4)!!.id.equals(row) && tree.hit(20,25)!!.id.equals(retained) && tree.focused()!!.equals(retained),
        "Insertion before viewport retains logical row, intra-row position, element authority and visible focus");
    model.splice(0,1,0)!!; (void)draw(&tree,model,handle)!!;
    check(handle.offset()!!.y == 60 && tree.hit(20,25)!!.id.equals(retained),"Deletion before viewport shifts physical offset without changing surviving row authority");
    model.splice(3,4,0)!!; (void)draw(&tree,model,handle)!!;
    check(handle.top_item()!! == 3 && handle.logical_scroll_top()!!.offset == 0 && !tree.hit(20,25)!!.id.equals(retained),
        "Removing anchor selects next surviving row at its top and retires removed authority");
    model.splice(3,4,2)!!; model.hint_uniform_height(12)!!; (void)draw(&tree,model,handle)!!;
    check(handle.top_item()!! == 3 && handle.offset()!!.y == 45,
        "Replacing the anchor starts at the first replacement rather than skipping inserted rows");
    model.reset_with_uniform_height(100,20)!!; (void)draw(&tree,model,handle)!!;
    check(!handle.offset()!!.y,"Reset clears automatic logical anchor and returns to default start");
    li::State other=create(&models,100)!!; (void)draw(&tree,other,handle)!!;
    el::ElementId other_leaf=tree.hit(20,25)!!.id; (void)draw(&tree,model,handle)!!;
    check(!tree.hit(20,25)!!.id.equals(other_leaf),"Switching models cannot reuse equal local row IDs as old element authority");
    tree.close()!!; other.release()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void measurement_and_rollback(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(100)!!; model.hint_uniform_height(20)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; ulong revision=model.revision()!!;
    Counts counts=draw(&tree,model,handle,true)!!;
    check(counts.samples == 3 && counts.rows == 3 && model.revision()!! == revision+1 && model.item(0)!!.size.height == 10 &&
        model.item(1)!!.size.height == 20 && model.item(2)!!.size.height == 30 && model.summary()!!.measured == 3,
        "Shared builder measures visible variable rows in isolated layouts and publishes one model revision with frame");
    revision=model.revision()!!; el::ElementId retained=tree.hit(20,25)!!.id;
    (void)draw(&tree,model,handle,true,60,false,0,2)!!;
    check(model.revision()!! == revision && model.item(0)!!.size.height == 10 && tree.hit(20,25)!!.id.equals(retained),
        "Painted abort preserves measured cache, geometry and committed row identity");
    handle.scroll_to_top_of_item(50)!!; uint resources=app.live_resources;
    check(@fault_is(draw(&tree,model,handle,true,60,true,1,2),SAMPLE_FAILED) && model.revision()!! == revision && handle.info()!!.pending && app.live_resources == resources,
        "Sample failure drops temporary trees/candidate and preserves model and pending scroll");
    check(@fault_is(draw(&tree,model,handle,true,60,true,2,2),ROW_FAILED) && model.revision()!! == revision && handle.info()!!.pending,
        "Actual row failure cannot publish previously measured candidate values");
    (void)draw(&tree,model,handle,true,60,true,0,2)!!;
    check(model.revision()!! == revision+1 && model.item(50)!!.size.height == 60 && !handle.info()!!.pending && handle.top_item()!! == 50,
        "Successful retry publishes measured target geometry and consumes request together");
    el::VariableListOptions wide={.horizontal=el::ListWidth.UNCONSTRAINED};
    handle.scroll_to_top()!!; (void)draw(&tree,model,handle,true,60,true,0,1,80,wide)!!;
    check(handle.max_offset()!!.x == 120 && handle.variable_info()!!.content_width == 200,"Unconstrained rows use measured natural width for horizontal extent");
    handle.set_offset({35,0})!!; (void)draw(&tree,model,handle,true,60,true,0,1,80,wide)!!;
    check(handle.child_bounds(0)!!.x == -25 && handle.offset()!!.x == 35,"Horizontal variable row query agrees with retained two-axis offset");
    (void)draw(&tree,model,handle,true,60,true,0,1,100)!!;
    check(!handle.max_offset()!!.x && !handle.offset()!!.x && model.summary()!!.measured == 3,"Width/mode change invalidates offscreen measurements but retains hints");
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void admission_and_capacity(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(100)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app,el::LEGACY_TREE_LIMITS)!!;
    check(@fault_is(draw(&tree,model,handle),li::UNKNOWN_HEIGHT),"Cached-only builder rejects unknown dimensions; measured builder can discover them");
    model.reset_with_uniform_height(100,1)!!;
    check(@fault_is(draw(&tree,model,handle,false,100),el::CAPACITY) && !handle.info()!!.bound,"Excess visible materialization preserves unbound snapshot");
    model.reset_with_uniform_height(100,20)!!; (void)draw(&tree,model,handle,false,60,true,0,1,80,{.overdraw=21})!!;
    check(handle.variable_info()!!.first == 0 && handle.variable_info()!!.end == 5,"Pixel overdraw expands coarse rendered range beyond strict visibility");
    model.reset_with_uniform_height(4,0)!!; Counts counts=draw(&tree,model,handle)!!; uint[1] visible;
    check(!counts.rows && !handle.visible_items(visible[..])!! && !handle.max_offset()!!.y,"Known zero-height rows consume no wrapper or hit capacity");
    model.reset_with_uniform_height(3,10)!!;
    (void)draw(&tree,model,handle,false,100,true,0,1,80,{.sizing=el::ListSizing.INFER},true)!!;
    check(handle.bounds()!!.height == 30 && !handle.max_offset()!!.y,"Infer sizing contributes the full model height capped by available viewport");
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void large_coordinates_and_capture(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(4096)!!;
    li::Size[4096] sizes;
    for (uint i=0;i<4096;i++) sizes[i]={200,i < 4090 ? 2048 : 1.25f};
    model.cache_measurements(0,sizes[..])!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; handle.scroll_to_bottom()!!;
    Counts counts=draw(&tree,model,handle,false,3.25)!!;
    check(counts.rows == 3 && handle.offset()!!.y == 8376324.5f && handle.child_bounds(4095)!!.y == 21.75f && tree.hit(20,22.5)!!.action == (ui::Action)4096,
        "Large varying-height prefix is subtracted in double before nearby fractional row layout/hit geometry");
    li::State coarse=models.create(2)!!; li::Size[2] unresolved={{10,16777216},{10,1.25}}; coarse.cache_measurements(0,unresolved[..])!!;
    check(@fault_is(draw(&tree,coarse,handle,false,1000000),el::INVALID_ELEMENT) && handle.children_count()!! == 4096,
        "Float render precision admission rejects an otherwise valid double index without replacing committed scroll geometry");
    coarse.release()!!;
    // Duplicate capture rejects without stealing the first candidate's pin.
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.variable_list(frame.root()!!,el::box((el::Key)2,60),model,handle)!!;
        check(@fault_is(frame.variable_list(frame.root()!!,el::box((el::Key)3,10),model,handle),li::FRAME_BUSY),
            "One mutable measurement candidate per model rejects a duplicate frame capture");
        frame.layout()!!;
        frame.@variable_rows(list; uint index, el::Node row) { (void)index; (void)row; }!!;
        frame.prepaint()!!; frame.paint()!!;
        // Abort while the original owner still exists; the capture must unlock.
    }!!;
    model.reset_with_uniform_height(1000,1e20f)!!; handle.scroll_to_top_of_item(512)!!;
    tree.@frame({10,20,80,1e18f},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.variable_list(frame.root()!!,el::box((el::Key)2,1e18f),model,handle)!!; frame.layout()!!;
        frame.@variable_rows(list; uint index, el::Node row)
        { (void)frame.add(row,el::box((el::Key)7,2).width(el::px(10)).bg(ui::rgb(0x335577)).on_click((ui::Action)(index+1)))!!; }!!;
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    check(handle.child_bounds(512)!!.y == 20 && tree.hit(15,20.5)!!.action == (ui::Action)513,
        "Huge representable prefix subtraction precedes adding small viewport origin in layout as well as queries");
    model.reset_with_uniform_height(3,20)!!;
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.variable_list(frame.root()!!,el::box((el::Key)2,60),model,handle)!!;
        model.release()!!;
        check(@fault_is(models.close(),ownership::OWNERS_REMAIN),"Frame clone keeps model alive after caller's final owner releases");
        frame.layout()!!;
        frame.@variable_rows(list; uint index, el::Node row)
        { (void)frame.add(row,el::box((el::Key)7,20).bg(ui::rgb(0x335577)).on_click((ui::Action)(index+1)))!!; }!!;
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    models.close()!!;
    check(handle.children_count()!! == 3 && tree.hit(20,25)!!.action == (ui::Action)1,"Commit releases frame pin while copied geometry and scene stay usable");
    tree.close()!!; handle.release()!!; scrolls.close()!!;
}
fn void responsive_measurement(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(100)!!; model.hint_uniform_height(20)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!;
    for (uint pass=0;pass<2;pass++)
    {
        float width=pass ? 90 : 46;
        tree.@frame({10,20,width,60},el::box((el::Key)1,0).column(0,0); el::Frame source)
        {
            el::Node list=source.variable_list(source.root()!!,el::box((el::Key)2,60),model,handle)!!;
            source.layout()!!;
            source.@measured_variable_rows(list; el::Frame frame, uint index, el::Node row)
            {
                (void)index;
                el::Node wrap=frame.add(row,el::box((el::Key)7,0).height(el::content()).width(el::percent(1)).row(0,2).wrap(3))!!;
                for (uint i=0;i<4;i++) (void)frame.add(wrap,el::box((el::Key)(i+10),10).width(el::px(20)).bg(ui::rgb(0x225588)))!!;
            }!!;
            source.prepaint()!!; source.paint()!!; source.commit()!!;
        }!!;
        check(model.item(0)!!.size.height == (pass ? 10 : 23) && model.summary()!!.measured == (pass ? 6 : 3),
            "Width-responsive samples reconcile fresh coverage and invalidate offscreen measurement flags");
    }
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void? failed_rows(el::Frame frame, el::Node list)
{
    frame.@variable_rows(list; uint index, el::Node row) { (void)index; (void)row; return ROW_FAILED~; }!;
}
fn void failure_scopes_and_nested_scroll(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=create(&models,10)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle inner=scrolls.create()!!; el::ScrollHandle outer=scrolls.create()!!;
    el::Tree tree; tree.init(app,el::LEGACY_TREE_LIMITS)!!; (void)draw(&tree,model,inner)!!;
    ulong revision=model.revision()!!;
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.variable_list(frame.root()!!,el::box((el::Key)2,60),model,inner)!!; frame.layout()!!;
        check(@fault_is(failed_rows(frame,list),ROW_FAILED) && @fault_is(frame.prepaint(),el::WRONG_PHASE) &&
            @fault_is(failed_rows(frame,list),el::WRONG_PHASE),"Caught row failure cannot retry or publish a partial model/frame");
    }!!;
    check(model.revision()!! == revision && inner.children_count()!! == 10,"Caught failure abort preserves committed model and scroll snapshot");
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        for (uint i=0;i<62;i++) (void)frame.add(frame.root()!!,el::box((el::Key)(i+10),1))!!;
        check(@fault_is(frame.variable_list(frame.root()!!,el::box((el::Key)2,60),model,inner),el::CAPACITY),
            "Namespace wrapper admission can fail after capturing model without publishing it");
    }!!;
    model.remeasure()!!;
    gpui::App foreign_app; foreign_app.init()!!; li::Registry foreign_models; foreign_models.init(&foreign_app)!!;
    li::State foreign=create(&foreign_models,3)!!;
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        check(@fault_is(frame.variable_list(frame.root()!!,el::box((el::Key)2,60),foreign,inner),gpui::WRONG_APP),
            "A different App's model rejects before any capture or node is published");
    }!!;
    foreign.release()!!; foreign_models.close()!!; foreign_app.close()!!;
    for (uint pass=0;pass<2;pass++)
    {
        tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0).scroll_y().track_scroll(outer); el::Frame frame)
        {
            el::Node list=frame.variable_list(frame.root()!!,el::box((el::Key)2,80),model,inner)!!;
            frame.layout()!!;
            frame.@variable_rows(list; uint index, el::Node row)
            { (void)frame.add(row,el::box((el::Key)7,height_at(index)).bg(ui::rgb(0x225588)).on_click((ui::Action)(index+1)))!!; }!!;
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
        if (!pass)
        {
            el::ScrollResult2D moved=tree.scroll_by(20,25,{0,10000})!!;
            check(moved.consumed.y == 130 && moved.remaining.y == 9870 && inner.offset()!!.y == 110 && outer.offset()!!.y == 20,
                "Nested variable model consumes its full range then passes same-axis residual to outer viewport");
        }
    }
    check(inner.child_bounds(9)!!.y == 70 && tree.hit(20,55)!!.action == (ui::Action)9,
        "Rebuilt nested viewport publishes ancestor-shifted model bounds and clipped hit geometry");
    tree.close()!!; model.release()!!; inner.release()!!; outer.release()!!; scrolls.close()!!; models.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!; geometry_and_requests(&app); edits_and_identity(&app); measurement_and_rollback(&app); admission_and_capacity(&app);
    large_coordinates_and_capture(&app); responsive_measurement(&app); failure_scopes_and_nested_scroll(&app); app.close()!!;
    io::printn("Variable list V112 checks passed: cached/measured visible rows, full-model geometry/requests, stable splice anchors/identity, sizing/width and transactional model/frame rollback");
}

module custom_element_checks;
import gpui, ui, ui::elements, ui::custom, ui::layout, std::io, libc;
alias el=module ui::elements;
alias ly=module ui::layout;
alias custom=module ui::custom;
excuse { REQUEST_FAILED, MEASURE_FAILED, PREPAINT_FAILED, PAINT_FAILED }
enum Failure { NONE, REQUEST, MEASURE, PREPAINT, PAINT, INVALID_SIZE, INVALID_MEASURE }
struct Trace
{
    uint requests, measures, prepaints, paints;
    uint[32] drops;
    uint dropped;
    uint[16] order;
    uint ordered;
    el::CustomContext request_scope, measure_scope, prepaint_scope, paint_scope;
    el::Frame frame;
    bool reentrant_rejected, drop_scope_rejected;
}
struct Value { Trace* trace; uint tag; bool live; Failure failure; float width, height; }
struct LayoutState { Trace* trace; uint tag; bool live; }
struct PaintState { Trace* trace; uint tag; bool live; ui::Rect bounds; }
struct Plain { float width; }
struct Unit { bool ready; }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("CUSTOM ELEMENT V121 CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void Value.dispose(&self)
{
    if (!self.live) return;
    self.trace.drops[self.trace.dropped++]=self.tag*10+1;
    self.trace.drop_scope_rejected=@fault_is(self.trace.paint_scope.bounds(),el::STALE_CUSTOM_SCOPE);
    *self={};
}
fn void LayoutState.dispose(&self)
{
    if (!self.live) return;
    self.trace.drops[self.trace.dropped++]=self.tag*10+2; *self={};
}
fn void PaintState.dispose(&self)
{
    if (!self.live) return;
    self.trace.drops[self.trace.dropped++]=self.tag*10+3; *self={};
}
fn custom::Layout{Value,LayoutState,PaintState}? request(Value* value, el::CustomContext context)
{
    value.trace.requests++; value.trace.request_scope=context;
    check(@fault_is(context.bounds(),el::WRONG_PHASE),"Request scope has no premature geometry");
    value.trace.reentrant_rejected=@fault_is(value.trace.frame.layout(),el::WRONG_PHASE);
    if (value.failure == Failure.REQUEST) return REQUEST_FAILED~;
    return {.intrinsic={value.failure == Failure.INVALID_SIZE ? -1 : value.width,value.height},.state={value.trace,value.tag,true}};
}
fn ly::Size? measure(Value* value, LayoutState* layout, el::CustomContext context, ly::Measurement input)
{
    value.trace.measures++; value.trace.measure_scope=context;
    check(layout.live && layout.tag == value.tag,"Native measure receives admitted typed layout state");
    if (value.failure == Failure.MEASURE) return MEASURE_FAILED~;
    if (value.failure == Failure.INVALID_MEASURE) return {-1,value.height};
    return {input.known.width.known ? input.known.width.pixels : value.width,value.height};
}
fn PaintState? prepaint(Value* value, LayoutState* layout, el::CustomContext context)
{
    value.trace.prepaints++; value.trace.prepaint_scope=context;
    check(layout.live && context.id()!!.slot > 0,"Prepaint has typed layout state and candidate identity");
    check(@fault_is(value.trace.request_scope.is_measurement(),el::STALE_CUSTOM_SCOPE),"Prior callback scope stays expired during next callback");
    check(@fault_is(context.quad({0,0,1,1},ui::rgb(0xffffff)),el::WRONG_PHASE),"Prepaint cannot issue paint primitives");
    gpui::App* app=value.trace.frame.tree.app; uint thread=app.thread; app.thread++;
    bool wrong_thread=@fault_is(context.bounds(),gpui::WRONG_THREAD); app.thread=thread;
    check(wrong_thread,"Custom scope validates App thread before geometry access");
    if (value.failure == Failure.PREPAINT) return PREPAINT_FAILED~;
    return {value.trace,value.tag,true,context.bounds()!};
}
fn void? paint(Value* value, LayoutState* layout, PaintState* state, el::CustomContext context)
{
    value.trace.paints++; value.trace.paint_scope=context;
    check(layout.live && state.live && state.bounds.x == context.bounds()!.x,"Paint receives both owned phase states and final geometry");
    value.trace.order[value.trace.ordered++]=value.tag;
    context.quad({-5,-5,state.bounds.width+10,state.bounds.height+10},value.tag == 1 ? ui::rgb(0xff0000) : ui::rgb(0x00ff00))!;
    if (value.failure == Failure.PAINT) return PAINT_FAILED~;
    context.rounded({0,0,4,4},ui::rgb(0xffffff),1)!;
}
fn custom::Callbacks{Value,LayoutState,PaintState} callbacks(bool measured=false) =>
    {.request=&request,.prepaint=&prepaint,.paint=&paint,.measure=measured ? &measure : null};
fn custom::Layout{Plain,Unit,Unit}? plain_request(Plain* value, el::CustomContext context) => {{value.width,8},{true}};
fn Unit? plain_prepaint(Plain* value, Unit* layout, el::CustomContext context) => {layout.ready};
fn void? plain_paint(Plain* value, Unit* layout, Unit* state, el::CustomContext context)
{
    check(layout.ready && state.ready,"Value custom element carries plain phase state");
    context.quad({0,0,value.width,8},ui::rgb(0xffffff))!;
}
fn void plain_value(gpui::App* app)
{
    el::Tree tree; tree.init(app)!!; Plain value={8};
    tree.@frame({0,0,50,10},el::box((el::Key)1,0).column(0,0).align(el::Align.START); el::Frame frame)
    {
        (void)custom::add{Plain,Unit,Unit}(frame,frame.root()!!,el::box((el::Key)2,0).height(el::content()),value,{.request=&plain_request,.prepaint=&plain_prepaint,.paint=&plain_paint})!!;
        frame.finish()!!;
    }!!;
    check(value.width == 8 && tree.quads()!!.len == 1 && tree.quads()!![0].width == 8,"Plain value admission copies caller value without ownership hooks");
    tree.close()!!;
}
fn void lifecycle(gpui::App* app)
{
    el::Tree tree; tree.init(app)!!; Trace trace;
    Value first={&trace,1,true,Failure.NONE,30,12};
    Value second={&trace,2,true,Failure.NONE,20,10};
    tree.@frame({10,20,50,40},el::box((el::Key)1,0).column(0,2).align(el::Align.START); el::Frame frame)
    {
        trace.frame=frame;
        el::Node a=custom::adopt{Value,LayoutState,PaintState}(frame,frame.root()!!,el::box((el::Key)2,0).height(el::content()).clip().on_click((ui::Action)1),&first,callbacks(true))!!;
        el::Node b=custom::adopt{Value,LayoutState,PaintState}(frame,frame.root()!!,el::box((el::Key)3,0).height(el::content()).clip().on_click((ui::Action)2),&second,callbacks())!!;
        check(!first.live && !second.live,"Successful adoption clears each caller source");
        check(@fault_is(frame.add(a,el::box((el::Key)5,1)),el::INVALID_ELEMENT),"Initial custom contract is a leaf");
        frame.layout()!!;
        check(trace.requests == 2 && trace.measures > 0 && trace.reentrant_rejected,"One request per custom node and repeated native measurement use checked callback scopes");
        check(frame.bounds(a)!!.x == 10 && frame.bounds(a)!!.y == 20 && frame.bounds(a)!!.width == 30 && frame.bounds(a)!!.height == 12 && frame.bounds(b)!!.y == 34,
            "Typed custom intrinsic measurements participate in actual parent layout");
        frame.prepaint()!!;
        check(trace.prepaints == 2 && !trace.paints && !trace.dropped,"Prepaint owns separate state until paint and cleanup");
        frame.paint()!!;
        check(trace.paints == 2 && trace.order[0] == 1 && trace.order[1] == 2,"Custom paint follows declaration order");
        check(@fault_is(trace.paint_scope.bounds(),el::STALE_CUSTOM_SCOPE),"Copied scope rejects immediately after paint callback");
        frame.commit()!!;
        check(trace.dropped == 6 && trace.drops[0] == 23 && trace.drops[1] == 22 && trace.drops[2] == 21 &&
            trace.drops[3] == 13 && trace.drops[4] == 12 && trace.drops[5] == 11 && trace.drop_scope_rejected,
            "Commit releases reverse element order and prepaint/layout/element ownership once without reviving scope");
    }!!;
    check(trace.dropped == 6 && tree.quads()!!.len == 4 && tree.quads()!![0].x == 10 && tree.quads()!![0].y == 20 && tree.quads()!![0].width == 30 && tree.quads()!![0].height == 12 && tree.hit(11,21)!!.action == (ui::Action)1,
        "Scope cleanup cannot double drop; clipped custom paint and normal hit geometry publish together");
    check(@fault_is(trace.paint_scope.bounds(),el::STALE_FRAME),"Committed frame expires all custom context access");
    tree.close()!!;
}
fn void failures(gpui::App* app)
{
    el::Tree tree; tree.init(app)!!;
    tree.@frame({0,0,50,40},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,10).bg(ui::rgb(0x224466)).on_click((ui::Action)1))!!;
        frame.finish()!!;
    }!!;
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    for (uint i=1;i <= 6;i++)
    {
        Trace trace; Failure failure=(Failure)i; Value value={&trace,1,true,failure,20,12};
        tree.@frame({0,0,50,40},el::box((el::Key)1,0).column(0,0); el::Frame frame)
        {
            trace.frame=frame;
            (void)custom::adopt{Value,LayoutState,PaintState}(frame,frame.root()!!,el::box((el::Key)2,0).height(el::content()).clip(),&value,callbacks(failure == Failure.MEASURE || failure == Failure.INVALID_MEASURE))!!;
            fault expected=failure == Failure.REQUEST ? REQUEST_FAILED : failure == Failure.MEASURE ? MEASURE_FAILED :
                failure == Failure.PREPAINT ? PREPAINT_FAILED : failure == Failure.PAINT ? PAINT_FAILED : failure == Failure.INVALID_MEASURE ? el::INVALID_ELEMENT : ly::INVALID_MEASUREMENT;
            if (failure == Failure.REQUEST || failure == Failure.MEASURE || failure == Failure.INVALID_SIZE || failure == Failure.INVALID_MEASURE)
            { check(@fault_is(frame.layout(),expected),"Request/measure/invalid-result fault reaches caller"); }
            else
            {
                frame.layout()!!;
                if (failure == Failure.PREPAINT) { check(@fault_is(frame.prepaint(),expected),"Prepaint fault reaches caller"); }
                else { frame.prepaint()!!; check(@fault_is(frame.paint(),expected),"Paint fault reaches caller after staging primitive"); }
            }
            check(@fault_is(frame.commit(),el::CUSTOM_FAILED) && @fault_is(frame.layout(),el::CUSTOM_FAILED),"Custom callback failure poisons frame and blocks commit/retry");
        }!!;
        uint dropped=failure == Failure.REQUEST ? 1 : failure == Failure.PAINT ? 3 : 2;
        check(trace.dropped == dropped && trace.drops[trace.dropped-1] == 11,"Failure disposes only admitted states, once, in reverse order");
        check(tree.find(path[..])!!.equals(id) && tree.hit(1,1)!!.action == (ui::Action)1 && tree.quads()!!.len == 1 && tree.quads()!![0].b > 0,
            "Any custom phase failure preserves committed identity/input/paint");
    }
    tree.close()!!;
}
fn void admission_and_abort(gpui::App* app)
{
    el::Tree tree; tree.init(app)!!; Trace trace; Value source={&trace,1,true,Failure.NONE,10,12};
    tree.@frame({0,0,50,40},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        trace.frame=frame;
        (void)frame.add(frame.root()!!,el::box((el::Key)2,1))!!;
        check(@fault_is(custom::adopt{Value,LayoutState,PaintState}(frame,frame.root()!!,el::box((el::Key)2,0),&source,callbacks()),el::DUPLICATE_KEY) && source.live && !trace.dropped,
            "Failed node admission retains caller ownership without disposal");
        check(@fault_is(custom::adopt{Value,LayoutState,PaintState}(frame,frame.root()!!,el::box((el::Key)3,0).label("unsupported",1,ui::rgb(0xffffff)),&source,callbacks()),el::CUSTOM_INVALID) && source.live,
            "Unsupported builtin-content descriptor rejects before source transfer");
        (void)custom::adopt{Value,LayoutState,PaintState}(frame,frame.root()!!,el::box((el::Key)3,0),&source,callbacks())!!;
    }!!;
    check(!source.live && trace.dropped == 1 && !trace.requests,"Aborted unrequested custom element releases adopted payload");
    tree.close()!!;
}
fn void samples_and_decorations(gpui::App* app)
{
    el::Tree tree; tree.init(app)!!; Trace trace;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    uint samples=0; uint rows=0;
    tree.@frame({0,0,50,36},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.measured_uniform_list(frame.root()!!,el::box((el::Key)2,36),{20,0,0,false},handle,{.horizontal=el::UniformWidth.UNCONSTRAINED})!!;
        frame.layout()!!;
        frame.@measured_uniform_rows(list; el::Frame target, uint index, el::Node row)
        {
            trace.frame=target;
            if (target.tree != &tree) { samples++; } else { rows++; }
            Value value={&trace,index+1,true,Failure.NONE,30,12};
            (void)custom::adopt{Value,LayoutState,PaintState}(target,row,el::box((el::Key)7,0).height(el::content()).align_self(el::Align.START).clip(),&value,callbacks(true))!!;
        }!!;
        check(samples == 1 && rows == 3 && trace.requests == 4,"Custom request runs once per sample/visible node across natural and definite repeated solves");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    check(trace.prepaints == 3 && trace.paints == 3 && trace.dropped == 11,"Sample drops layout/element; actual rows drop both phase states and element");
    handle.scroll_to_top()!!; trace={};
    tree.@frame({0,0,50,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        trace.frame=frame; Value value={&trace,1,true,Failure.NONE,10,12};
        (void)custom::adopt{Value,LayoutState,PaintState}(frame,frame.root()!!,el::box((el::Key)3,0).height(el::content()).clip(),&value,callbacks())!!;
        el::Node list=frame.uniform_list(frame.root()!!,el::box((el::Key)2,20),{1,20,0,false},handle)!!;
        el::Node overlay=frame.uniform_decoration(list,(el::Key)90)!!;
        frame.layout()!!;
        frame.@uniform_rows(list; uint index, el::Node row) { (void)index; (void)row; }!!;
        frame.prepaint()!!;
        check(trace.requests == 1 && !trace.prepaints,"Custom prepaint waits for declared decoration final geometry");
        frame.@decorate_uniform(overlay; el::UniformDecoration context, el::Node root)
        {
            (void)context; Value decoration={&trace,2,true,Failure.NONE,10,12};
            (void)custom::adopt{Value,LayoutState,PaintState}(frame,root,el::box((el::Key)7,0).height(el::content()).clip(),&decoration,callbacks())!!;
        }!!;
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    check(trace.requests == 2 && trace.prepaints == 2 && trace.paints == 2 && trace.dropped == 6,"Incremental decoration relayout retains request state and prepaints final custom nodes once");
    trace={};
    tree.@frame({0,0,50,10},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        trace.frame=frame; Value value={&trace,1,true,Failure.NONE,10,12};
        (void)custom::adopt{Value,LayoutState,PaintState}(frame,frame.root()!!,el::box((el::Key)2,12).width(el::px(10)).absolute().top(el::px(50)).clip(),&value,callbacks())!!;
        frame.finish()!!;
    }!!;
    check(trace.requests == 1 && trace.prepaints == 1 && !trace.paints && trace.dropped == 3,"Fully clipped custom leaf skips paint and still releases both phase states");
    tree.close()!!; handle.release()!!; scrolls.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    lifecycle(&app); failures(&app); admission_and_abort(&app); samples_and_decorations(&app); plain_value(&app);
    app.close()!!;
    io::printn("Custom element V121 checks passed: typed phase states, native measurement, scoped clipped painting, checked context expiry/reentrancy, explicit adoption and reverse fault/commit cleanup");
}

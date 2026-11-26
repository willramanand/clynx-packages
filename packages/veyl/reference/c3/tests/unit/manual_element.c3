module manual_element_checks;
import gpui,ui @public,ui::dynamic @public,ui::custom,ui::elements @public,ui::layout;
import ownership,gpu,std::io,libc,std::math,std::core::mem::allocators;
alias dynamic=module ui::dynamic;
alias el=module ui::elements;
alias ly=module ui::layout;
alias alloc=module std::core::mem::allocators;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("MANUAL ELEMENT V211 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) { if (err!=expected) io::eprintfn("Manual fault got %s expected %s",err,expected); return err==expected; } return false; }
excuse { REQUEST_FAILED,MEASURE_FAILED,PREPAINT_FAILED,PAINT_FAILED }
enum Failure { NONE,REQUEST,MEASURE,PREPAINT,PAINT }
struct Trace
{
    uint requests,measures,prepaints,paints,value_drops,layout_drops,paint_drops;
    dynamic::ManualElement owner; el::CustomContext expired;
    ui::Rect observed; float scale; bool guard; uint[3] drops; uint drop_count;
}
struct Value { Trace* trace; Failure failure; }
fn void Value.dispose(&self) { if (self.trace) { self.trace.value_drops++; self.trace.drops[self.trace.drop_count++]=1; *self={}; } }
struct LayoutState { Trace* trace; }
fn void LayoutState.dispose(&self) { if (self.trace) { self.trace.layout_drops++; self.trace.drops[self.trace.drop_count++]=2; *self={}; } }
struct PaintState { Trace* trace; }
fn void PaintState.dispose(&self) { if (self.trace) { self.trace.paint_drops++; self.trace.drops[self.trace.drop_count++]=3; *self={}; } }
alias CustomLayout=custom::Layout{Value,LayoutState,PaintState};
alias CustomCallbacks=custom::Callbacks{Value,LayoutState,PaintState};
fn CustomLayout? request(Value* value,el::CustomContext context)
{
    value.trace.requests++;
    dynamic::ManualElement alias_owner=value.trace.owner;
    value.trace.guard=value.trace.owner.info()!.busy && @fault_is(alias_owner.release(),dynamic::ELEMENT_BUSY);
    if (value.failure==Failure.REQUEST) return REQUEST_FAILED~;
    return {{40,20},{value.trace}};
}
fn ly::Size? measure(Value* value,LayoutState* state,el::CustomContext context,ly::Measurement input)
{
    value.trace.measures++;
    if (value.failure==Failure.MEASURE) return MEASURE_FAILED~;
    float width=input.known.width.known ? input.known.width.pixels :
        (input.available.width.kind==ly::SpaceKind.MIN_CONTENT ? 10.0f :
        (input.available.width.kind==ly::SpaceKind.DEFINITE ? math::min(80.0f,math::max(0.0f,input.available.width.pixels)) : 80.0f));
    return {width,20};
}
fn PaintState? prepaint(Value* value,LayoutState* state,el::CustomContext context)
{
    value.trace.prepaints++; value.trace.observed=context.bounds()!; value.trace.scale=context.scale()!; value.trace.expired=context;
    if (value.failure==Failure.PREPAINT) return PREPAINT_FAILED~;
    return {value.trace};
}
fn void? paint(Value* value,LayoutState* state,PaintState* prepared,el::CustomContext context)
{
    value.trace.paints++;
    context.quad({2,3,10,8},{0,1,0,1})!;
    if (value.failure==Failure.PAINT) return PAINT_FAILED~;
}
fn CustomCallbacks callbacks() => {&request,&prepaint,&paint,&measure};
fn dynamic::AnyElement? element(dynamic::Registry* registry,Trace* trace,Failure failure=Failure.NONE)
{
    Value value={trace,failure};
    return custom::prepare{Value,LayoutState,PaintState}(registry,
        el::box((el::Key)2,0).width(el::content()).height(el::content()).bg({1,0,0,1}).on_click((ui::Action)7),&value,callbacks());
}
fn ly::SpaceSize spaces(ly::AvailableSpace width) => {width,ly::max_content()};
fn ulong hash(gpu::Quad[] quads)
{
    ulong result=0;
    foreach (i,quad : quads) result+=(ulong)(quad.x*16+quad.y*16+quad.width*16+quad.height*16+quad.r*255+quad.g*65535)*((ulong)i+1);
    return result;
}
fn void phases(gpui::App* app,dynamic::Registry* registry) @noinline
{
    Trace trace;
    dynamic::AnyElement source=element(registry,&trace)!!; dynamic::AnyElement alias_source=source;
    dynamic::ManualElement manual=source.into_manual({.viewport={0,0,100,80},.scale=1.5f})!!;
    trace.owner=manual;
    check(!source.registry && @fault_is(alias_source.info(),ownership::STALE_HANDLE),"Successful manual adoption clears caller and invalidates old source aliases through a fresh explicit lease");
    check(@fault_is(manual.quads(),dynamic::MANUAL_NOT_COMMITTED) && @fault_is(manual.paint(),el::WRONG_PHASE),"Manual output and paint reject before their publication/phase prerequisites");
    dynamic::ManualLayoutId id=manual.request_layout()!!;
    check(trace.requests==1 && trace.guard && manual.info()!!.phase==dynamic::ManualPhase.REQUESTED && @fault_is(manual.request_layout(),el::WRONG_PHASE),"Request runs once and rejects reentrant source-owner release or duplicate request");
    ly::SpaceSize bad=spaces(ly::definite(bitcast(0x7fc00000U,float)));
    check(@fault_is(manual.layout_as_root(bad),ly::INVALID_CONSTRAINT) && !trace.measures && manual.info()!!.phase==dynamic::ManualPhase.REQUESTED,"Invalid available-space input preserves the requested phase before native layout work");
    ly::Size maximum=manual.layout_as_root(spaces(ly::max_content()))!!;
    uint measurements=trace.measures;
    check(maximum.width==80 && maximum.height==20 && measurements>0 && trace.requests==1,"Actual measured root honors max-content space without forcing the viewport dimensions");
    ly::Size same=manual.layout_as_root(spaces(ly::max_content()))!!;
    check(same.width==80 && trace.measures==measurements && manual.info()!!.computations==1,"Repeated identical constraints reuse the requested/layout state without new measurement");
    ly::Size minimum=manual.layout_as_root(spaces(ly::min_content()))!!;
    check(minimum.width==10 && minimum.height==20 && trace.requests==1,"Changed min-content constraints recompute layout and preserve the original request payload");
    ly::Size fixed=manual.layout_as_root(spaces(ly::definite(25)))!!;
    check(fixed.width==25 && fixed.height==20 && manual.info()!!.computations==3,"Definite available width participates in the real native measured root");
    check(@fault_is(manual.prepaint_at({bitcast(0x7fc00000U,float),0}),dynamic::INVALID_MANUAL_OPTIONS) && manual.info()!!.phase==dynamic::ManualPhase.LAYOUT,"Invalid absolute offset preserves a retryable computed layout");
    dynamic::AnyElement retained=registry.element(el::box((el::Key)9,1))!!;
    check(@fault_is(manual.replace(&retained),el::WRONG_PHASE) && retained.registry==registry,"Replacement is refused during an active phase without consuming the new owner"); retained.release()!!;
    manual.prepaint_at({12.5f,8.25f})!!;
    check(trace.prepaints==1 && trace.observed.x==12.5f && trace.observed.y==8.25f && trace.observed.width==25 && trace.scale==1.5f,"Manual absolute prepaint origin and density reach the actual typed custom callback");
    check(manual.layout_bounds(id)!!.x==12.5f && @fault_is(manual.layout_as_root(spaces(ly::max_content())),el::WRONG_PHASE) && @fault_is(manual.prepaint_at({0,0}),el::WRONG_PHASE),"Layout IDs identify the current root and phase rules prevent layout/repeated prepaint after offset application");
    manual.paint()!!;
    check(trace.paints==1 && @fault_is(manual.paint(),el::WRONG_PHASE) && @fault_is(manual.quads(),dynamic::MANUAL_NOT_COMMITTED),"Manual paint runs once and stays staged until explicit commit");
    manual.commit()!!;
    gpu::Quad[] quads=manual.quads()!!;
    check(quads.len==2 && quads[0].x==18.75f && quads[0].y==12.375f && quads[0].width==37.5f && quads[1].x==21.75f && quads[1].y==16.875f,"Committed root and custom primitives receive the chosen offset and device scale exactly once");
    check(manual.hit(15,12)!!.action==(ui::Action)7 && manual.committed_bounds()!!.x==12.5f,"Manual committed hit queries remain logical while exported quads are physical");
    check(trace.value_drops==1 && trace.layout_drops==1 && trace.paint_drops==1 && trace.drops[0]==3 && trace.drops[1]==2 && trace.drops[2]==1,"Commit releases typed paint/layout/source states once in reverse phase order");
    check(@fault_is(trace.expired.bounds(),el::STALE_FRAME) && @fault_is(registry.close(),ownership::OWNERS_REMAIN) && @fault_is(app.close(),ownership::OWNERS_REMAIN),"Expired callback context and live manual owner retain checked parent lifecycle boundaries");
    dynamic::ManualElement alias_owner=manual; dynamic::ManualElement moved=manual.take();
    check(!manual.registry,"Explicit take clears the source handle without an implicit copy hook"); moved.release()!!;
    check(@fault_is(alias_owner.info(),ownership::STALE_HANDLE),"Releasing one copied manual lease invalidates its aliases");
}
fn void replacement(gpui::App* app,dynamic::Registry* registry) @noinline
{
    dynamic::AnyElement initial=registry.element(el::box((el::Key)2,20).width(el::px(30)).bg({1,0,0,1}).on_click((ui::Action)3))!!;
    dynamic::ManualElement manual=initial.into_manual({.viewport={0,0,100,80}})!!;
    (void)manual.draw({10,10},spaces(ly::max_content()))!!;
    ulong original=hash(manual.quads()!!); dynamic::ManualLayoutId old=manual.info()!!.layout;
    Trace[4] traces;
    fault[4] errors={REQUEST_FAILED,MEASURE_FAILED,PREPAINT_FAILED,PAINT_FAILED};
    for (uint i=0;i<4;i++)
    {
        dynamic::AnyElement next=element(registry,&traces[i],bitcast(i+1,Failure))!!;
        manual.replace(&next)!!; traces[i].owner=manual;
        check(!next.registry && @fault_is(manual.layout_bounds(old),dynamic::STALE_MANUAL_LAYOUT),"Replacement transfers only on success and invalidates the previous cycle's copied layout ID");
        check(@fault_is(manual.draw({20,20},spaces(ly::max_content())),errors[i]) && manual.info()!!.phase==dynamic::ManualPhase.FAILED && manual.info()!!.error==errors[i],"Each request/measure/prepaint/paint callback fault terminates the staged cycle with its exact error");
        check(hash(manual.quads()!!)==original && manual.committed_bounds()!!.x==10 && manual.hit(15,15)!!.action==(ui::Action)3,"Failed manual replacement preserves the prior committed paint, logical bounds and hits");
        check(traces[i].value_drops==1 && traces[i].layout_drops==(i ? 1 : 0) && traces[i].paint_drops==(i==3 ? 1 : 0),"Each failed manual phase drops exactly the resources it successfully created");
    }
    dynamic::AnyElement next=registry.element(el::box((el::Key)2,12).width(el::px(18)).bg({0,0,1,1}).on_click((ui::Action)8))!!;
    manual.replace(&next)!!; manual.configure({.viewport={0,0,100,80},.scale=2})!!;
    manual.prepaint_as_root({30,25},spaces(ly::max_content()))!!; manual.paint()!!; manual.commit()!!;
    check(manual.quads()!!.len==1 && manual.quads()!![0].b==1 && manual.quads()!![0].x==60 && manual.hit(35,28)!!.action==(ui::Action)8,"A fresh replacement succeeds after faults and publishes its new root/offset/density/hits together");
    manual.release()!!;
}
fn void shadow_ownership(gpui::App* app) @noinline
{
    alloc::TrackingAllocator tracker; tracker.init(mem); defer tracker.free();
    mem::@scoped(&tracker)
    {
        dynamic::Registry registry; registry.init(app)!!;
        ui::BoxShadow[1] shadows={ui::box_shadow(0,0,ui::rgb(0),2)!!};
        dynamic::AnyElement[64] elements;
        elements[0]=registry.element(el::box((el::Key)2,20).width(el::px(30)).bg({1,0,0,1}).shadows(shadows[..]))!!;
        shadows[0].blur_radius=9;
        check(dynamic::access(elements[0])!!.description.value.shadow_styles[0].blur_radius==2,"Owned descriptor copies the caller's shadow values instead of retaining its borrowed slice");
        for (uint i=1;i<64;i++) elements[i]=registry.element(el::box((el::Key)(i+2),1))!!;
        sz before=tracker.allocated();
        check(@fault_is(registry.element(el::box((el::Key)99,20).shadows(shadows[..])),ownership::CAPACITY) && tracker.allocated()==before,"Failed descriptor registration frees its copied shadow allocation and description exactly once");
        dynamic::AnyElement alias_source=elements[0];
        check(@fault_is(elements[0].into_manual({.viewport={0,0,100,80}}),ownership::CAPACITY) && tracker.allocated()==before && elements[0].info()!!.state==dynamic::ElementState.PREPARED && alias_source.info()!!.state==dynamic::ElementState.PREPARED,"Failed manual registration frees private root/descriptor allocations and preserves caller/alias ownership");
        for (uint i=1;i<64;i++) elements[i].release()!!;
        dynamic::ManualElement manual=elements[0].into_manual({.viewport={0,0,100,80}})!!;
        (void)manual.draw({20,20},spaces(ly::max_content()))!!;
        bool found=false;
        foreach (quad : manual.quads()!!) if (quad.image_mode==3 && quad.width==42 && quad.height==32) found=true;
        check(found,"Delayed manual drawing uses the original2px blur footprint after caller mutation to9px");
        manual.release()!!; registry.close()!!;
        check(tracker.allocated()==0,"Manual/descriptor success and failed admission leave no tracked C3 allocations after cleanup");
    };
}
fn void guards(gpui::App* app,dynamic::Registry* registry) @noinline
{
    dynamic::AnyElement source=registry.element(el::box((el::Key)2,20))!!;
    check(@fault_is(source.into_manual({.viewport={0,0,100,80},.scale=-1}),dynamic::INVALID_MANUAL_OPTIONS) && source.info()!!.state==dynamic::ElementState.PREPARED,"Invalid manual options preserve caller ownership before creating a private root");
    dynamic::ManualElement manual=source.into_manual({.viewport={0,0,100,80}})!!;
    uint thread=app.thread; app.thread++;
    check(@fault_is(manual.info(),gpui::WRONG_THREAD),"Optimized manual access validates the owning App thread"); app.thread=thread;
    dynamic::ManualElement moved=manual; moved.registry=mem::new(dynamic::Registry); defer mem::free(moved.registry);
    check(@fault_is(moved.info(),dynamic::REGISTRY_CLOSED),"Foreign empty registry cannot authorize a copied manual lease");
    check(@fault_is(app.close(),ownership::OWNERS_REMAIN),"Pending manual source/private root keep App ownership checked");
    manual.release()!!;
}
fn void run() @noinline
{
    gpui::App* app=mem::new(gpui::App); defer mem::free(app); app.init()!!;
    dynamic::Registry registry; registry.init(app)!!;
    phases(app,&registry); replacement(app,&registry); guards(app,&registry); shadow_ownership(app);
    registry.close()!!; app.close()!!;
    io::printn("Manual AnyElement V211 passed: real min/max/definite root layout and same-space cache, absolute prepaint/device draw/hits, phase/lease guards, replacement rollback and tracked shadow/source/phase cleanup; no windows");
}

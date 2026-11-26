// V184: real worker forwarding from checked common context origins.
module context_background_checks;
import gpui @public, gpui::app_context_background @public, gpui::background @public, gpui::tasks @public;
import gpui::entity @public, gpui::globals @public, ui, ui::elements, ui::view, ui::views, ui::windows @public;
import platform, platform::wake @public, std::thread, std::atomic, std::io, libc;
alias common=module gpui::app_context_background;
alias entity=module gpui::entity;
alias globals=module gpui::globals;
alias windows=module ui::windows;
alias el=module ui::elements;
struct Model { uint value; }
struct Shared { wake::Signal entered,proceed; gpui::BackgroundWaker waker; uint calls,thread; gpui::BackgroundPriority priority; bool gated; }
struct Input { uint value; Shared* shared; }
struct OwnedInput { uint value; Shared* shared; }
struct OwnedResult { uint value; }
alias Context=background::Context{Input,uint};
alias OwnedContext=background::Context{OwnedInput,OwnedResult};
alias Task=tasks::Task{uint};
alias OwnedTask=tasks::Task{OwnedResult};
alias Store=entity::Store{Model};
alias Entity=entity::Entity{Model};
alias ModelContext=entity::Context{Model};
alias Construction=entity::Construction{Model};
alias GlobalContext=globals::Context{Model};
uint evaluations,main_thread,input_drops,output_drops;
excuse { EXPECTED_FAULT }
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("COMMON BACKGROUND V184 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn gpui::App* counted(gpui::App* origin) { evaluations++; return origin; }
fn ModelContext counted_model(ModelContext origin) { evaluations++; return origin; }
fn Construction counted_construction(Construction origin) { evaluations++; return origin; }
fn GlobalContext counted_global(GlobalContext origin) { evaluations++; return origin; }
fn windows::Context counted_window(windows::Context origin) { evaluations++; return origin; }
fn windows::VisualOrigin counted_visual(windows::VisualOrigin origin) { evaluations++; return origin; }
fn void Shared.open(&self) { *self={}; self.entered=wake::open()!!; self.proceed=wake::open()!!; }
fn void Shared.close(&self) { self.entered.close(); self.proceed.close(); }
fn void OwnedInput.dispose(&self)
{ if (self.value) { check(platform::thread_id()==main_thread,"Transferred input disposal stays on App thread"); input_drops++; } *self={}; }
fn void OwnedResult.dispose(&self)
{ if (self.value) { check(platform::thread_id()==main_thread,"Transferred result disposal stays on App thread"); output_drops++; } *self={}; }
fn void? compute(Context context)
{
    Input input=context.read()!;
    if (input.shared)
    {
        input.shared.thread=platform::thread_id(); input.shared.priority=context.priority()!;
        (void)atomic::fetch_add(&input.shared.calls,(uint)1); input.shared.entered.set()!;
    }
    context.complete(input.value*2)!;
}
fn gpui::TaskPoll? poll(Context context)
{
    Input input=context.read()!;
    if (!atomic::fetch_add(&input.shared.calls,(uint)1))
    {
        input.shared.thread=platform::thread_id(); input.shared.priority=context.priority()!;
        input.shared.waker=context.waker()!; input.shared.entered.set()!;
        return gpui::TaskPoll.PENDING;
    }
    context.complete(input.value+3)!; return gpui::TaskPoll.READY;
}
fn void? own(OwnedContext context)
{
    OwnedInput* input=background::access{OwnedInput,OwnedResult}(context)!.input;
    if (input.shared)
    {
        input.shared.entered.set()!;
        if (input.shared.gated) check(input.shared.proceed.wait(5000)!,"Cancelled callback is released within bound");
    }
    OwnedResult output={input.value+1}; context.complete_adopt(&output)!;
}
fn void? own_fault(OwnedContext context)
{ OwnedResult result={11}; context.complete_adopt(&result)!; return EXPECTED_FAULT~; }
fn gpui::TaskPoll? owned_poll(OwnedContext context)
{
    OwnedInput* input=background::access{OwnedInput,OwnedResult}(context)!.input;
    if (!atomic::fetch_add(&input.shared.calls,(uint)1))
    {
        input.shared.waker=context.waker()!; input.shared.entered.set()!;
        return gpui::TaskPoll.PENDING;
    }
    OwnedResult result={input.value+2}; context.complete_adopt(&result)!; return gpui::TaskPoll.READY;
}
macro void @finish(gpui::App* app,task)
{
    for (uint i=0;i<16 && !task.is_finished()!!;i++)
    { check(app.wait_background(5000)!!,"Worker completion signals App within bound"); app.flush()!!; }
    check(task.is_finished()!!,"Real worker result reaches typed Task");
}
fn void? render_model(ModelContext context,el::ComposeContext builder) { }
fn void origins()
{
    gpui::App* app=mem::new(gpui::App); app.init()!!; Store store; store.init(app)!!;
    Entity model=store.new({1})!!; globals::set{Model}(app,{2})!!;
    view::View{Model} root=view::clone_entity{Model}(app,model,&render_model)!!;
    views::Registry erased; erased.init(app)!!; windows::Registry* registry=mem::new(windows::Registry); registry.init(app)!!;
    views::AnyView prepared=view::erase_clone{Model}(&erased,root)!!; windows::AnyWindowHandle handle=registry.create(&prepared)!!;
    windows::VisualOrigin visual=windows::visual_origin(app,handle)!!;
    Shared[5] shared; foreach (&value : shared) value.open(); Task[5] jobs;
    evaluations=0; ModelContext saved; GlobalContext global; Construction construction; windows::Context window;
    jobs[0]=common::spawn{Input,uint}(counted(app),{4,&shared[0]},&compute,gpui::BackgroundPriority.HIGH)!!;
    model.@read(app; ModelContext origin)
    { saved=origin; Input input={5,&shared[1]}; jobs[1]=common::adopt{Input,uint}(counted_model(origin),&input,&compute)!!; check(!input.value,"Entity-origin adoption clears accepted input"); }!!;
    globals::@read{Model}(app; GlobalContext origin)
    { global=origin; jobs[2]=common::spawn{Input,uint}(counted_global(origin),{6,&shared[2]},&compute)!!; }!!;
    entity::Reservation{Model} reserved=store.reserve()!!; Model source={9};
    Entity built=reserved.@construct(&source; Construction origin)
    { construction=origin; jobs[3]=common::spawn{Input,uint}(counted_construction(origin),{7,&shared[3]},&compute)!!; }!!;
    handle.@update(app; windows::Context origin)
    { window=origin; jobs[4]=common::spawn{Input,uint}(counted_window(origin),{8,&shared[4]},&compute,gpui::BackgroundPriority.LOW)!!; }!!;
    check(evaluations==5,"Every checked background origin expression evaluates exactly once");
    for (uint i=0;i<5;i++)
    {
        check(shared[i].entered.wait(5000)!! && shared[i].thread!=main_thread,"Forwarded callback executes on real worker before foreground flush");
        @finish(app,jobs[i]); check(jobs[i].take_result()!!==(i+4)*2 && shared[i].calls==1,"Typed worker result preserves per-job input"); jobs[i].release()!!;
    }
    check(shared[0].priority==gpui::BackgroundPriority.HIGH && shared[4].priority==gpui::BackgroundPriority.LOW,"Facade preserves explicit background priority");
    Input rejected={.value=19}; uint effects=app.effect_count;
    check(@fault_is(common::adopt{Input,uint}(saved,&rejected,&compute),gpui::STALE_CONTEXT) &&
        @fault_is(common::adopt{Input,uint}(global,&rejected,&compute),gpui::STALE_GLOBAL) &&
        @fault_is(common::adopt{Input,uint}(construction,&rejected,&compute),gpui::STALE_CONTEXT) &&
        @fault_is(common::adopt{Input,uint}(window,&rejected,&compute),windows::STALE_WINDOW_SCOPE) && rejected.value==19 && app.effect_count==effects,
        "Expired origins reject before worker/task admission or input transfer");
    uint thread=app.thread; app.thread++;
    check(@fault_is(common::adopt{Input,uint}(counted(app),&rejected,&compute),gpui::WRONG_THREAD) && rejected.value==19,"Origin thread check precedes adoption"); app.thread=thread;
    app.global_mutating=true;
    check(@fault_is(common::adopt{Input,uint}(app,&rejected,&compute),gpui::GLOBAL_BUSY) && rejected.value==19,
        "Global payload mutation transaction retains engine admission guard"); app.global_mutating=false;
    app.flush()!!;
    handle.remove()!!; registry.close()!!; mem::free(registry);
    check(@fault_is(visual.window_handle(),windows::STALE_WINDOW),"Associated window registration is closed");
    Task after=common::spawn{Input,uint}(counted_visual(visual),{.value=23},&compute)!!;
    @finish(app,after); check(after.take_result()!!==46 && evaluations==7,"Closed associated window does not prevent App-only background admission"); after.release()!!;
    foreach (&value : shared) value.close(); root.release()!!; erased.close()!!; built.release()!!; model.release()!!;
    store.close()!!; app.close()!!;
    check(@fault_is(common::adopt{Input,uint}(app,&rejected,&compute),gpui::APP_CLOSED) && rejected.value==19,"Closed App rejects before background source transfer"); mem::free(app);
}
fn void futures_and_ownership()
{
    gpui::App* app=mem::new(gpui::App); app.init()!!; Shared shared; shared.open();
    Input input={31,&shared}; Task task=common::adopt_future{Input,uint}(app,&input,&poll,gpui::BackgroundPriority.HIGH)!!;
    check(!input.value && shared.entered.wait(5000)!! && shared.thread!=main_thread,"Owned future is polled on real worker before App pump");
    check(shared.waker.wake()!!,"Forwarded future retains working background waker"); @finish(app,task);
    check(task.take_result()!!==34 && shared.calls==2 && shared.priority==gpui::BackgroundPriority.HIGH,"Future resumes through worker and preserves typed result and priority"); task.release()!!; shared.close(); shared.open();
    task=common::spawn_future{Input,uint}(app,{9,&shared},&poll)!!;
    check(shared.entered.wait(5000)!! && shared.waker.wake()!!,"Copy-safe future uses same worker wake path"); @finish(app,task);
    check(task.take_result()!!==12,"Copy-safe future preserves input"); task.release()!!; shared.close();
    input_drops=output_drops=0; OwnedInput owned={.value=40};
    OwnedTask result=common::adopt{OwnedInput,OwnedResult}(app,&owned,&own)!!;
    check(!owned.value,"Successful facade admission clears disposable input"); @finish(app,result);
    check(input_drops==1 && !output_drops,"Task delivery disposes transferred input and retains output");
    OwnedResult output=result.take_result()!!; check(output.value==41,"Disposable result ownership reaches caller"); result.release()!!; output.dispose();
    owned={.value=5}; result=common::adopt{OwnedInput,OwnedResult}(app,&owned,&own_fault)!!; @finish(app,result);
    check(result.status()!!.error==EXPECTED_FAULT && input_drops==2 && output_drops==2,"Worker fault retains task error and disposes both staged owners once"); result.release()!!;
    shared.open(); owned={50,&shared};
    result=common::adopt_future{OwnedInput,OwnedResult}(app,&owned,&owned_poll)!!;
    check(shared.entered.wait(5000)!! && shared.waker.wake()!!,"Disposable future accepts ownership and resumes"); @finish(app,result);
    output=result.take_result()!!; check(output.value==52 && input_drops==3,"Disposable future delivers owned result"); result.release()!!; output.dispose(); shared.close();
    shared.open(); shared.gated=true; owned={60,&shared};
    result=common::adopt{OwnedInput,OwnedResult}(app,&owned,&own)!!; check(shared.entered.wait(5000)!!,"Running callback admitted before cancellation");
    result.cancel()!!; result.release()!!; app.flush()!!;
    check(input_drops==3 && output_drops==3,"Cancellation does not dispose storage still used by worker");
    shared.proceed.set()!!; check(app.wait_background(5000)!!,"Cancelled callback completion remains collectable"); app.flush()!!;
    check(input_drops==4 && output_drops==4,"Late cancelled callback disposes both transferred owners exactly once"); shared.close();
    shared.open(); owned={70,&shared}; result=common::adopt_future{OwnedInput,OwnedResult}(app,&owned,&owned_poll)!!;
    check(shared.entered.wait(5000)!!,"Pending owned future enters worker");
    result.cancel()!!; result.release()!!; app.shutdown_background()!!; app.flush()!!;
    check(input_drops==5 && output_drops==4 && !shared.waker.wake()!!,"Pending cancellation cleans transferred input and retires background waker"); shared.close();
    app.close()!!; mem::free(app);
}
fn void admission()
{
    gpui::App* app=mem::new(gpui::App); app.init()!!; OwnedInput source={.value=91}; uint before=input_drops;
    gpui::BackgroundPriority invalid_priority; *((uint*)&invalid_priority)=99;
    check(@fault_is(common::adopt{OwnedInput,OwnedResult}(app,&source,null),gpui::INVALID_CALLBACK) &&
        @fault_is(common::adopt_future{OwnedInput,OwnedResult}(app,&source,null),gpui::INVALID_CALLBACK) &&
        @fault_is(common::adopt{OwnedInput,OwnedResult}(app,null,&own),gpui::INVALID_ENTITY_STATE) &&
        @fault_is(common::adopt{OwnedInput,OwnedResult}(app,&source,&own,invalid_priority),gpui::INVALID_BACKGROUND_PRIORITY) &&
        source.value==91 && input_drops==before && !app.effect_count,"Invalid callbacks/source/priority retain caller input and publish no task");
    Task[gpui::LIMIT] occupied; foreach (i,&task : occupied) *task=tasks::ready{uint}(app,(uint)i)!!;
    check(@fault_is(common::adopt{OwnedInput,OwnedResult}(app,&source,&own),gpui::CAPACITY) &&
        @fault_is(common::adopt_future{OwnedInput,OwnedResult}(app,&source,&owned_poll),gpui::CAPACITY) && source.value==91 && input_drops==before,
        "Full typed task registry preserves disposable input for callback and future admission");
    occupied[0].release()!!;
    OwnedTask retry=common::adopt{OwnedInput,OwnedResult}(app,&source,&own)!!;
    check(!source.value,"Freed task capacity permits ownership-transfer retry"); @finish(app,retry);
    OwnedResult output=retry.take_result()!!; check(output.value==92 && input_drops==before+1,"Retry retains original input and typed result"); output.dispose(); retry.release()!!;
    for (uint i=1;i<gpui::LIMIT;i++) occupied[i].release()!!;
    check(!app.tasks.live_leases,"All facade and supporting task leases are explicitly released");
    app.close()!!; mem::free(app);
}
fn void run()
{
    main_thread=platform::thread_id(); origins(); futures_and_ownership(); admission();
    io::printn("Common background V184 passed: five origins, real callback/future workers, typed results, priority/wake/cancel/ownership/admission retry");
}

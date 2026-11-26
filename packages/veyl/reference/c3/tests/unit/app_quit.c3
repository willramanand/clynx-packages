module app_quit_checks;
import gpui @public,gpui::app_quit,gpui::app_quit_values,gpui::future,gpui::tasks,gpui::background,gpui::entity;
import platform::application,platform::application::callbacks,platform::application::callback_values,std::io,std::thread,std::time,std::time::clock,libc;
alias Task=tasks::Task{uint};
excuse { EXPECTED_FAILURE }
fn void check(bool value,String message)
{if(!value){io::eprintfn("APP QUIT CHECK FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch error=#expression)return error==expected;return false;}
struct Trace
{
    uint calls,drops,done,polls,platform_quits;
    Task task,other;
    tasks::Task{bool} flag;
    gpui::QuitSubscription next;
    gpui::QuitContext escaped;
    app_quit_values::View{Trace*} view;
}
struct Owned { Trace* trace; }
fn void Owned.dispose(&self){if(self.trace)self.trace.drops++;*self={};}
fn Owned? Owned.clone(&self)=>*self;
struct PollState { Trace* trace; uint step; bool forever,fail; }
fn void PollState.dispose(&self){if(self.trace)self.trace.drops++;*self={};}
fn gpui::TaskPoll? poll(future::Context{PollState,uint} context)
{
    PollState state=context.clone_owned()!; // Explicit clone below carries no extra ownership.
    state.trace.polls++;
    check(state.trace.calls>=2,"Every quit handler runs before polling cleanup");
    if(state.fail)return EXPECTED_FAILURE~;
    if(state.forever)return gpui::TaskPoll.PENDING;
    context.complete(42)!;state.trace.done++;return gpui::TaskPoll.READY;
}
fn PollState? PollState.clone(&self)=>*self;
fn void? plain(app_quit_values::View{Trace*} capture,gpui::QuitContext context)
{
    Trace* trace=capture.read()!;trace.calls++;trace.escaped=context;trace.view=capture;
    check(@fault_is(context.owner.shutdown(),gpui::SHUTDOWN_BUSY),"Shutdown cannot reenter from callback");
    check(@fault_is(context.owner.close(),gpui::SHUTDOWN_BUSY),"Close cannot retire running shutdown");
    if(trace.task.token.app)context.@adopt_task(&trace.task)!;
}
fn void? owned(app_quit_values::View{Owned} capture,gpui::QuitContext context)
{
    Owned value=capture.take()!;defer value.dispose();
    value.trace.calls++;
    if(value.trace.other.token.app)context.@adopt_task(&value.trace.other)!;
    if(value.trace.flag.token.app)context.@adopt_task(&value.trace.flag)!;
}
fn void? fails(app_quit_values::View{Trace*} capture,gpui::QuitContext context)
{capture.read()!.calls++;(void)context;return EXPECTED_FAILURE~;}
fn void? reject_foreign(app_quit_values::View{Trace*} capture,gpui::QuitContext context)
{
    Trace* trace=capture.read()!;trace.calls++;
    gpui::TaskToken saved=trace.task.token;
    check(@fault_is(context.@adopt_task(&trace.task),gpui::WRONG_APP),"Foreign task rejected before transfer");
    check(trace.task.token.lease==saved.lease && trace.task.read_result()! == 7,"Rejected task lease remains owned by caller");
}
fn void? register_next(app_quit_values::View{Trace*} capture,gpui::QuitContext context)
{
    Trace* trace=capture.read()!;trace.calls++;
    trace.next=app_quit::subscribe{Trace*}(context.app()!,trace,&plain)!;
}
fn void? expire_alias(app_quit_values::View{Trace*} capture,gpui::QuitContext context)
{
    Trace* trace=capture.read()!;Task copied=trace.task;
    context.@adopt_task(&trace.task)!;copied.release()!;
    trace.other=tasks::ready{uint}(context.app()!,14)!;
}
struct EntityState { entity::Entity{uint} owner; }
fn void EntityState.dispose(&self){if(self.owner.store)self.owner.release()!!;*self={};}
fn gpui::TaskPoll? hold_entity(future::Context{EntityState,uint} context)
{(void)context;return gpui::TaskPoll.PENDING;}
fn ulong frozen()=>0;
fn void run()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init(&frozen)!!;Trace trace;
    PollState state={.trace=&trace};trace.task=future::adopt{PollState,uint}(app,&state,&poll)!!;
    Task retained=trace.task.clone()!!;
    trace.other=tasks::ready{uint}(app,11)!!;
    trace.flag=tasks::ready{bool}(app,true)!!;
    gpui::QuitSubscription first=app_quit::subscribe{Trace*}(app,&trace,&plain)!!;
    Owned capture={&trace};(void)app_quit::adopt{Owned}(app,&capture,&owned)!!;
    gpui::QuitSubscription cancelled=app_quit::subscribe{Trace*}(app,&trace,&fails)!!;cancelled.cancel()!!;
    gpui::ShutdownReport report=app.shutdown()!!;
    check(report.callbacks==2 && report.tasks==3 && report.completed==3 && !report.timed_out && trace.calls==2 && trace.done==1,"Multiple handlers hand off mixed-result typed Tasks and all complete");
    check(trace.drops==2 && !trace.task.token.app && !trace.other.token.app,"Adopted captures and completed task input retire exactly once");
    check(retained.read_result()!!==42,"Independent task clone preserves completed result");retained.release()!!;
    check(@fault_is(trace.escaped.app(),gpui::STALE_QUIT_CONTEXT) && @fault_is(trace.view.read(),gpui::STALE_QUIT_CONTEXT),"Callback context and capture view expire after delivery");
    check(!app.shutdown()!!.callbacks,"Removed handlers run once");first.cancel()!!;
    (void)app_quit::subscribe{Trace*}(app,&trace,&register_next)!!;
    check(app.shutdown()!!.callbacks==1 && trace.calls==3,"Callback registration is deferred to a later shutdown");
    check(app.shutdown()!!.callbacks==1 && trace.calls==4,"New callback survives removal snapshot");
    (void)app_quit::subscribe{Trace*}(app,&trace,&fails)!!;
    (void)app_quit::subscribe{Trace*}(app,&trace,&plain)!!;
    report=app.shutdown()!!;check(report.callbacks==2 && report.first_error==EXPECTED_FAILURE && trace.calls==6,"Callback fault does not skip remaining observers");
    state={.trace=&trace,.fail=true};trace.task=future::adopt{PollState,uint}(app,&state,&poll)!!;trace.other=tasks::ready{uint}(app,3)!!;
    (void)app_quit::subscribe{Trace*}(app,&trace,&plain)!!;capture={&trace};(void)app_quit::adopt{Owned}(app,&capture,&owned)!!;
    report=app.shutdown()!!;check(report.failed==1 && report.completed==1 && report.first_error==EXPECTED_FAILURE,"Failed cleanup task does not skip independent completed task");
    trace.task=tasks::ready{uint}(app,9)!!;(void)app_quit::subscribe{Trace*}(app,&trace,&expire_alias)!!;
    report=app.shutdown()!!;check(report.failed==1 && report.first_error==gpui::STALE_TASK && trace.other.read_result()!!==14,"Stale joined lease cannot touch a new task reusing the lease slot");trace.other.release()!!;
    gpui::App other;other.init()!!;trace.task=tasks::ready{uint}(&other,7)!!;
    (void)app_quit::subscribe{Trace*}(app,&trace,&reject_foreign)!!;
    check(!app.shutdown()!!.tasks,"Foreign task rejection admits no join");trace.task.release()!!;other.close()!!;
    entity::Store{uint} store;store.init(app)!!;EntityState holder={store.new(5)!!};
    trace.task=future::adopt{EntityState,uint}(app,&holder,&hold_entity)!!;retained=trace.task.clone()!!;
    (void)app_quit::subscribe{Trace*}(app,&trace,&plain)!!;
    uint drops=trace.drops;time::Clock began=clock::now();report=app.shutdown()!!;
    check(report.timed_out==1 && (ulong)began.to_now()>=200_000_000 && (ulong)began.to_now()<2_000_000_000,"Real monotonic 200ms budget works while App clock remains frozen");
    check(retained.status()!!.phase==gpui::TaskPhase.CANCELLED && !app.live_entities,"Timeout cancels shared pending future and releases its entity owner");retained.release()!!;store.close()!!;
    capture={&trace};(void)app_quit::adopt{Owned}(app,&capture,&owned)!!;uint calls=trace.calls;drops=trace.drops;
    app.close()!!;check(trace.calls==calls && trace.drops==drops+1,"App.close disposes registered captures without invoking user callbacks");
    io::printn("App quit checks passed: multi-observer explicit task handoff, lifecycle snapshots, faults and cooperative timeout cleanup");
}
fn void? worker(background::Context{uint,uint} context)
{thread::sleep_ms(10)!;context.complete(context.read()!+1)!;}
fn bool? platform_quit(platform::application::callback_values::View{Trace*} capture,platform::application::Runtime* runtime,platform::application::Event event)
{(void)runtime;(void)event;capture.read()!.platform_quits++;return false;}
fn void runtime()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;Trace trace;
    trace.task=background::spawn{uint,uint}(app,8,&worker)!!;Task retained=trace.task.clone()!!;
    (void)app_quit::subscribe{Trace*}(app,&trace,&plain)!!;
    platform::application::Runtime runtime;runtime.init(app)!!;
    (void)callbacks::subscribe{Trace*}(&runtime,platform::application::CallbackKind.QUIT,&trace,&platform_quit)!!;
    runtime.start()!!;runtime.finish()!!;
    check(trace.calls==1 && trace.platform_quits==1 && retained.read_result()!!==9,"Runtime.finish preserves non-veto platform callback and waits for owned worker result");
    check(app.shutdown_report()!!.completed==1,"Runtime completion leaves copied shutdown report available");
    runtime.finish()!!;check(trace.calls==1 && trace.platform_quits==1,"Repeated finish does not repeat shutdown");
    retained.release()!!;runtime.close()!!;app.close()!!;
    io::printn("Application quit integration passed: owned worker joined through explicit core shutdown, no native quit posted");
}

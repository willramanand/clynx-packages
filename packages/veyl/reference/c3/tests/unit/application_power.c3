module application_power_checks;
import gpui, platform::application @public, platform::application::callbacks, platform::application::callback_values, std::io, libc;
alias app=module platform::application;
excuse { DELIVERY_FAILURE }
fn void check(bool valid,String message) { if (!valid) { io::eprintfn("POWER CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected) { if (catch error=#expression) return error==expected; return false; }
struct Queue { app::CallbackKind[16] events; uint count,head,opens,closes; bool fail_open,overflow; }
Queue* opening;
fn void*? open() { if (opening.fail_open) return app::UNAVAILABLE~; opening.opens++; return opening; }
fn void close(void* source) { Queue* queue=source; queue.closes++; queue.count=0; queue.head=0; }
fn uint? count(void* source) { Queue* queue=source; if (queue.overflow) { queue.overflow=false; return app::EVENT_QUEUE_FULL~; } return queue.count-queue.head; }
fn app::CallbackKind? next(void* source) { Queue* queue=source; return queue.events[queue.head++]; }
fn void? post() {}
struct Trace { Queue* queue; uint[8] delivered; uint count,drops; bool append,fail,reentrant,terminal_rejected; callback_values::View{Capture} saved; }
struct Capture { Trace* trace; bool is_clone; }
struct Lifecycle { Trace* trace; }
fn Capture? Capture.clone(&self) => {self.trace,true};
fn void Capture.dispose(&self) { if (self.trace && !self.is_clone) self.trace.drops++; *self={}; }
fn bool? receive(callback_values::View{Capture} view,app::Runtime* runtime,app::Event event)
{
    Capture capture=view.clone_owned()!; defer capture.dispose(); Trace* trace=capture.trace;
    trace.saved=view; trace.delivered[trace.count++]=(uint)event.kind;
    trace.reentrant=@fault_is(runtime.poll_events(),app::BUSY) && @fault_is(runtime.close(),app::BUSY);
    if (trace.append) { trace.append=false; trace.queue.events[trace.queue.count++]=app::CallbackKind.SYSTEM_WAKE; }
    if (trace.fail) { trace.fail=false; return DELIVERY_FAILURE~; }
    return false; // This notification has no veto semantics.
}
fn bool? fail_lifecycle(callback_values::View{Lifecycle} view,app::Runtime* runtime,app::Event event)
{
    Trace* trace=view.read()!.trace;
    if (event.kind==app::CallbackKind.QUIT)
    {
        Capture late={trace,false};
        trace.terminal_rejected=trace.queue.closes==1 && @fault_is(callbacks::adopt{Capture}(runtime,app::CallbackKind.SYSTEM_SLEEP,&late,&receive),app::INVALID_PHASE) && late.trace==trace;
        late.dispose();
    }
    return DELIVERY_FAILURE~;
}
fn void terminal_failure(bool launching)
{
    gpui::App core; core.init()!!; app::Runtime runtime; Queue queue; opening=&queue; Trace trace={.queue=&queue};
    app::init_driver(&runtime,&core,&post,{&open,&close,&count,&next})!!;
    Capture power={&trace,false}; app::CallbackToken token=callbacks::adopt{Capture}(&runtime,app::CallbackKind.SYSTEM_WAKE,&power,&receive)!!;
    (void)callbacks::subscribe{Lifecycle}(&runtime,launching?app::CallbackKind.LAUNCH:app::CallbackKind.QUIT,{&trace},&fail_lifecycle)!!;
    queue.events[queue.count++]=app::CallbackKind.SYSTEM_WAKE;
    if (launching) { check(@fault_is(runtime.start(),DELIVERY_FAILURE) && runtime.status()!!.phase==app::Phase.FAILED,"Launch failure becomes terminal"); }
    else
    {
        runtime.start()!!;
        check(@fault_is(runtime.finish(),DELIVERY_FAILURE) && runtime.status()!!.phase==app::Phase.FINISHED && trace.terminal_rejected,"Quit fault retires receiver before callback and rejects FINISHING power admission");
    }
    check(queue.closes==1 && !queue.count && trace.drops==(launching?0:1),"Terminal fault releases queued receiver while retaining power capture");
    Capture late={&trace,false};
    check(@fault_is(callbacks::adopt{Capture}(&runtime,app::CallbackKind.SYSTEM_WAKE,&late,&receive),app::INVALID_PHASE) && late.trace==&trace && queue.opens==1,"Terminal fault rejects replacement before transferring capture or reopening receiver");
    late.dispose();
    if (launching) token.unsubscribe()!!;
    runtime.close()!!; runtime.dispose();
    check(queue.closes==1 && trace.drops==(launching?2:3) && !core.live_resources,"Terminal fault preserves valid unsubscribe and exactly-once receiver close"); core.close()!!;
}
fn void run()
{
    gpui::App core; core.init()!!; app::Runtime runtime;
    Queue queue; opening=&queue; Trace trace={.queue=&queue};
    app::PowerDriver driver={&open,&close,&count,&next}; app::init_driver(&runtime,&core,&post,driver)!!;
    check(!queue.opens && @fault_is(runtime.poll_events(),app::INVALID_PHASE),"Lazy source and CREATED phase reject");
    Capture sleep={&trace,false}; queue.fail_open=true;
    check(@fault_is(callbacks::adopt{Capture}(&runtime,app::CallbackKind.SYSTEM_SLEEP,&sleep,&receive),app::UNAVAILABLE) && sleep.trace==&trace && !trace.drops && !queue.opens,"Failed receiver admission preserves disposable caller capture");
    queue.fail_open=false;
    app::CallbackToken sleep_token=callbacks::adopt{Capture}(&runtime,app::CallbackKind.SYSTEM_SLEEP,&sleep,&receive)!!;
    Capture wake={&trace,false}; app::CallbackToken wake_token=callbacks::adopt{Capture}(&runtime,app::CallbackKind.SYSTEM_WAKE,&wake,&receive)!!;
    check(!sleep.trace && !wake.trace && queue.opens==1,"Both typed registrations share one explicitly owned receiver");
    runtime.start()!!; queue.events[queue.count++]=app::CallbackKind.SYSTEM_SLEEP; trace.append=true;
    check(runtime.poll_events()!!==1 && trace.count==1 && trace.reentrant && queue.count-queue.head==1,"FIFO copied batch excludes callback-generated events and rejects recursive poll/close");
    check(@fault_is(trace.saved.clone_owned(),app::STALE_CALLBACK),"Escaped power callback view expires at delivery boundary");
    check(runtime.poll_events()!!==1 && trace.delivered[0]==(uint)app::CallbackKind.SYSTEM_SLEEP && trace.delivered[1]==(uint)app::CallbackKind.SYSTEM_WAKE,"Sleep then automatic wake preserve order and ignore bool return");
    queue.events[queue.count++]=app::CallbackKind.SYSTEM_SLEEP; queue.events[queue.count++]=app::CallbackKind.SYSTEM_WAKE; trace.fail=true;
    check(@fault_is(runtime.poll_events(),DELIVERY_FAILURE) && runtime.status()!!.last_error==DELIVERY_FAILURE && queue.count-queue.head==1,"Callback fault consumes current notification once and retains next queued event");
    check(runtime.poll_events()!!==1 && trace.count==4,"Retained wake retries without duplicate failed sleep");
    queue.events[queue.count++]=app::CallbackKind.SYSTEM_SLEEP; queue.overflow=true;
    check(@fault_is(runtime.poll_events(),app::EVENT_QUEUE_FULL) && queue.count-queue.head==1 && runtime.status()!!.last_error==app::EVENT_QUEUE_FULL,"Overflow is retained as a typed fault without consuming admitted events");
    sleep_token.unsubscribe()!!;
    check(trace.drops==1 && runtime.poll_events()!!==1 && trace.count==4,"Unsubscribed callback drops once and queued notification safely consumes without delivery");
    uint thread=core.thread; core.thread++;
    check(@fault_is(runtime.poll_events(),gpui::WRONG_THREAD),"Optimized power poll preserves App thread authority"); core.thread=thread;
    app::Runtime copied=runtime; check(@fault_is(copied.poll_events(),app::MOVED),"Copied Runtime cannot poll another owner's receiver");
    queue.events[queue.count++]=app::CallbackKind.SYSTEM_WAKE;
    runtime.finish()!!; runtime.finish()!!;
    check(queue.closes==1 && !queue.count && trace.drops==1 && @fault_is(runtime.poll_events(),app::INVALID_PHASE),"Finish retires queued receiver exactly once while preserving callback captures");
    Capture late={&trace,false};
    check(@fault_is(callbacks::adopt{Capture}(&runtime,app::CallbackKind.SYSTEM_SLEEP,&late,&receive),app::INVALID_PHASE) && late.trace==&trace && queue.opens==1 && trace.drops==1,"Finished application rejects power re-admission before taking caller capture");
    late.dispose();
    wake_token.unsubscribe()!!;
    check(trace.drops==3,"Power callback token remains valid for explicit unsubscribe after finish");
    runtime.close()!!; runtime.dispose();
    check(queue.closes==1 && trace.drops==3 && !core.live_resources,"Receiver and remaining adopted capture retire exactly once before App close"); core.close()!!;
    terminal_failure(true); terminal_failure(false);
    io::printn("Application power checks passed: lazy admission, owned captures, FIFO snapshot, callback faults, overflow, reentrancy, optimized authority, terminal receiver retirement/admission and exact cleanup; fake events only");
}

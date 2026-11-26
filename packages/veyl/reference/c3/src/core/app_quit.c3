// App::on_app_quit / shutdown adapted from Zed Industries GPUI app.rs,
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Explicit C3 task handoff, checked captures and copied reports are original.
module gpui;
import std::thread, std::time, std::time::clock;

excuse { SHUTDOWN_BUSY, STALE_QUIT_CONTEXT }
const SHUTDOWN_TIMEOUT_MS=200;
struct ShutdownReport { uint callbacks,tasks,completed,failed,cancelled,timed_out; fault first_error; }
struct QuitSubscription { App* app; ulong app_identity,generation; uint slot; }
struct QuitContext { App* owner; ulong identity,serial; }
alias QuitDeliver @private=fn void?(void* capture,QuitContext context);
struct QuitRecord @private
{ void* capture; void* payload; typeid value_type; QuitDeliver deliver; DropFn drop; ulong generation,order; }
struct QuitWait @private { TaskToken token; typeid result_type; }
struct QuitState @private
{
    QuitRecord[LIMIT] records;
    QuitWait[LIMIT] waits;
    uint wait_count;
    ulong serial,order;
    QuitRecord invocation;
    ShutdownReport report;
    bool running;
}
fn QuitState*? quit_context(QuitContext context) @private
{
    validate_app(context.owner)!;
    QuitState* state=context.owner.quit_state;
    if(context.identity!=context.owner.identity || !state || !state.running || !state.invocation.capture || context.serial!=state.serial) return STALE_QUIT_CONTEXT~;
    return state;
}
fn App*? QuitContext.app(self) { (void)quit_context(self)!; return self.owner; }
fn void*? quit_payload(QuitContext context,typeid value_type) @private
{
    QuitState* state=quit_context(context)!;
    if(state.invocation.value_type!=value_type)return STALE_QUIT_CONTEXT~;
    return state.invocation.payload;
}
fn void? handoff_quit_task(QuitContext context,TaskToken* source) @private
{
    QuitState* state=quit_context(context)!;
    if(!source)return INVALID_ENTITY_STATE~;
    if(context.owner.global_mutating)return GLOBAL_BUSY~;
    if(source.app!=context.owner || source.app_identity!=context.identity)return WRONG_APP~;
    TaskSlot* slot=task_slot_any(*source)!;
    if(state.wait_count==LIMIT)return CAPACITY~;
    foreach(wait:state.waits[:state.wait_count])
        if(wait.token.lease==source.lease && wait.token.generation==source.generation)return TASK_ALIAS~;
    state.waits[state.wait_count++]={*source,slot.result_type}; *source={};
}
// Consumes a typed Task only after every check succeeds. Assignment does not
// retain leases; pass the owning Task variable by address, never an alias.
macro void? QuitContext.@adopt_task(self,#source)
{ return handoff_quit_task(self,&#source.token); }
fn void drop_quit_record(App* app,QuitRecord record) @private
{
    if(!record.capture)return;
    bool previous=app.global_mutating;app.global_mutating=true;defer app.global_mutating=previous;
    record.drop(record.capture);
}
fn uint? quit_admission(App* app,void* source) @private
{
    validate_app(app)!;
    if(app.global_mutating)return GLOBAL_BUSY~;
    if(!source)return INVALID_ENTITY_STATE~;
    if(!app.quit_state)app.quit_state=mem::new(QuitState);
    QuitState* state=app.quit_state;
    if(state.order==ulong::max)return GENERATION_EXHAUSTED~;
    if(state.invocation.payload==source)return INVALID_ENTITY_STATE~;
    foreach(record:state.records)if(record.payload==source)return INVALID_ENTITY_STATE~;
    bool exhausted;
    foreach(index,record:state.records)
    {
        if(record.capture)continue;
        if(record.generation==ulong::max){exhausted=true;continue;}
        return (uint)index;
    }
    return exhausted?GENERATION_EXHAUSTED~:CAPACITY~;
}
fn QuitSubscription register_quit(App* app,uint index,void* capture,void* payload,typeid value_type,QuitDeliver deliver,DropFn drop) @private
{
    QuitState* state=app.quit_state;ulong generation=state.records[index].generation+1;
    state.records[index]={capture,payload,value_type,deliver,drop,generation,++state.order};
    return {app,app.identity,generation,index+1};
}
fn void? QuitSubscription.cancel(&self)
{
    if(!self.app)return;
    validate_app(self.app)!;
    if(self.app.global_mutating)return GLOBAL_BUSY~;
    if(self.app_identity==self.app.identity && self.app.quit_state && self.slot && self.slot<=LIMIT)
    {
        QuitState* state=self.app.quit_state;QuitRecord record=state.records[self.slot-1];
        if(record.generation==self.generation && record.capture)
        {
            state.records[self.slot-1]={.generation=record.generation};
            drop_quit_record(self.app,record);
        }
    }
    *self={};
}
fn void close_quit(App* app) @private
{
    if(!app.quit_state)return;
    foreach(record:app.quit_state.records)drop_quit_record(app,record);
    mem::free(app.quit_state);app.quit_state=null;
}
fn bool quit_busy(App* app) @private => app.quit_state && app.quit_state.running;
// The most recent nonempty explicit drain is also inspectable after Runtime.finish.
fn ShutdownReport? App.shutdown_report(&self)
{validate_app(self)!;ShutdownReport report;if(self.quit_state)report=self.quit_state.report;return report;}
fn void quit_error(ShutdownReport* report,fault error) @private
{ if(!report.first_error)report.first_error=error; }
fn ShutdownReport? App.shutdown(&self)
{
    validate_app(self)!;
    if(quit_busy(self))return SHUTDOWN_BUSY~;
    if(self.global_mutating)return GLOBAL_BUSY~;
    if(self.flushing)return REENTRANT_FLUSH~;
    if(self.active_scopes || self.reserved_creations || (self.current_windows && self.current_windows.depth))return BORROW_CONFLICT~;
    if(app_action_running(self))return APP_ACTION_BUSY~;
    ShutdownReport report;
    if(!self.quit_state)return report;
    QuitState* state=self.quit_state;
    uint count;QuitRecord[LIMIT] records;
    foreach(&record:state.records)
    {
        if(!record.capture)continue;
        records[count++]=*record;*record={.generation=record.generation};
    }
    if(!count)return report;
    // Remove before invoking: callbacks may register work for the next call.
    for(uint i=1;i<count;i++)
    {
        QuitRecord next=records[i];uint j=i;
        while(j && records[j-1].order>next.order){records[j]=records[j-1];j--;}
        records[j]=next;
    }
    state.running=true;defer state.running=false;
    foreach(record:records[:count])
    {
        report.callbacks++;
        if(state.serial==ulong::max){quit_error(&report,GENERATION_EXHAUSTED);drop_quit_record(self,record);continue;}
        state.serial++;state.invocation=record;
        if(catch error=record.deliver(record.capture,{self,self.identity,state.serial}))quit_error(&report,error);
        state.invocation={};drop_quit_record(self,record);
    }
    report.tasks=state.wait_count;
    // Native monotonic time, independent of the App's injected timer clock.
    // User callbacks, polls and destructors are cooperative and cannot be preempted.
    time::Clock started=clock::now();uint remaining=state.wait_count;bool deadline;
    while(remaining)
    {
        foreach(&wait:state.waits[:state.wait_count])
        {
            if(!wait.token.app)continue;
            if(catch error=task_slot(wait.token,wait.result_type))
            {report.failed++;quit_error(&report,error);wait.token={};remaining--;continue;}
            TaskSlot* slot=task_slot(wait.token,wait.result_type)!!;
            if(slot.phase==TaskPhase.PENDING || slot.phase==TaskPhase.RUNNING)continue;
            if(slot.phase==TaskPhase.READY || slot.phase==TaskPhase.TAKEN){report.completed++;}
            else if(slot.phase==TaskPhase.CANCELLED){report.cancelled++;}
            else {report.failed++;quit_error(&report,slot.error);}
            release_task(&wait.token,wait.result_type)!!;remaining--;
        }
        if(!remaining)break;
        ulong elapsed=(ulong)started.to_now()/1_000_000;
        if(elapsed>=SHUTDOWN_TIMEOUT_MS){deadline=true;break;}
        if(catch error=self.flush()){quit_error(&report,error);break;}
        // A short bounded wait also permits timer/future-only cleanup to progress.
        uint delay=self.effect_count?0:1;
        if(delay && self.background){if(catch error=self.wait_background(delay)){quit_error(&report,error);break;}}
        else if(delay){if(catch error=thread::sleep_ms(delay)){quit_error(&report,error);break;}}
    }
    foreach(&wait:state.waits[:state.wait_count])
    {
        if(!wait.token.app)continue;
        if(catch error=task_slot(wait.token,wait.result_type))
        {report.failed++;quit_error(&report,error);wait.token={};continue;}
        TaskSlot* slot=task_slot(wait.token,wait.result_type)!!;
        if(slot.phase==TaskPhase.READY || slot.phase==TaskPhase.TAKEN){report.completed++;}
        else if(slot.phase==TaskPhase.FAILED){report.failed++;quit_error(&report,slot.error);}
        else if(slot.phase==TaskPhase.CANCELLED){report.cancelled++;}
        else
        {
            if(deadline){report.timed_out++;}else{report.cancelled++;}
            cancel_task(self,task_index(wait.token));
        }
        // Cancel even when another lease exists, so a foreground future cannot
        // strand an entity owner until App.close. Disposal remains synchronous;
        // the 200ms polling budget cannot bound arbitrary user disposal code.
        release_task(&wait.token,wait.result_type)!!;
    }
    state.wait_count=0;state.report=report;return report;
}

module ui::windows;
import gpui @public;
struct NextFrameTimer @private {NextFrameHandle handle;}
fn void drop_next_frame_timer(void* pointer) @private {mem::free(pointer);}
fn NextFrameSlot*? next_frame_slot(NextFrameHandle handle) @private
{
    AnyWindowHandle window=handle.origin.window_handle()!;
    NextFrameState* state=access(window)!.next_frames;
    if(!state||!handle.slot||handle.slot>NEXT_FRAME_LIMIT||!handle.generation)return gpui::STALE_FRAME~;
    NextFrameSlot* slot=&state.slots[handle.slot-1];
    if(!slot.occupied||slot.generation!=handle.generation)return gpui::STALE_FRAME~;
    return slot;
}
fn bool? next_frame_ready(void* pointer,gpui::App* app,gpui::Deferred timer) @private
{
    NextFrameTimer* wake=pointer;
    NextFrameSlot*? found=next_frame_slot(wake.handle);
    if(catch error=found){if(error==STALE_WINDOW||error==REGISTRY_CLOSED||error==gpui::STALE_FRAME)return false;return error~;}
    NextFrameSlot* slot=found;
    if(slot.phase!=gpui::FramePhase.WAITING)return false;
    slot.phase=gpui::FramePhase.READY;slot.timer={};
    // Wake one foreground turn without invalidating this or peer Windows.
    // Once READY, a paused Window has no repeated deadline or dirty demand.
    app.dirty=true;return true;
}
fn NextFrameAdmission? admit_next_frame(NextFrameScheduler scheduler,void* source,uint delay_ms) @private
{
    AnyWindowHandle window=scheduler.origin.window_handle()!;
    Record* record=access(window)!;gpui::App* app=window.registry.app;
    if(window.registry.mutating||app.global_mutating)return gpui::GLOBAL_BUSY~;
    // Reject adoption of any installed capture in this App, including peers.
    foreach(sink:app.window_sinks){
        if(!sink.state||sink.invalidate!=&invalidate)continue;
        Registry* registry=sink.state;
        foreach(entry:registry.slots){
            if(!entry.record||!entry.record.next_frames)continue;
            foreach(slot:entry.record.next_frames.slots){if(source&&slot.payload==source)return gpui::INVALID_ENTITY_STATE~;}
        }
    }
    NextFrameState* state=record.next_frames;bool fresh=!state;
    if(fresh)state=mem::new(NextFrameState);
    bool admitted=false;defer {if(fresh&&!admitted)mem::free(state);}
    if(state.order==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    uint chosen=NEXT_FRAME_LIMIT;
    foreach(index,slot:state.slots){
        if(slot.running||(slot.occupied&&(slot.phase==gpui::FramePhase.WAITING||slot.phase==gpui::FramePhase.READY||slot.phase==gpui::FramePhase.RUNNING))||slot.generation==ulong::max)continue;
        chosen=(uint)index;break;
    }
    if(chosen==NEXT_FRAME_LIMIT)return gpui::CAPACITY~;
    gpui::TimerAdmission timer=gpui::admit_timer(app,source,delay_ms,true)!;
    if(fresh)state.epoch_ms=timer.time.now;
    admitted=true;return{window,state,timer,chosen,fresh,false};
}
fn NextFrameHandle publish_next_frame(NextFrameAdmission* admission,typeid value_type,void* capture,void* payload,NextFrameDeliver deliver,gpui::DropFn drop) @private
{
    AnyWindowHandle window=admission.window;gpui::App* app=window.registry.app;
    NextFrameState* state=admission.state;NextFrameSlot* slot=&state.slots[admission.slot];
    NextFrameHandle handle={visual_origin(app,window)!!,slot.generation+1,admission.slot+1};
    NextFrameTimer* wake=mem::new(NextFrameTimer);wake.handle=handle;
    gpui::Deferred timer=gpui::publish_deferred(app,admission.timer.index,{},NextFrameTimer,wake,wake,&next_frame_ready,&drop_next_frame_timer,true,admission.timer.time.deadline,admission.timer.time.now);
    *slot={.capture=capture,.payload=payload,.value_type=value_type,.deliver=deliver,.drop=drop,.timer=timer,.generation=handle.generation,.order=++state.order,.phase=gpui::FramePhase.WAITING,.occupied=true};
    access(window)!!.next_frames=state;admission.published=true;return handle;
}
fn void*? next_frame_payload(NextFrameScope scope,typeid type) @private
{
    NextFrameSlot* slot=next_frame_slot(scope.handle)!;
    Record* record=access(scope.handle.origin.window_handle()!)!;
    if(!record.next_frames.delivering||!slot.running||!scope.serial||slot.serial!=scope.serial||slot.value_type!=type||!slot.payload)return gpui::STALE_FRAME_SCOPE~;
    return slot.payload;
}
fn void drop_next_frame(gpui::App* app,NextFrameSlot* slot) @private
{
    if(!slot.capture)return;
    void* capture=slot.capture;gpui::DropFn drop=slot.drop;
    slot.capture=null;slot.payload=null;slot.drop=null;slot.deliver=null;
    bool previous=app.global_mutating;app.global_mutating=true;defer app.global_mutating=previous;drop(capture);
}
fn void cancel_next_frame(gpui::App* app,NextFrameSlot* slot) @private
{
    if(!slot.occupied||slot.phase==gpui::FramePhase.CANCELLED)return;
    slot.timer.cancel()!!;slot.phase=gpui::FramePhase.CANCELLED;
    if(!slot.running)drop_next_frame(app,slot);
}
fn void retire_next_frames(AnyWindowHandle window,Record* record) @private
{
    if(!record.next_frames)return;
    foreach(&slot:record.next_frames.slots)cancel_next_frame(window.registry.app,slot);
    mem::free(record.next_frames);record.next_frames=null;
}
// Called only for this Window's accepted foreground frame boundary. Snapshot
// READY requests before invoking user code; reentrant requests await a later
// deadline/boundary. A GPU failure after this point cannot replay callbacks.
fn uint? accept_next_frame(AnyWindowHandle window) @private
{
    Record* record=access(window)!;gpui::App* app=window.registry.app;
    if(app.active_scopes||app.flushing||app.global_mutating)return gpui::BORROW_CONFLICT~;
    if(record.access!=Access.NONE||window.registry.mutating||(record.desktop_busy&&!modal_updates_allowed(record)))return WINDOW_BUSY~;
    NextFrameState* state=record.next_frames;if(!state)return 0;
    if(state.delivering)return gpui::FRAME_BUSY~;
    if(!record.bounds.width||!record.bounds.height)return 0;
    uint[NEXT_FRAME_LIMIT] indices;ulong[NEXT_FRAME_LIMIT] generations;uint count=0;
    foreach(index,slot:state.slots){
        if(!slot.occupied||slot.phase!=gpui::FramePhase.READY)continue;
        uint position=count;
        while(position&&state.slots[indices[position-1]].order>slot.order){indices[position]=indices[position-1];generations[position]=generations[position-1];position--;}
        indices[position]=(uint)index;generations[position]=slot.generation;count++;
    }
    if(!count)return 0;
    if(state.number==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    ulong now=app.now()!;
    if(now<state.epoch_ms||(state.has_accepted&&now<state.last_ms))return gpui::INVALID_FRAME_CLOCK~;
    bool reduce_motion=app.frames&&app.frames.reduce_motion;
    gpui::FrameTick tick={now,state.has_accepted?now-state.last_ms:0,++state.number,reduce_motion};
    state.last_ms=now;state.has_accepted=true;state.delivering=true;defer state.delivering=false;
    Context context=begin_context(window)!;defer end_context(context);
    uint delivered=0;fault first_error;
    foreach(n,index:indices[:count]){
        NextFrameSlot* slot=&state.slots[index];
        if(!slot.occupied||slot.generation!=generations[n]||slot.phase!=gpui::FramePhase.READY)continue;
        if(record.remove_requested){cancel_next_frame(app,slot);continue;}
        slot.serial=1;slot.running=true;slot.phase=gpui::FramePhase.RUNNING;
        NextFrameScope scope={{visual_origin(app,window)!!,slot.generation,index+1},slot.serial};
        fault error;if(catch err=slot.deliver(slot.capture,context,scope,tick))error=err;
        slot.running=false;slot.error=error;
        if(error){slot.phase=gpui::FramePhase.FAILED;if(!first_error)first_error=error;}
        else if(slot.phase!=gpui::FramePhase.CANCELLED)slot.phase=gpui::FramePhase.COMPLETE;
        drop_next_frame(app,slot);delivered++;
    }
    if(delivered)wake_starved_animation(record,app);
    if(first_error)return first_error~;return delivered;
}
fn NextFrameHandle NextFrameHandle.take(&self){NextFrameHandle result=*self;*self={};return result;}
fn gpui::FrameStatus? NextFrameHandle.status(self){NextFrameSlot* slot=next_frame_slot(self)!;return{slot.phase,slot.error};}
fn void? NextFrameHandle.cancel(&self)
{
    if(!self.origin.owner)return;
    (void)self.origin.app()!;
    NextFrameSlot*? found=next_frame_slot(*self);
    if(catch error=found){if(error!=STALE_WINDOW&&error!=gpui::STALE_FRAME)return error~;}
    else
    {
        cancel_next_frame(self.origin.owner,found);
        // A freed slot lets a starved window animation schedule again.
        if(try window=self.origin.window_handle()){if(try record=access(window))wake_starved_animation(record,self.origin.owner);}
    }
    *self={};
}
fn void NextFrameHandle.dispose(&self){if(self.origin.owner)self.cancel()!!;}
fn void? NextFrameHandle.detach(&self){(void)next_frame_slot(*self)!;*self={};}
fn void? NextFrameScheduler.clear(self)
{
    AnyWindowHandle window=self.origin.window_handle()!;Record* record=access(window)!;
    if(record.next_frames)foreach(&slot:record.next_frames.slots)cancel_next_frame(window.registry.app,slot);
}
fn void? NextFrameScheduler.cancel_all(self)=>self.clear();

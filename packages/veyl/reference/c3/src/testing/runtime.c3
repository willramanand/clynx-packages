module testing;
import gpui @public,ui::windows @public,ui::elements @public;
alias windows=module ui::windows;
alias el=module ui::elements;
fn void? step_admission(State* state,uint passes) @private
{
    if(!passes || passes>MAX_PASSES)return INVALID_LIMIT~;
    if(state.app.clock!=clock_functions[state.clock_slot])return CLOCK_REPLACED~;
    if(state.app.flushing)return gpui::REENTRANT_FLUSH~;
    if(state.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(state.app.active_scopes || state.app.reserved_creations)return gpui::BORROW_CONFLICT~;
    if(state.steps==ulong::max || state.flushes>ulong::max-passes || state.renders>ulong::max-(ulong)passes*64)return gpui::GENERATION_EXHAUSTED~;
}
fn void capture_geometry(State* state,windows::AnyWindowHandle handle) @private
{
    windows::Record* record=windows::access(handle)!!;
    el::State* tree=el::validate_tree(&record.tree)!!;
    WindowCache* cache=&state.cache[handle.id.slot-1];
    *cache={.id=handle.id,.epoch=tree.committed_epoch,.count=tree.node_count};
    foreach(i,node:tree.nodes[:tree.node_count])cache.nodes[i]={node.id,node.bounds,node.layout_bounds,node.clip_bounds};
}
fn Step? settle(State* state,uint limit) @private
{
    step_admission(state,limit)!;state.steps++;
    Step result={.now_ms=clocks[state.clock_slot].now};
    for(uint pass=0;pass<limit;pass++){
        (void)state.app.take_redraw()!;
        result.effects+=state.app.flush()!;state.flushes++;result.passes++;
        windows::AnyWindowHandle[64] handles;sz count=state.windows.handles(handles[..])!;bool dirty=false;
        foreach(handle:handles[:count]){
            if(catch error=handle.info()) {if(error==windows::STALE_WINDOW)continue;return error~;}
            if(handle.render()!){state.renders++;result.renders++;capture_geometry(state,handle);}
            if(try info=handle.info())dirty=dirty || info.dirty;
        }
        result.next_timer_ms=state.app.timer_wait()!;
        if(!dirty && !state.app.needs_work()! && result.next_timer_ms!=0)return result;
    }
    return STEP_LIMIT~;
}
fn Step? Context.run_until_parked(&self,uint max_passes=64)
{
    State* state=context_state(self)!;state.busy=true;defer state.busy=false;
    Step? result=settle(state,max_passes);if(catch error=result){state.last_error=error;return error~;}
    state.last_error={};return result;
}
fn Step? Context.advance_to(&self,ulong now_ms,uint max_passes=64)
{
    State* state=context_state(self)!;step_admission(state,max_passes)!;
    if(now_ms<clocks[state.clock_slot].now)return INVALID_TIME~;
    state.busy=true;defer state.busy=false;
    // Time is explicit committed test state. A subsequent callback fault does
    // not rewind it or arbitrary model effects; busy admission still recovers.
    clocks[state.clock_slot].now=now_ms;
    Step? result=settle(state,max_passes);if(catch error=result){state.last_error=error;return error~;}
    state.last_error={};return result;
}
fn Step? Context.advance_ms(&self,ulong delta_ms,uint max_passes=64)
{
    State* state=context_state(self)!;ulong now=clocks[state.clock_slot].now;
    if(delta_ms>ulong::max-now)return TIME_OVERFLOW~;
    return self.advance_to(now+delta_ms,max_passes);
}
fn Step? Context.present(&self,uint max_passes=64)
{
    State* state=context_state(self)!;if(!state.windows.count)return NO_WINDOWS~;
    if(state.presentations==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    state.busy=true;defer state.busy=false;
    Step? prepared=settle(state,max_passes);if(catch error=prepared){state.last_error=error;return error~;}
    Step result=prepared;
    // Explicit CPU presentation boundary, not a GPU/compositor present. Ready
    // callbacks run only here, after successful retained draw, once per request.
    state.presentations++;
    uint? delivered=state.app.frame_scheduler()!.presented();if(catch error=delivered){state.last_error=error;return error~;}
    result.frame_callbacks=delivered;state.last_error={};
    return result;
}
fn bool? Context.wait_background(&self,uint timeout_ms=1000,uint max_passes=64)
{
    State* state=context_state(self)!;if(timeout_ms>10000)return INVALID_LIMIT~;
    step_admission(state,max_passes)!;state.busy=true;defer state.busy=false;
    bool? ready=state.app.wait_background(timeout_ms);if(catch error=ready){state.last_error=error;return error~;}
    Step? result=settle(state,max_passes);if(catch error=result){state.last_error=error;return error~;}
    state.last_error={};return ready;
}

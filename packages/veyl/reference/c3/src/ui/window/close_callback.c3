// Window::on_window_should_close adapts pinned GPUI window.rs:7164-7172,
// Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Native requests are copied during poll; user callbacks run here on the
// owning main thread, after native dispatch, under checked Window authority.
module ui::windows;
import gpui @public,platform::windowing;
excuse { CLOSE_CALLBACK_BUSY,STALE_CLOSE_BINDING,STALE_CLOSE_CAPTURE }
struct CloseBinding {AnyWindowHandle window;ulong generation;}
struct CloseControl {Context window;ulong serial;}
alias CloseDeliver @private=fn bool?(void* capture,Context window,CloseControl control);
struct CloseCallback @private {CloseDeliver deliver;gpui::DropFn drop;void* payload;typeid payload_type;ulong generation;bool running,retired;}
struct CloseState @private
{
    CloseCallback* callback;
    ulong generation,serial;
    windowing::CloseRequest pending,completed;
    bool decision;
}
fn bool same_close_request(windowing::CloseRequest a,windowing::CloseRequest b) @private
{return a.window==b.window&&a.sequence==b.sequence;}
fn void retire_close_callback(Record* record) @private
{
    if(!record.close_state||!record.close_state.callback)return;
    CloseCallback* callback=record.close_state.callback;record.close_state.callback=null;callback.retired=true;
    if(!callback.running)callback.drop(callback);
}
fn void? CloseBinding.cancel(&self)
{
    if(!self.window.registry)return;
    Record* record=access(self.window)!;CloseState* state=record.close_state;
    if(!state||!state.callback||state.callback.generation!=self.generation)return STALE_CLOSE_BINDING~;
    retire_close_callback(record);*self={};
}
fn CloseCallback*? close_capture(CloseControl control) @private
{
    Record* record=context_data(control.window)!;CloseState* state=record.close_state;
    if(!state||!state.callback||!state.callback.running||state.serial!=control.serial)return STALE_CLOSE_CAPTURE~;
    return state.callback;
}
fn bool? invoke_close_callback(AnyWindowHandle handle,CloseState* state) @private
{
    Record* record=access(handle)!;CloseCallback* callback=state.callback;
    if(!callback||callback.running)return CLOSE_CALLBACK_BUSY~;
    if(state.serial==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    Context context=begin_context(handle)!;
    // Keep the target alive through Context.remove_window and callback faults.
    record.desktop_busy=true;
    defer {end_context(context);record.desktop_busy=false;}
    callback.running=true;state.serial++;
    defer {callback.running=false;if(callback.retired)callback.drop(callback);}
    return callback.deliver(callback,context,{context,state.serial});
}

module gpui::desktop;
import gpui @public,ui::windows @public,platform::windowing;
alias close_windows=module ui::windows;
fn void? deliver_window_close(State* state,close_windows::AnyWindowHandle handle) @private
{
    close_windows::Record* record=target(state,handle)!;
    close_windows::CloseState* close=record.close_state;
    if(!close||(!close.callback&&!close.pending.present()))return;
    if(!state.services.query||!state.services.close)return windowing::UNAVAILABLE~;
    windowing::State native;
    {
        record.desktop_busy=true;defer record.desktop_busy=false;
        windowing::State? queried=state.services.query(state.driver.user,record.desktop.target);
        if(catch error=queried)
        {
            if(error==windowing::WINDOW_CLOSED){record.remove_requested=true;return;}
            return error~;
        }
        else {native=queried;}
    }
    if(!native.valid())return windowing::INVALID_STATE~;
    windowing::CloseRequest request=native.close_request;
    if(close.pending.present()&&!close_windows::same_close_request(request,close.pending))
    {
        // Manual acknowledgement can consume or replace a failed automatic
        // request. Retire only that old identity; leave the new request for the
        // next poll and publish held input without replaying an old decision.
        close.completed=close.pending;close.pending={};return;
    }
    fault callback_error;
    if(!close.pending.present())
    {
        if(!request.present()||close_windows::same_close_request(request,close.completed))return;
        // Reserve request identity before user code. Callback faults save a
        // conservative refusal; an acknowledgement fault retries that decision
        // without running the callback again or losing held input/key packets.
        close.pending=request;close.decision=false;
        bool? decision=close_windows::invoke_close_callback(handle,close);
        if(catch error=decision){callback_error=error;}else{close.decision=decision;}
    }
    fault acknowledgement_error;
    {
        record.desktop_busy=true;defer record.desktop_busy=false;
        if(catch error=state.services.close(state.driver.user,record.desktop.target,close.pending,close.decision))acknowledgement_error=error;
    }
    if(!acknowledgement_error){close.completed=close.pending;close.pending={};if(close.decision)record.remove_requested=true;}
    if(callback_error)return callback_error~;
    if(acknowledgement_error)return acknowledgement_error~;
}

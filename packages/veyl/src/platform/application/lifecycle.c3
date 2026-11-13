module platform::application;
import gpui @public, gpui::action, gpui::deferred_app, gpui::deferred_values;
struct QuitCapture @private { Runtime* runtime; ulong identity; }
fn void? post_quit(deferred_values::View{QuitCapture} capture,gpui::App* app) @private
{
    QuitCapture value=capture.read()!;
    State* state=runtime_state(value.runtime)!;
    if (value.identity!=value.runtime.identity || value.runtime.app!=app) return CLOSED~;
    state.quit_deferred={};
    // Flushed inside a callback (pinned App::quit works from any handler):
    // keep the request and post it on the next poll.
    if (state.busy) { state.quit_due=true; return; }
    run_quit(state)!;
}
fn void? run_quit(State* state) @private
{
    state.quit_due=false; state.quit_requested=false;
    if (state.phase!=Phase.STARTING && state.phase!=Phase.RUNNING) return INVALID_PHASE~;
    if (catch error=state.quit()) { state.last_error=error; return error~; }
    state.quit_posted=true;
}
fn bool? Runtime.request_quit(&self)
{
    // Native Windows quit targets the owning OS thread's message queue; it
    // does not isolate other applications/windows sharing that same queue.
    State* state=runtime_state(self)!;
    if (state.phase!=Phase.STARTING && state.phase!=Phase.RUNNING) return INVALID_PHASE~;
    if (state.quit_requested || state.quit_posted) return false;
    state.quit_deferred=deferred_app::schedule{QuitCapture}(self.app,{self,self.identity},&post_quit)!;
    state.quit_requested=true; return true;
}
fn void clear_launch(Runtime* runtime) @private
{
    State* state=runtime.state;
    state.mutating=true; retire_callback(state,(uint)CallbackKind.LAUNCH); state.mutating=false;
}
fn void? Runtime.start(&self)
{
    State* state=runtime_state(self)!;
    if (state.busy) return BUSY~;
    if (state.phase!=Phase.CREATED) return INVALID_PHASE~;
    state.phase=Phase.STARTING; fault error;
    if (catch failure=invoke(self,{CallbackKind.LAUNCH,(gpui::action::Id)0})) error=failure;
    clear_launch(self);
    if (error) { retire_power_source(state); state.quit_deferred.cancel()!; cancel_restart(state)!; state.quit_requested=false; state.quit_due=false; state.phase=Phase.FAILED; return error~; }
    state.phase=Phase.RUNNING;
}
fn void? Runtime.finish(&self)
{
    State* state=runtime_state(self)!;
    if (state.busy) return BUSY~;
    if (state.phase==Phase.FINISHED) return;
    if (state.phase!=Phase.RUNNING) return INVALID_PHASE~;
    state.phase=Phase.FINISHING; retire_power_source(state); state.quit_deferred.cancel()!; cancel_restart(state)!; state.quit_requested=false; state.quit_due=false;
    fault error;
    // Windows invokes its bool-returning quit callback after loop exit and
    // ignores that bool. It is not an application quit-veto protocol.
    if (catch failure=invoke(self,{CallbackKind.QUIT,(gpui::action::Id)0})) error=failure;
    if (catch failure=self.app.shutdown()) { if (!error) error=failure; }
    state.phase=Phase.FINISHED;
    if (error) return error~;
}
macro void? Runtime.@run(&self; @body())
{
    self.start()!;
    defer (void)self.finish();
    @body();
    self.finish()!;
}

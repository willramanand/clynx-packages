// Pinned GPUI Windows platform.rs on_system_sleep/on_system_wake and
// handle_power_broadcast (f0d896f2c18a543335eb155f729d36b624695591),
// Zed Industries, Apache-2.0. Checked deferred C3 delivery is original.
module platform::application;
import gpui, gpui::action;
fn bool power_kind(CallbackKind kind) @private
    => kind==CallbackKind.SYSTEM_SLEEP || kind==CallbackKind.SYSTEM_WAKE || kind==CallbackKind.POWER_MODE_CHANGE;
fn void? validate_power_phase(State* state) @private
{
    if (state.phase!=Phase.CREATED && state.phase!=Phase.STARTING && state.phase!=Phase.RUNNING) return INVALID_PHASE~;
}
fn void retire_power_source(State* state) @private
{
    // A terminal Runtime cannot drain events. Release its thread-wide native
    // pending contribution without retiring callback tokens or captures.
    void* source=state.power_source; state.power_source=null;
    if (source) state.power_driver.close(source);
}
fn void? ensure_power_source(State* state) @private
{
    if (state.power_source) return;
    PowerDriver driver=state.power_driver;
    if (!driver.open || !driver.close || !driver.count || !driver.next) return UNAVAILABLE~;
    state.power_source=driver.open()!;
    if (!state.power_source) return UNAVAILABLE~;
}
// Call after the existing Host/Renderer poll returns. Native dispatch only
// copies events; callbacks never run while a native input batch is mutable.
// A callback-created event waits for the next call. A failed callback consumes
// its event once, preserving later queued events for the next explicit poll.
fn uint? Runtime.poll_events(&self)
{
    State* state=runtime_state(self)!;
    if (state.busy) return BUSY~;
    if (state.phase!=Phase.RUNNING) return INVALID_PHASE~;
    if (state.quit_due) run_quit(state)!;
    if (!state.power_source) return poll_facade(self,state)!;
    uint count;
    uint? pending=state.power_driver.count(state.power_source);
    if (catch error=pending) { state.last_error=error; return error~; }
    else { count=pending; }
    for (uint i=0;i<count;i++)
    {
        CallbackKind kind=state.power_driver.next(state.power_source)!;
        if (!power_kind(kind)) return gpui::INVALID_CALLBACK~;
        (void)invoke(self,{kind,(gpui::action::Id)0})!;
    }
    return count+poll_facade(self,state)!;
}

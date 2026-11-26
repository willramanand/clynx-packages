module platform::wake;
import libc;
extern fn void* signal_open() @cname("platform_signal_open");
extern fn int signal_set(void* state) @cname("platform_signal_set");
extern fn int signal_reset(void* state) @cname("platform_signal_reset");
extern fn int signal_wait(void* state, uint milliseconds) @cname("platform_signal_wait");
extern fn int signal_close(void* state) @cname("platform_signal_close");
fn Signal? open()
{
    void* state = signal_open(); if (!state) return SIGNAL_FAILED~; return {state};
}
fn void? Signal.set(self) { if (!self.state || !signal_set(self.state)) return SIGNAL_FAILED~; }
fn void? Signal.reset(self) { if (!self.state || !signal_reset(self.state)) return SIGNAL_FAILED~; }
fn bool? Signal.wait(self, uint milliseconds)
{
    if (!self.state) return SIGNAL_FAILED~;
    int status = signal_wait(self.state, milliseconds);
    if (status < 0) return SIGNAL_FAILED~; return status != 0;
}
fn void Signal.close(&self)
{
    if (!self.state) return;
    // Closing a signal with live waiters is forbidden by its owning engine.
    if (!signal_close(self.state)) libc::abort();
    *self = {};
}

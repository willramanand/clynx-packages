// Test backend uses standard-library OS threading, no project window/graphics ABI.
module platform::wake;
import std::thread, std::time, std::time::clock;
struct State { thread::Mutex mx; thread::ConditionVariable changed; bool signaled; }
fn Signal? open()
{
    State* state = mem::new(State); defer catch mem::free(state);
    state.mx.init()!; defer catch state.mx.destroy();
    state.changed.init()!; return {state};
}
fn void? Signal.set(self)
{
    if (!self.state) return SIGNAL_FAILED~;
    State* state = self.state; state.mx.lock()!; defer state.mx.unlock();
    state.signaled = true; state.changed.broadcast()!;
}
fn void? Signal.reset(self)
{
    if (!self.state) return SIGNAL_FAILED~;
    State* state = self.state; state.mx.lock()!; defer state.mx.unlock(); state.signaled = false;
}
fn bool? Signal.wait(self, uint milliseconds)
{
    if (!self.state) return SIGNAL_FAILED~;
    State* state = self.state; state.mx.lock()!; defer state.mx.unlock();
    time::Clock started = clock::now();
    while (!state.signaled)
    {
        if (milliseconds == uint::max) { state.changed.wait(&state.mx)!; continue; }
        ulong elapsed = (ulong)started.to_now() / 1_000_000;
        if (elapsed >= milliseconds) return false;
        if (catch err = state.changed.wait_timeout(&state.mx, (ulong)milliseconds - elapsed))
        {
            if (err != thread::WAIT_TIMEOUT) return err~;
        }
    }
    return true;
}
fn void Signal.close(&self)
{
    if (!self.state) return;
    State* state = self.state; state.changed.destroy()!!; state.mx.destroy(); mem::free(state); *self = {};
}

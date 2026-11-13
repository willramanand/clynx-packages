// Per-frame GPU error scopes and non-latching renderer diagnostics.
// Pinned GPUI Windows directx_renderer.rs draw/present returns one per-frame
// Result that its window caller logs; a failed frame never disables later
// frames. Zed Industries, f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Device loss keeps its separate recovery path (device_recovery.c3).
module gpu;
import wgpu::raw @public, platform::window @public, std::io, libc;
alias scope_w = module wgpu::raw;
alias scope_win = module platform::window;

// Counters only; reading them never changes renderer behavior.
struct RendererDiagnostics
{
    uint validation_errors;   // captured by this renderer's frame/capture scopes
    uint out_of_memory_errors;
    uint uncaptured_errors;   // shared device callback errors observed by this renderer
    uint dropped_frames;
    uint acquire_failures;    // Timeout/Outdated/Lost surface acquisitions
    uint surface_reconfigures;
    uint scheduled_redraws;   // self-requested redraws after failed frames (bounded)
}

struct ScopeMailbox @private
{
    bool seen;
    scope_w::WGPUPopErrorScopeStatus status;
    scope_w::WGPUErrorType type;
}

const usz ERROR_MESSAGE_LIMIT @private = 512;
// Consecutive failed frames that may schedule their own redraw. Later
// attempts wait for an external redraw (input, resize, animation) and
// still retry; nothing latches the renderer off.
const uint SELF_SCHEDULED_RETRY_LIMIT @private = 8;

fn void scope_popped(scope_w::WGPUPopErrorScopeStatus status, scope_w::WGPUErrorType type,
                     scope_w::WGPUStringView message, void* data, void* unused) @private
{
    ScopeMailbox* mailbox = data;
    mailbox.seen = true;
    mailbox.status = status;
    mailbox.type = type;
    if (type == scope_w::ERROR_TYPE_NO_ERROR || !message.data) return;
    usz length = message.length > ERROR_MESSAGE_LIMIT ? ERROR_MESSAGE_LIMIT : message.length;
    io::eprintfn("GPU frame error (%d): %s", (uint)type, (String)message.data[:(sz)length]);
}

// Validation outermost, out-of-memory innermost; pop_error_scopes pops LIFO.
// The pinned native sink only accepts these two filters (Internal panics).
fn void push_error_scopes(State* state) @private
{
    scope_w::wgpuDevicePushErrorScope(state.device, scope_w::ERROR_FILTER_VALIDATION);
    scope_w::wgpuDevicePushErrorScope(state.device, scope_w::ERROR_FILTER_OUT_OF_MEMORY);
}

fn uint pop_one_scope(State* state) @private
{
    ScopeMailbox mailbox;
    scope_w::WGPUPopErrorScopeCallbackInfo info = scope_w::init_pop_error_scope_callback_info();
    info.mode = scope_w::CALLBACK_MODE_ALLOW_SPONTANEOUS;
    info.callback = &scope_popped;
    info.userdata1 = &mailbox;
    (void)scope_w::wgpuDevicePopErrorScope(state.device, info);
    // Pinned wgpu-native v29 invokes this callback before returning
    // NULL_FUTURE. A later call would write through freed stack userdata.
    if (!mailbox.seen) libc::abort();
    if (mailbox.status != scope_w::POP_ERROR_SCOPE_STATUS_SUCCESS) { state.diagnostics.validation_errors++; return 1; }
    switch (mailbox.type)
    {
        case scope_w::ERROR_TYPE_NO_ERROR: return 0;
        case scope_w::ERROR_TYPE_OUT_OF_MEMORY: state.diagnostics.out_of_memory_errors++; return 1;
        default: state.diagnostics.validation_errors++; return 1;
    }
}

// Returns the number of errors captured since push_error_scopes.
fn uint pop_error_scopes(State* state) @private
{
    uint captured = pop_one_scope(state);
    return captured + pop_one_scope(state);
}

// Records uncaptured callback errors since this State last looked. The
// counter lives on a possibly shared DeviceContext, so the count may include
// errors from peer windows on that device; it is never attributed to this
// frame. Only this frame's own scopes decide whether it is dropped. Each
// State keeps its own baseline, so one error never blocks later frames.
fn uint take_uncaptured_errors(State* state) @private
{
    uint seen = state.context.errors.load();
    uint fresh = seen - state.error_baseline;
    state.error_baseline = seen;
    if (!fresh) return 0;
    state.diagnostics.uncaptured_errors += fresh;
    if (state.context.lost.load())
    {
        io::eprintfn("GPU device lost (%d error(s) recorded); device recovery runs at the next draw", fresh);
    }
    else
    {
        io::eprintfn("GPU device reported %d uncaptured error(s); renderer continues", fresh);
    }
    return fresh;
}

// One failed frame: record it and, within the bound, ask for another frame.
fn void drop_frame(State* state) @private
{
    state.diagnostics.dropped_frames++;
    if (state.retries < uint::max) state.retries++;
    if (state.retries > SELF_SCHEDULED_RETRY_LIMIT || !state.window.state) return;
    state.diagnostics.scheduled_redraws++;
    scope_win::invalidate(state.window);
}

fn RendererDiagnostics? diagnostics(RendererOwner owner) @nodiscard => state_for(owner)!.diagnostics;

// Pinned GPUI Windows directx_renderer.rs:256-324 reconstructs per-window GPU
// resources after device loss and skips the interrupted draw. Zed Industries,
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// This C3 adaptation retains the native window, checked owner and CPU scene.
module gpu;
import wgpu::raw @public,platform::window @public;
alias recovery_w=module wgpu::raw;
fn bool? recover_lost_device(State* state,InitObserver observer=null) @private
{
    if(!state.context || !state.context.lost.load())return false;
    if(!state.window.state)return INITIALIZATION_FAILED~;
    DeviceContext* prior=state.context;
    // DXGI requires the old swapchain to retire before creating another for
    // the same HWND. Failed admission leaves that old poisoned State closable
    // and retryable, with no surface; its context/callback pin remains owned.
    if(state.surface)
    {
        if(state.configured)recovery_w::wgpuSurfaceUnconfigure(state.surface);
        recovery_w::wgpuSurfaceRelease(state.surface);state.surface={};state.configured=false;
    }
    State* candidate=mem::new(State);
    candidate.thread=state.thread;candidate.window=state.window;
    candidate.force_no_subpixel=state.force_no_subpixel;
    defer {candidate.window={};destroy(candidate);}
    initialize_window_gpu(candidate,state.input.width,state.input.height,prior.requested_backend,prior.factory,observer,prior.pooled)!;
    candidate.input=state.input;candidate.modal_polling=state.modal_polling;
    candidate.frame_preferences=state.frame_preferences;
    // Only foreign device callbacks survive initialize_window_gpu; they point
    // at the heap DeviceContext, never this staging State. Preserve State's
    // address for checked leases and any outer modal poll invocation.
    State* retired=mem::new(State);
    mem::copy(retired,state,State::size);mem::copy(state,candidate,State::size);
    mem::clear(candidate,State::size);candidate.thread=state.thread;
    retired.window={};destroy(retired);
    return true;
}

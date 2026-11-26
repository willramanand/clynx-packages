// RENDER-10/WINDOW-05: one validation error or a run of failed surface
// acquisitions drops frames but never latches the renderer off; a failed
// readback map is never unmapped.
module renderer_recovery_checks;
import gpu @public,wgpu::raw @public,platform::windowing @public,image,std::io,libc;
alias w=module wgpu::raw;
fn void check(bool value,String message){if(!value){io::eprintfn("RENDERER RECOVERY FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
// Non-panicking draw probes so the old latching code reports a check failure.
macro bool @drew(#expression,bool expected){bool? value=#expression;if(catch error=value){io::eprintfn("draw faulted: %s",error);return false;}return value==expected;}

fn void invalid_buffer(gpu::State* state,w::WGPUCommandEncoder encoder)
{
    // MAP_READ|MAP_WRITE is a real WebGPU validation error on this device.
    w::WGPUBufferDescriptor descriptor=w::init_buffer_descriptor();
    descriptor.size=16;descriptor.usage=w::BUFFER_USAGE_MAP_READ|w::BUFFER_USAGE_MAP_WRITE;
    w::WGPUBuffer buffer=w::wgpuDeviceCreateBuffer(state.device,&descriptor);
    if(buffer)w::wgpuBufferRelease(buffer);
}
uint forced_acquire_failures;
w::WGPUSurfaceGetCurrentTextureStatus forced_status;
fn w::WGPUSurfaceGetCurrentTextureStatus failing_acquire(gpu::State* state,w::WGPUSurfaceGetCurrentTextureStatus status)
{
    if(!forced_acquire_failures)return status;
    forced_acquire_failures--;return forced_status;
}

fn void window_cycle()
{
    gpu::RendererRegistry registry;
    windowing::Options options=windowing::options("GPUI hidden renderer recovery",48,48)!!;options.show=false;options.focus=false;
    gpu::RendererOwner owner=gpu::open_with_options(&registry,options)!!;
    gpu::State* state=gpu::state_for(owner)!!;
    gpu::Quad[1] quad={{.width=16,.height=16,.r=1,.a=1}};
    check(@drew(gpu::draw(owner,quad[..]),true),"Healthy hidden window presents");

    // Uncaptured callback error (injected through the production adapter).
    gpu::gpu_error(null,w::ERROR_TYPE_VALIDATION,{},state.context,null);
    check(@drew(gpu::draw(owner,quad[..]),true),"Frame after an uncaptured validation error still presents");
    check(state.diagnostics.uncaptured_errors==1&&gpu::errors(owner)!!==1,"Uncaptured error is recorded once as a diagnostic");
    check(@drew(gpu::draw(owner,quad[..]),true)&&state.diagnostics.uncaptured_errors==1,"Recorded error never poisons later frames");

    // Real validation error inside the frame's error scope.
    uint uncaptured=state.context.errors.load();
    state.frame_observer=&invalid_buffer;
    check(@drew(gpu::draw(owner,quad[..]),false),"Frame with an in-scope validation error is dropped");
    state.frame_observer=null;
    check(state.diagnostics.validation_errors==1&&state.diagnostics.dropped_frames==1&&state.retries==1,
        "Scoped validation error recorded, frame dropped, bounded retry counted");
    check(state.context.errors.load()==uncaptured&&!state.context.lost.load(),"Scope captured the error; device not treated as lost");
    check(@drew(gpu::draw(owner,quad[..]),true)&&state.retries==0,"Next frame after a dropped frame presents");

    // Real validation error while building a lazy image page drops the frame.
    char[4] pixel={0,255,0,255};image::Page[1] pages={{1,1,pixel[..]}};
    gpu::Quad[1] textured={{.width=16,.height=16,.r=1,.g=1,.b=1,.a=1,.uw=1,.vh=1,.image_mode=1,.image_page=1}};
    state.page_observer=&invalid_buffer;
    check(@drew(gpu::draw(owner,textured[..],{},{},pages[..]),false),"Rejected image page drops its frame without faulting");
    state.page_observer=null;
    check(state.diagnostics.validation_errors==2&&state.diagnostics.dropped_frames==2&&!state.extra_images[0].texture,"Rejected page recorded and not cached");
    check(@drew(gpu::draw(owner,textured[..],{},{},pages[..]),true)&&state.extra_images[0].texture&&state.retries==0,"Next frame rebuilds the page and presents");

    // Five consecutive failed acquisitions, then recovery.
    state.acquire_observer=&failing_acquire;
    forced_status=w::SURFACE_GET_CURRENT_TEXTURE_STATUS_OUTDATED;forced_acquire_failures=5;
    for(uint attempt=0;attempt<5;attempt++) check(@drew(gpu::draw(owner,quad[..]),false),"Failed acquisition drops its frame without faulting");
    check(state.diagnostics.acquire_failures==5&&state.diagnostics.surface_reconfigures==5&&state.retries==5&&state.configured,
        "Each failed acquisition reconfigures the surface");
    check(@drew(gpu::draw(owner,quad[..]),true)&&state.retries==0,"Sixth acquisition succeeds and presents");

    // Past the self-scheduled retry bound, Lost/Timeout still never latch.
    uint redraws=state.diagnostics.scheduled_redraws;
    forced_status=w::SURFACE_GET_CURRENT_TEXTURE_STATUS_LOST;forced_acquire_failures=12;
    for(uint attempt=0;attempt<12;attempt++)
    {
        if(attempt==6)forced_status=w::SURFACE_GET_CURRENT_TEXTURE_STATUS_TIMEOUT;
        check(@drew(gpu::draw(owner,quad[..]),false),"Long acquisition outage keeps dropping frames without faulting");
    }
    check(state.retries==12&&state.diagnostics.acquire_failures==17,"Outage stays bounded and counted");
    check(state.diagnostics.scheduled_redraws==redraws+8,"Self-scheduled redraws stop after eight consecutive failed frames");
    check(@drew(gpu::draw(owner,quad[..]),true)&&state.retries==0,"Renderer presents once the surface returns");
    state.acquire_observer=null;
    owner.release()!!;registry.close()!!;
}

fn void readback_cycle()
{
    gpu::Offscreen offscreen;offscreen.open(4,4)!!;
    gpu::Quad[1] quad={{.width=4,.height=4,.r=1,.a=1}};
    char[4*4*4] output;
    offscreen.capture(quad[..],output[..])!!;
    check(offscreen.unmaps==1&&output[0]>200&&output[1]<20,"Healthy capture maps, reads red and unmaps once");
    offscreen.fault_next_map=true;
    check(@fault_is(offscreen.capture(quad[..],output[..]),gpu::RENDER_FAILED),"Failed map reports RENDER_FAILED");
    check(offscreen.unmaps==1,"Failed map is never unmapped");
    output[..]=0;
    offscreen.capture(quad[..],output[..])!!;
    check(offscreen.unmaps==2&&output[0]>200,"Capture after a failed map succeeds");
    offscreen.close()!!;
}

fn int main(String[] args)
{
    window_cycle();
    readback_cycle();
    io::printn("RENDERER_RECOVERY passed: uncaptured + scoped + image-page validation errors drop at most one frame, self-redraws bounded at 8, 5 and 12 failed acquisitions recover, failed readback map never unmapped");
    return 0;
}

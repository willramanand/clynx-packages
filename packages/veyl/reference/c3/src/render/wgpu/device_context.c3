// Shared device / per-window resources follow pinned GPUI Windows renderer
// DirectXRendererDevices::new and DirectXRenderer::new, Zed Industries,
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Explicit main-thread ownership; no implicit retain, destructor or Arc claim.
module gpu;
import wgpu::raw @public,gpu::surface @public,platform,platform::windowing,std::atomic,libc,ownership;
alias w=module wgpu::raw;

struct DeviceContext @private
{
    DeviceContext* next;
    w::WGPUInstance instance;
    w::WGPUAdapter adapter;
    w::WGPUDevice device;
    w::WGPUQueue queue;
    Atomic{uint} errors,lost;
    InstanceFactory factory;
    w::WGPUBackendType requested_backend;
    ulong identity;
    uint thread,references,non_sampler_bindings,state_budget;
    bool subpixel_enabled,force_no_subpixel,pooled;
}
// Each UI thread owns its list. Backend callbacks touch only errors in the
// stable heap context; no callback traverses or mutates this list.
tlocal DeviceContext* device_contexts @private;
tlocal ulong next_device_identity @private=1;

fn void? new_device_context(State* state,w::WGPUBackendType backend,InstanceFactory factory=null) @private
{
    if(state.context || next_device_identity==ulong::max)return INITIALIZATION_FAILED~;
    DeviceContext* context=mem::new(DeviceContext);
    context.thread=state.thread;context.references=1;
    context.identity=next_device_identity++;context.factory=factory;
    context.requested_backend=backend;context.force_no_subpixel=state.force_no_subpixel;
    context.non_sampler_bindings=state.non_sampler_bindings;
    context.state_budget=effective_state_budget(state.descriptor_state_budget);
    state.context=context;
    context.instance=factory?factory():w::wgpuCreateInstance(null);
    state.instance=context.instance;
    if(!context.instance)return INITIALIZATION_FAILED~;
}
fn void publish_device_context(DeviceContext* context) @private
{
    if(context.pooled)return;
    context.next=device_contexts;device_contexts=context;context.pooled=true;
}
fn void release_device_context(DeviceContext* context) @private
{
    if(!context)return;
    if(context.thread!=platform::thread_id() || !context.references)libc::abort();
    if(--context.references)return;
    if(context.pooled)
    {
        DeviceContext* prior;bool found;
        for(DeviceContext* entry=device_contexts;entry;entry=entry.next)
        {
            if(entry==context)
            {
                if(prior){prior.next=entry.next;}else{device_contexts=entry.next;}
                found=true;break;
            }
            prior=entry;
        }
        if(!found)libc::abort();
    }
    if(context.device)(void)w::wgpuDevicePoll(context.device,1,null);
    if(context.queue)w::wgpuQueueRelease(context.queue);
    if(context.device)w::wgpuDeviceRelease(context.device);
    if(context.adapter)w::wgpuAdapterRelease(context.adapter);
    // Keep callback userdata alive while queued final device events retire.
    if(context.instance)
    {
        w::wgpuInstanceProcessEvents(context.instance);
        w::wgpuInstanceRelease(context.instance);
    }
    mem::free(context);
}
fn void clear_device_aliases(State* state) @private
{
    state.context=null;state.instance={};state.adapter={};state.device={};state.queue={};
    state.subpixel_enabled=false;
}
// New windows join only a context with no recorded errors. Recorded errors
// never stop existing windows drawing; this is admission policy only. The
// pool is per thread (all Apps + shared offscreen), so a device admits at most
// the States its descriptor heap was sized for; the next State opens a device.
fn bool matching_device_context(DeviceContext* context,State* state,w::WGPUBackendType backend,InstanceFactory factory) @private =>
    context.thread==state.thread && context.requested_backend==backend && context.factory==factory &&
    context.force_no_subpixel==state.force_no_subpixel && context.non_sampler_bindings==state.non_sampler_bindings &&
    context.state_budget==effective_state_budget(state.descriptor_state_budget) && context.references<context.state_budget && !context.errors.load() && !context.lost.load();
fn void? pin_device_context(State* state,DeviceContext* context) @private
{
    if(state.context || context.thread!=state.thread || state.thread!=platform::thread_id())return WRONG_THREAD~;
    if(context.references==uint::max)return ownership::CAPACITY~;
    context.references++;state.context=context;
    state.instance=context.instance;state.adapter=context.adapter;
    state.device=context.device;state.queue=context.queue;state.subpixel_enabled=context.subpixel_enabled;
}
// Opt-in diagnostic constructor only. Ordinary offscreen runs stay isolated.
fn bool? reuse_offscreen_device(State* state,w::WGPUBackendType backend,InstanceFactory factory) @private
{
    for(DeviceContext* context=device_contexts;context;context=context.next)
    {
        if(!matching_device_context(context,state,backend,factory))continue;
        pin_device_context(state,context)!;return true;
    }
    return false;
}
fn bool? reuse_window_device(State* state,w::WGPUBackendType backend,InstanceFactory factory) @private
{
    for(DeviceContext* context=device_contexts;context;context=context.next)
    {
        if(!matching_device_context(context,state,backend,factory))continue;
        pin_device_context(state,context)!;
        w::WGPUSurface? candidate=surface::create(context.instance,state.window);
        if(catch error=candidate)
        {
            release_device_context(context);clear_device_aliases(state);
            if(error!=surface::SURFACE_FAILED)return error~;
            continue;
        }
        state.surface=candidate;
        w::WGPUSurfaceCapabilities caps=w::init_surface_capabilities();
        w::WGPUStatus status=w::wgpuSurfaceGetCapabilities(state.surface,context.adapter,&caps);
        bool compatible=status==w::STATUS_SUCCESS && caps.formatCount && caps.formatCount<=256 && caps.formats && caps.alphaModeCount && caps.alphaModes;
        if(compatible)
        {
            if(catch ignored=srgb_surface(caps.formats[:(sz)caps.formatCount]))compatible=false;
        }
        w::wgpuSurfaceCapabilitiesFreeMembers(caps);
        if(compatible)return true;
        w::wgpuSurfaceRelease(state.surface);state.surface={};
        release_device_context(context);clear_device_aliases(state);
    }
    return false;
}

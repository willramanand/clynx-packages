module device_recovery_checks;
import gpu @public,wgpu::raw @public,platform,platform::windowing @public,platform::window @public,input,image,ownership,std::io,libc;
alias w=module wgpu::raw;
excuse {EXPECTED_FAILURE}
fn void check(bool value,String message){if(!value){io::eprintfn("DEVICE RECOVERY FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void? reject_candidate(String stage){if(stage=="pipeline_created")return EXPECTED_FAILURE~;}
fn bool? present(gpu::RendererOwner owner,gpu::Quad[] quads)
{char[4] pixel={255,0,0,255};image::Page[1] pages={{1,1,pixel[..]}};return gpu::draw(owner,quads,{},{},pages[..]);}
fn void loss_cycle(gpu::PixelBackend backend,uint closing)
{
    gpu::RendererRegistry registry;gpu::RendererOwner[2] owners;
    windowing::Options options=windowing::options("GPUI hidden device recovery",48,48)!!;options.show=false;options.focus=false;
    owners[0]=gpu::open_backend_with_options(&registry,options,backend.backend,backend.factory)!!;
    owners[1]=gpu::open_backend_with_options(&registry,options,backend.backend,backend.factory)!!;
    gpu::State* first=gpu::state_for(owners[0])!!;gpu::State* second=gpu::state_for(owners[1])!!;
    gpu::DeviceContext* original=first.context;ulong original_id=original.identity;
    platform::window::Window a=first.window;platform::window::Window b=second.window;
    check(original==second.context&&original.references==2,"Actual hidden windows initially share one healthy device");
    gpu::Quad[2] quads={{.width=16,.height=16,.r=1,.a=1},
        {.x=16,.width=16,.height=16,.r=1,.g=1,.b=1,.a=1,.uw=1,.vh=1,.image_mode=1,.image_page=1}};
    check(present(owners[0],quads[..])!!&&present(owners[1],quads[..])!!&&first.extra_images[0].texture&&second.extra_images[0].texture,
        "Both original hidden surfaces present an independently uploaded lazy image page");
    gpu::Quad[65] grown;foreach(index,&quad:grown)*quad=quads[index%2];
    check(present(owners[0],grown[..])!!&&first.staging.len==128&&second.staging.len==64&&first.staging.ptr!=second.staging.ptr,
        "Shared-device windows own independent high-water CPU upload storage");
    gpu::Quad* prior_staging=first.staging.ptr;
    // Destroy the actual wgpu device, then inject the loss notification through
    // the production adapter. This pinned intentional-destroy entry does not
    // itself deliver the native error sink's hardware-loss callback.
    w::wgpuDeviceDestroy(original.device);
    gpu::device_lost(null,w::DEVICE_LOST_REASON_DESTROYED,{},original,null);
    check(original.lost.load()&&original.errors.load(),"Loss notification has its own mailbox for an actual destroyed device");
    check(@fault_is(gpu::recover_lost_device(first,&reject_candidate),EXPECTED_FAILURE),"Late replacement failure reports its original fault");
    check(first.context==original&&original.references==2&&!first.surface&&first.window.state==a.state,
        "Failed replacement keeps old context pins and exact native window while old surface retires");
    check(first.staging.ptr==prior_staging&&first.staging.len==128&&first.staging[64].r==1,
        "Failed replacement keeps original owning upload storage intact and retryable");
    check(!present(owners[0],quads[..])!!,"Successful recovery skips its interrupted frame");
    gpu::DeviceContext* replacement=first.context;
    check(replacement!=original&&replacement.identity>original_id&&original.references==1&&replacement.references==1,
        "First recovered window owns one new healthy context; untouched peer retains one old pin");
    check(gpu::state_for(owners[0])!!==first&&first.window.state==a.state&&first.window.thread==a.thread,
        "Recovery preserves renderer State address and native input/window identity");
    check(!first.staging.len&&!first.staging.ptr,"Successful recovery retires old upload storage before the replacement's first draw");
    check(present(owners[0],grown[..])!!&&first.extra_images[0].texture&&first.staging.len==128,
        "Retained scene recreates its lazy image page and high-water upload storage on replacement device");
    check(!present(owners[1],quads[..])!!&&second.context==replacement&&replacement.references==2&&second.window.state==b.state,
        "Second lost window recovers onto healthy shared device without replacing native window");
    check(!second.staging.len&&!second.staging.ptr,"Recovered peer has no alias to retired upload storage");
    check(present(owners[1],quads[..])!!&&second.extra_images[0].texture,"Recovered peer presents its own surface, buffers and lazy image page");
    check(second.staging.len==64&&first.staging.ptr!=second.staging.ptr,"Recovered peers own independent CPU upload storage");
    check(first.buffer!=second.buffer&&first.image_atlas!=second.image_atlas,"Recovery keeps all per-window GPU resources independent");
    check(gpu::window_state(owners[0])!!.visible==false&&gpu::window_state(owners[1])!!.active==false,
        "Recovery never shows or activates either hidden window");
    gpu::Quad* survivor_staging=closing?first.staging.ptr:second.staging.ptr;
    owners[closing].release()!!;
    check(replacement.references==1&&present(owners[1-closing],quads[..])!!,"Closing either recovered peer preserves survivor ownership");
    check((closing?first:second).staging.ptr==survivor_staging,"Closing either recovered peer preserves survivor upload storage");
    gpu::gpu_error(null,w::ERROR_TYPE_VALIDATION,{},replacement,null);
    check(!replacement.lost.load()&&@fault_is(present(owners[1-closing],quads[..]),gpu::RENDER_FAILED),
        "Ordinary validation errors remain fatal and never trigger recovery");
    owners[1-closing].release()!!;registry.close()!!;
    check(!gpu::device_contexts,"Final recovered owner retires both native and callback lifetimes");
}
fn int main(String[] args)
{
    gpu::PixelBackend backend;
    foreach(arg:args[1:args.len-1])
    {
        if(arg=="DX12"){backend.backend=w::BACKEND_TYPE_D3_D12;}
        else if(arg=="Vulkan"){backend.backend=w::BACKEND_TYPE_VULKAN;}
        else{return 2;}
    }
    gpu::Offscreen close_only;gpu::open_offscreen_backend(&close_only,16,16,backend)!!;close_only.close()!!;
    check(!gpu::device_contexts,"Offscreen close without drawing retires callback userdata with explicit callback mode");
    loss_cycle(backend,0);loss_cycle(backend,1);
    io::printn("DEVICE_RECOVERY passed: actual DeviceDestroy plus injected loss callback, staged failure retry, owning high-water upload storage, shared peers, native identity, close-either and generic-error separation");return 0;
}

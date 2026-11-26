module shared_device_checks;
import gpu @public,wgpu::raw @public,ui,image,platform,platform::windowing @public,ownership,std::io,libc;
alias w=module wgpu::raw;
excuse {EXPECTED_FAULT}
uint captures,channels;
fn void check(bool value,String message){if(!value){io::eprintfn("SHARED DEVICE FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void compare(gpu::Offscreen* device,ui::Scene* scene,bool red)
{
    char[16*16*4] bytes;
    device.capture(scene.paint(),bytes[..],{},scene.images.data()!!)!!;captures++;
    for(sz index=0;index<bytes.len;index++)
    {
        uint channel=(uint)(index%4);uint expected=channel==3 || (red?channel==0:channel==2)?255:0;
        check(bytes[index]==expected,"Independent image atlases retain exact red/blue bytes on one device");channels++;
    }
}
fn void offscreen(gpu::PixelBackend backend)
{
    for(uint closing=0;closing<2;closing++)
    {
        check(!gpu::device_contexts,"No retained device context before a new ownership cycle");
        gpu::Offscreen a,b;
        gpu::open_offscreen_device(&a,16,16,backend,true)!!;
        gpu::open_offscreen_device(&b,16,16,backend,true)!!;
        gpu::DeviceContext* context=a.state.context;ulong identity=context.identity;
        check(context==b.state.context && context.references==2 && a.state.device==b.state.device,"Two states explicitly own one device context");
        gpu::State* unbound=mem::new(gpu::State);unbound.thread=platform::thread_id();
        uint saved=context.references;context.references=uint::max;
        check(@fault_is(gpu::pin_device_context(unbound,context),ownership::CAPACITY) && !unbound.context,"Reference exhaustion rejects before attaching or wrapping");context.references=saved;
        uint thread=context.thread;context.thread++;
        check(@fault_is(gpu::pin_device_context(unbound,context),gpu::WRONG_THREAD) && context.references==2 && !unbound.context,"Thread admission rejects before reference mutation");context.thread=thread;
        w::WGPUBackendType other=backend.backend==w::BACKEND_TYPE_D3_D12?w::BACKEND_TYPE_VULKAN:w::BACKEND_TYPE_D3_D12;
        check(!gpu::matching_device_context(context,unbound,other,backend.factory),"Requested backend remains part of the reuse key");mem::free(unbound);
        check(a.state.buffer!=b.state.buffer && a.state.atlas!=b.state.atlas && a.state.image_atlas!=b.state.image_atlas && a.state.atlas_group!=b.state.atlas_group,"Buffers, masks, images and bindings remain per-state");
        gpu::Offscreen isolated;gpu::open_offscreen_backend(&isolated,16,16,backend)!!;
        check(isolated.state.context!=context && context.references==2,"Default offscreen constructor stays isolated");isolated.close()!!;
        gpu::PixelBackend disabled=backend;disabled.disable_subpixel=true;
        gpu::Offscreen restricted;gpu::open_offscreen_device(&restricted,16,16,disabled,true)!!;
        check(restricted.state.context!=context && !restricted.supports_subpixel()!!,"Feature policy never reuses an incompatible device");restricted.close()!!;
        ui::Scene* red=mem::new(ui::Scene);ui::Scene* blue=mem::new(ui::Scene);
        red.images.reset()!!;blue.images.reset()!!;
        image::Registry images;images.init()!!;char[4] red_pixel={255,0,0,255};char[4] blue_pixel={0,0,255,255};
        image::Owner r=image::rgba(&images,1,1,red_pixel[..])!!;image::Owner v=image::rgba(&images,1,1,blue_pixel[..])!!;
        red.sprite(r,{0,0,16,16})!!;blue.sprite(v,{0,0,16,16})!!;r.release()!!;v.release()!!;images.close()!!;
        compare(&a,red,true);compare(&b,blue,false);
        if(!closing){a.close()!!;check(context.references==1,"Closing first state preserves peer ownership");compare(&b,blue,false);b.close()!!;}
        else{b.close()!!;check(context.references==1,"Closing second state preserves first ownership");compare(&a,red,true);a.close()!!;}
        red.images.close()!!;blue.images.close()!!;mem::free(red);mem::free(blue);
        check(!gpu::device_contexts,"Last state retires callback storage and removes context from pool");
        gpu::Offscreen fresh;gpu::open_offscreen_device(&fresh,16,16,backend,true)!!;
        check(fresh.state.context.identity>identity,"Reopening uses a new monotonic context identity");fresh.close()!!;
    }
}
fn void? reject_pipeline(String stage){if(stage=="pipeline_created")return EXPECTED_FAULT~;}
gpu::RendererOwner* retired @private;
fn void? retire_during_attach(String stage)
{
    if(stage!="shared_device_attached")return;
    retired.release()!;return EXPECTED_FAULT~;
}
fn void hidden(gpu::PixelBackend backend)
{
    windowing::Options options=windowing::options("GPUI owned hidden device verification",64,64)!!;
    options.show=false;options.focus=false;
    for(uint closing=0;closing<2;closing++)
    {
        gpu::RendererRegistry registry;
        gpu::RendererOwner[2] owners;
        owners[0]=gpu::open_backend_with_options(&registry,options,backend.backend,backend.factory)!!;
        owners[1]=gpu::open_backend_with_options(&registry,options,backend.backend,backend.factory)!!;
        gpu::State* first=gpu::state_for(owners[0])!!;gpu::State* second=gpu::state_for(owners[1])!!;
        gpu::DeviceContext* context=first.context;
        check(context==second.context && context.references==2 && first.surface!=second.surface && first.buffer!=second.buffer,"Two actual hidden windows share only their device context");
        check(!gpu::window_state(owners[0])!!.visible && !gpu::window_state(owners[1])!!.active,"Native windows remain hidden/nonactivating");
        gpu::Quad[1] quad={{.width=16,.height=16,.r=1,.a=1}};
        check(gpu::draw(owners[0],quad[..])!! && gpu::draw(owners[1],quad[..])!!,"Each hidden surface presents through its own resources");
        check(@fault_is(gpu::open_backend_with_options(&registry,options,backend.backend,backend.factory,&reject_pipeline),EXPECTED_FAULT) && context.references==2,"Late candidate pipeline/observer failure releases only its own pin/resources");
        gpu::RendererRegistry* full=mem::new(gpu::RendererRegistry);gpu::RendererOwner[64] fillers;
        foreach(&filler:fillers)*filler=full.new({})!!;
        check(@fault_is(gpu::open_backend_with_options(full,options,backend.backend,backend.factory),ownership::CAPACITY) && context.references==2,"Owner admission failure after GPU initialization retires only the candidate");
        foreach(&filler:fillers)filler.release()!!;full.close()!!;mem::free(full);
        gpu::RendererOwner clone=owners[closing].clone()!!;owners[closing].release()!!;
        check(context.references==2 && gpu::draw(clone,quad[..])!!,"Explicit owner clone keeps the same State/context pin until its final lease retires");clone.release()!!;
        check(context.references==1 && gpu::draw(owners[1-closing],quad[..])!!,"Surviving window still presents after either peer closes");
        // Invoke the actual callback adapter after one State has been freed.
        gpu::gpu_error(null,w::ERROR_TYPE_VALIDATION,{},context,null);
        check(gpu::errors(owners[1-closing])!!==1 && gpu::draw(owners[1-closing],quad[..])!!,"Callback mailbox survives origin State; the recorded error never latches the surviving window");
        gpu::RendererOwner healthy=gpu::open_backend_with_options(&registry,options,backend.backend,backend.factory)!!;
        check(gpu::state_for(healthy)!!.context!=context && !gpu::errors(healthy)!!,"A context with recorded errors is not offered to new windows");healthy.release()!!;
        owners[1-closing].release()!!;registry.close()!!;
        check(!gpu::device_contexts,"All native device owners retire after close-either case");
    }
    gpu::RendererRegistry registry;gpu::RendererOwner root=gpu::open_backend_with_options(&registry,options,backend.backend,backend.factory)!!;
    retired=&root;
    check(@fault_is(gpu::open_backend_with_options(&registry,options,backend.backend,backend.factory,&retire_during_attach),EXPECTED_FAULT) && !gpu::device_contexts,"Pinned candidate survives observer retirement of original window, then releases last owner on fault");
    retired=null;registry.close()!!;
    io::printn("SHARED_NATIVE passed: hidden close-either, surface/resource isolation, callback lifetime, error-admission policy and construction rollback");
}
fn int main(String[] args)
{
    gpu::PixelBackend backend;bool native;
    foreach(arg:args[1:args.len-1])
    {
        if(arg=="DX12"){backend.backend=w::BACKEND_TYPE_D3_D12;}
        else if(arg=="Vulkan"){backend.backend=w::BACKEND_TYPE_VULKAN;}
        else if(arg=="--hidden"){native=true;}
        else{return 2;}
    }
    offscreen(backend);if(native)hidden(backend);
    io::printfn("SHARED_GPU_RESULT captures=%d channels=%d mismatches=0",captures,channels);return 0;
}

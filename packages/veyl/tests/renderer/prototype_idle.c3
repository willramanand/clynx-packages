// Bounded hidden-window observation; not visible-compositor qualification.
module waypoint;
import gpui @public,gpu @public,ui,ui::elements @public,text,image,input;
import gpui::desktop,gpui::desktop::modal,platform::windowing,std::io,wgpu::raw @public;
extern fn int process_snapshot(ulong* values,uint count) @cname("prototype_process_snapshot") @private;
extern fn wgpu::raw::WGPUInstance dx12_instance() @cname("prototype_dx12_instance") @private;
extern fn wgpu::raw::WGPUInstance vulkan_instance() @cname("prototype_vulkan_instance") @private;
extern fn wgpu::raw::WGPUInstance all_instance() @cname("prototype_all_instance") @private;
fn void? memory_stage(String name) @private
{
    ulong[4] values;
    if(!process_snapshot(&values[0],4))return gpu::INITIALIZATION_FAILED~;
    io::printfn("MEMORY_STAGE {\"stage\":\"%s\",\"tick_ms\":%d,\"cpu_100ns\":%d,\"working_set_bytes\":%d,\"private_bytes\":%d}",name,values[0],values[1],values[2],values[3]);
    io::stdout().flush()!;
}
fn void? fail_preferred_device(String name) @private
{
    memory_stage(name)!;
    if(name=="device_created")return gpu::INITIALIZATION_FAILED~;
}
fn void? idle_probe(wgpu::raw::WGPUBackendType backend,gpu::InstanceFactory factory,bool preferred=false,bool fail_device=false)
{
    memory_stage("before_session")!;
    io::printfn("MEMORY_COMPONENTS {\"session\":%d,\"app\":%d,\"tree_state\":%d,\"scene\":%d,\"text_atlas\":%d,\"image_atlas\":%d,\"renderer_state\":%d,\"input_batch\":%d}",Session::size,gpui::App::size,ui::elements::State::size,ui::Scene::size,text::Atlas::size,image::Atlas::size,gpu::State::size,input::Batch::size);
    Session* session=mem::new(Session);defer mem::free(session);session.init(false)!;defer session.dispose();
    memory_stage("session_initialized")!;
    gpu::RendererRegistry registry;windowing::Options options=windowing::options("GPUI hidden idle observation",1160,780)!;options.show=false;options.focus=false;
    gpu::RendererOwner renderer=preferred?gpu::open_preferred_with_options(&registry,options,gpu::BackendPreference.WINDOWS_D3D12_FIRST,&memory_stage,fail_device?&fail_preferred_device:null)!:gpu::open_backend_with_options(&registry,options,backend,factory,&memory_stage)!;
    defer {if(renderer.registry)renderer.release()!!;registry.close()!!;}session.renderer=renderer;
    memory_stage("gpu_opened")!;
    wgpu::raw::WGPUAdapterInfo info=wgpu::raw::init_adapter_info();
    if(wgpu::raw::wgpuAdapterGetInfo(gpu::state_for(renderer)!.adapter,&info)!=wgpu::raw::STATUS_SUCCESS)return gpu::INITIALIZATION_FAILED~;
    bool matched=backend==wgpu::raw::BACKEND_TYPE_UNDEFINED||info.backendType==backend;
    io::printfn("ADAPTER {\"backend\":%d,\"adapter_type\":%d,\"vendor_id\":%d,\"device_id\":%d}",info.backendType,info.adapterType,info.vendorID,info.deviceID);
    wgpu::raw::wgpuAdapterInfoFreeMembers(info);
    if(!matched)return gpu::INITIALIZATION_FAILED~;
    windowing::State state=gpu::window_state(renderer)!;
    if(state.visible||state.active)return gpu::INVALID_SCENE~;
    session.monitor_scale(state.scale,{state.bounds.width,state.bounds.height})!;(void)session.refresh()!;
    memory_stage("first_composed")!;
    session.presented(gpu::draw(renderer,session.tree.quads()!,session.tree.text_pixels()!,session.tree.image_pixels()!)!)!;
    memory_stage("first_presented")!;
    input::Batch* batch=mem::new(input::Batch);defer mem::free(batch);
    // Drain creation work before beginning the observation interval.
    for(uint i=0;i<4;i++)
    {
        (void)modal::poll{Session}(&session.app,renderer,batch,session,&prepare_native_modal,false,0)!;
        if(batch.dirty)session.app.invalidate()!;
        (void)session.refresh()!;
    }
    uint frames=session.frames;uint polls,rapid,batches,events,redraws,zero_waits;
    io::printn("IDLE_READY");io::stdout().flush()!;
    ulong start=gpu::ticks();
    while(gpu::ticks()-start<7000)
    {
        uint wait=session.app.wait_ms(250)!;if(!wait)zero_waits++;
        ulong before=gpu::ticks();
        desktop::ModalResult result=modal::poll{Session}(&session.app,renderer,batch,session,&prepare_native_modal,true,wait)!;
        polls++;if(gpu::ticks()-before<5)rapid++;
        if(!result.alive || result.repaint_error)return gpu::RENDER_FAILED~;
        if(batch.count||batch.dirty)batches++;events+=batch.count;
        if(batch.dirty)session.app.invalidate()!;
        foreach(event:batch.events()!)
        {
            bool consumed;(void)session.handle(event,&consumed)!;
            if(event.key_ticket.present())gpu::key_decision(renderer,event.key_ticket,consumed)!;
        }
        if(session.refresh()!)redraws++;
        (void)gpu::text_input(renderer,session.tree.text_input(session.controller.composing)!)!;
    }
    state=gpu::window_state(renderer)!;
    if(state.visible||state.active||gpu::errors(renderer)!)return gpu::RENDER_FAILED~;
    memory_stage("settled_idle")!;
    io::printfn("IDLE_RESULT {\"elapsed_ms\":%d,\"polls\":%d,\"rapid_polls_under_5ms\":%d,\"input_batches\":%d,\"events\":%d,\"redraws\":%d,\"frames\":%d,\"zero_waits\":%d,\"visible\":false,\"active\":false}",gpu::ticks()-start,polls,rapid,batches,events,redraws,session.frames-frames,zero_waits);
    io::stdout().flush()!;
    renderer.release()!;session.renderer={};memory_stage("renderer_released")!;
    session.dispose();memory_stage("session_released")!;
}
fn int main(String[] args)
{
    wgpu::raw::WGPUBackendType backend=wgpu::raw::BACKEND_TYPE_UNDEFINED;
    gpu::InstanceFactory factory;
    bool preferred,fail_device;
    if(args.len==2 && args[1]=="--dx12"){backend=wgpu::raw::BACKEND_TYPE_D3_D12;}
    else if(args.len==2 && args[1]=="--vulkan"){backend=wgpu::raw::BACKEND_TYPE_VULKAN;}
    else if(args.len==2 && args[1]=="--dx12-only"){backend=wgpu::raw::BACKEND_TYPE_D3_D12;factory=&dx12_instance;}
    else if(args.len==2 && args[1]=="--vulkan-only"){backend=wgpu::raw::BACKEND_TYPE_VULKAN;factory=&vulkan_instance;}
    else if(args.len==2 && args[1]=="--all-empty-flags"){factory=&all_instance;}
    else if(args.len==2 && args[1]=="--d3d12-first"){preferred=true;}
    else if(args.len==2 && args[1]=="--d3d12-fallback"){preferred=true;fail_device=true;}
    else if(args.len!=1){return 2;}
    if(catch error=idle_probe(backend,factory,preferred,fail_device)){io::eprintfn("Idle probe failed: %s",error);return 1;}return 0;
}

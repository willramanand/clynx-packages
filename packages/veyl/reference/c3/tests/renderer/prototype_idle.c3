// Bounded hidden Host workbench observation; not visible-compositor qualification.
module waypoint;
import gpui @public,gpu @public,ui,ui::elements @public,text,image,input;
import gpui::desktop @public,platform::desktop @public,platform::windowing,std::io,wgpu::raw @public,ui::windows @public;
extern fn int process_snapshot(ulong* values,uint count) @cname("prototype_process_snapshot") @private;
extern fn wgpu::raw::WGPUInstance dx12_instance() @cname("prototype_dx12_instance") @private;
extern fn wgpu::raw::WGPUInstance vulkan_instance() @cname("prototype_vulkan_instance") @private;
extern fn wgpu::raw::WGPUInstance all_instance() @cname("prototype_all_instance") @private;
struct IdleRig
{
    platform::desktop::Target*[2] targets;platform::desktop::Driver base;
    wgpu::raw::WGPUBackendType backend;gpu::InstanceFactory factory;
    bool preferred,fail_device,isolated;uint opened,closed,device_attempts,current;
}
IdleRig* measuring @private;
fn void? memory_stage(String name) @private
{
    if(measuring && name=="device_created")measuring.device_attempts++;
    ulong[4] values;
    if(!process_snapshot(&values[0],4))return gpu::INITIALIZATION_FAILED~;
    io::printfn("MEMORY_STAGE {\"stage\":\"%s\",\"window\":%d,\"tick_ms\":%d,\"cpu_100ns\":%d,\"working_set_bytes\":%d,\"private_bytes\":%d}",name,measuring?measuring.current:0,values[0],values[1],values[2],values[3]);
    io::stdout().flush()!;
}
fn void? fail_preferred_device(String name) @private
{memory_stage(name)!;if(name=="device_created")return gpu::INITIALIZATION_FAILED~;}
fn void*? idle_open_options(void* user,windowing::Options options) @private
{
    IdleRig* rig=user;
    if(!rig.opened)memory_stage("session_initialized")!;
    rig.current=rig.opened+1;
    if(options.show || options.focus)return gpu::INVALID_SCENE~;
    platform::desktop::Target* target=mem::new(platform::desktop::Target);defer catch mem::free(target);
    target.renderer=rig.preferred?gpu::open_preferred_with_options(&target.registry,options,gpu::BackendPreference.WINDOWS_D3D12_FIRST,&memory_stage,rig.fail_device?&fail_preferred_device:null,!rig.isolated)!:gpu::open_backend_with_options(&target.registry,options,rig.backend,rig.factory,&memory_stage,!rig.isolated)!;
    rig.targets[rig.opened++]=target;return target;
}
fn void*? idle_open(void* user,String title,uint width,uint height) @private
{windowing::Options options=windowing::options(title,width,height)!;options.show=false;options.focus=false;return idle_open_options(user,options);}
fn void idle_close(void* user,void* value) @private
{
    IdleRig* rig=user;
    foreach(&target:rig.targets)if(*target==value)*target=null;
    rig.base.close(rig.base.user,value);rig.closed++;
}
fn void? inspect_adapters(IdleRig* rig) @private
{
    foreach(index,target:rig.targets)
    {
        if(!target)return gpu::INVALID_SCENE~;
        wgpu::raw::WGPUAdapterInfo info=wgpu::raw::init_adapter_info();
        if(wgpu::raw::wgpuAdapterGetInfo(gpu::state_for(target.renderer)!.adapter,&info)!=wgpu::raw::STATUS_SUCCESS)return gpu::INITIALIZATION_FAILED~;
        bool matched=rig.backend==wgpu::raw::BACKEND_TYPE_UNDEFINED || info.backendType==rig.backend;
        io::printfn("ADAPTER {\"window\":%d,\"backend\":%d,\"adapter_type\":%d,\"vendor_id\":%d,\"device_id\":%d,\"context_identity\":%d}",index+1,info.backendType,info.adapterType,info.vendorID,info.deviceID,gpu::state_for(target.renderer)!.context.identity);
        wgpu::raw::wgpuAdapterInfoFreeMembers(info);if(!matched)return gpu::INITIALIZATION_FAILED~;
    }
}
fn uint? live_devices(IdleRig* rig) @private
{
    if(rig.opened!=2 || !rig.targets[0] || !rig.targets[1])return gpu::INVALID_SCENE~;
    return gpu::state_for(rig.targets[0].renderer)!.context==gpu::state_for(rig.targets[1].renderer)!.context?1:2;
}
fn void? require_hidden(Session* session,IdleRig* rig) @private
{
    ui::windows::AnyWindowHandle[2] handles={session.window,session.inspector};
    foreach(window:handles){windowing::State state=session.desktop.window_state(window)!;if(state.visible || state.active)return gpu::INVALID_SCENE~;}
    foreach(target:rig.targets)if(!target || gpu::errors(target.renderer)!)return gpu::RENDER_FAILED~;
}
fn void? idle_input(Session* session,desktop::RoutedBatch* batch) @private
{
    foreach(index,event:batch.input.events()!)
    {
        bool consumed;
        if(ui::windows::consumer_event(event.kind)){(void)session.route_key(event,&consumed,batch,(uint)index)!;}
        else if(batch.window.id.equals(session.window.id)){(void)session.handle(event,&consumed,true)!;}
        else{ui::Action action=batch.window.dispatch(event)!;if(action)session.action(action)!;}
    }
}
fn void? idle_probe(wgpu::raw::WGPUBackendType backend,gpu::InstanceFactory factory,bool preferred=false,bool fail_device=false,bool isolated=false)
{
    memory_stage("before_session")!;
    IdleRig rig={.base=platform::desktop::system_driver(),.backend=backend,.factory=factory,.preferred=preferred,.fail_device=fail_device,.isolated=isolated};measuring=&rig;defer measuring=null;
    platform::desktop::Driver driver=rig.base;driver.user=&rig;driver.open=&idle_open;driver.close=&idle_close;
    platform::desktop::WindowServices services=platform::desktop::system_window_services();services.open=&idle_open_options;
    Session* session=mem::new(Session);defer mem::free(session);session.init(false,&driver,&services)!;defer session.dispose();
    uint devices=live_devices(&rig)!;
    io::printfn("MEMORY_COMPONENTS {\"session\":%d,\"app\":%d,\"tree_state\":%d,\"scene\":%d,\"text_atlas\":%d,\"image_atlas\":%d,\"renderer_state\":%d,\"renderer_quad_bytes\":%d,\"input_batch\":%d,\"window_count\":2,\"live_gpu_devices\":%d}",Session::size,gpui::App::size,ui::elements::State::size,ui::Scene::size,text::Atlas::size,image::Atlas::size,gpu::State::size,gpu::Quad::size,input::Batch::size,devices);
    rig.current=0;memory_stage("gpu_opened")!;inspect_adapters(&rig)!;require_hidden(session,&rig)!;
    (void)session.refresh()!;memory_stage("first_composed")!;
    if(session.desktop.draw()! != 2)return gpu::RENDER_FAILED~;memory_stage("first_presented")!;
    desktop::RoutedBatch* batch=mem::new(desktop::RoutedBatch);defer mem::free(batch);
    for(uint i=0;i<16;i++)
    {
        desktop::Step step=session.desktop.next(batch,false)!;
        (void)session.runtime.poll_events()!;
        if(step==desktop::Step.INPUT){idle_input(session,batch)!;}
        else if(step==desktop::Step.CLOSED || step==desktop::Step.EMPTY){return gpu::INVALID_SCENE~;}
        (void)session.refresh()!;(void)session.desktop.draw()!;
    }
    require_hidden(session,&rig)!;
    foreach(index,target:rig.targets)
    {
        gpu::State* state=gpu::state_for(target.renderer)!;
        io::printfn("RENDERER_STAGING {\"window\":%d,\"capacity\":%d,\"bytes\":%d}",index+1,state.staging.len,state.staging.len*gpu::Quad::size);
    }
    uint frames=session.frames;uint polls,rapid,batches,events,redraws,zero_waits;
    io::printn("IDLE_READY");io::stdout().flush()!;ulong start=gpu::ticks();
    while(gpu::ticks()-start<7000)
    {
        uint wait=session.app.wait_ms(250)!;if(!wait)zero_waits++;
        ulong before=gpu::ticks();desktop::Step step=session.desktop.next(batch,true,wait)!;polls++;if(gpu::ticks()-before<5)rapid++;
        (void)session.runtime.poll_events()!;
        if(step==desktop::Step.CLOSED || step==desktop::Step.EMPTY)return gpu::RENDER_FAILED~;
        if(step==desktop::Step.INPUT){batches++;events+=batch.input.count;idle_input(session,batch)!;}
        if(session.refresh()!)redraws++;
        (void)session.desktop.sync_text_input(session.window,session.controller.composing)!;
        if(session.desktop.draw()!)return gpu::RENDER_FAILED~;
    }
    require_hidden(session,&rig)!;memory_stage("settled_idle")!;
    io::printfn("IDLE_RESULT {\"elapsed_ms\":%d,\"polls\":%d,\"rapid_polls_under_5ms\":%d,\"input_batches\":%d,\"events\":%d,\"redraws\":%d,\"frames\":%d,\"zero_waits\":%d,\"window_count\":%d,\"live_gpu_devices\":%d,\"device_creation_attempts\":%d,\"visible\":false,\"active\":false}",gpu::ticks()-start,polls,rapid,batches,events,redraws,session.frames-frames,zero_waits,rig.opened,live_devices(&rig)!,rig.device_attempts);
    io::stdout().flush()!;
    session.desktop.close()!;session.desktop_ready=false;session.tree=null;session.tree_ready=false;
    if(rig.closed!=2)return gpu::INVALID_SCENE~;memory_stage("host_released")!;
    session.dispose();memory_stage("session_released")!;
}
fn int main(String[] args)
{
    wgpu::raw::WGPUBackendType backend=wgpu::raw::BACKEND_TYPE_UNDEFINED;
    gpu::InstanceFactory factory;
    bool preferred,fail_device,isolated,selected;
    foreach(arg:args[1:args.len-1])
    {
        if(arg=="--isolated"){if(isolated)return 2;isolated=true;continue;}
        if(selected)return 2;selected=true;
        if(arg=="--dx12"){backend=wgpu::raw::BACKEND_TYPE_D3_D12;}
        else if(arg=="--vulkan"){backend=wgpu::raw::BACKEND_TYPE_VULKAN;}
        else if(arg=="--dx12-only"){backend=wgpu::raw::BACKEND_TYPE_D3_D12;factory=&dx12_instance;}
        else if(arg=="--vulkan-only"){backend=wgpu::raw::BACKEND_TYPE_VULKAN;factory=&vulkan_instance;}
        else if(arg=="--all-empty-flags"){factory=&all_instance;}
        else if(arg=="--d3d12-first"){preferred=true;}
        else if(arg=="--d3d12-fallback"){preferred=true;fail_device=true;}
        else{return 2;}
    }
    if(catch error=idle_probe(backend,factory,preferred,fail_device,isolated)){io::eprintfn("Idle probe failed: %s",error);return 1;}return 0;
}

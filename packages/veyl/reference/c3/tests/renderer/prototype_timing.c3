// Bounded hidden production Session/Host timing observation, not display latency.
module waypoint;
import gpui @public,gpu @public,ui,ui::elements @public,text,image,input;
import gpui::desktop @public,platform::desktop @public,platform::windowing,std::io,wgpu::raw @public,ui::windows @public;
import std::time,std::time::clock;
extern fn wgpu::raw::WGPUInstance dx12_instance() @cname("prototype_dx12_instance") @private;
extern fn wgpu::raw::WGPUInstance vulkan_instance() @cname("prototype_vulkan_instance") @private;
struct TimingRig
{
    platform::desktop::Target*[2] targets;platform::desktop::Driver base;
    wgpu::raw::WGPUBackendType backend;gpu::InstanceFactory factory;
    bool preferred;uint opened,closed;ulong first_accepted;
}
struct TimingSample {ulong build_layout_ns,host_submit_accept_ns,total_ns;uint accepted;}
fn ulong timestamp() @private => (ulong)clock::now();
fn void*? timing_open_options(void* user,windowing::Options options) @private
{
    TimingRig* rig=user;
    if(options.show || options.focus || rig.opened>=2)return gpu::INVALID_SCENE~;
    platform::desktop::Target* target=mem::new(platform::desktop::Target);defer catch mem::free(target);
    target.renderer=rig.preferred?gpu::open_preferred_with_options(&target.registry,options,gpu::BackendPreference.WINDOWS_D3D12_FIRST)!:gpu::open_backend_with_options(&target.registry,options,rig.backend,rig.factory)!;
    rig.targets[rig.opened++]=target;return target;
}
fn void*? timing_open(void* user,String title,uint width,uint height) @private
{windowing::Options options=windowing::options(title,width,height)!;options.show=false;options.focus=false;return timing_open_options(user,options);}
fn void timing_close(void* user,void* value) @private
{
    TimingRig* rig=user;
    foreach(&target:rig.targets)if(*target==value)*target=null;
    rig.base.close(rig.base.user,value);rig.closed++;
}
// Observe only the production backend return, without GPU completion waits.
fn bool? timing_draw(void* user,void* target,gpu::Quad[] quads,char[] text,char[] images) @private
{
    TimingRig* rig=user;bool accepted=rig.base.draw(rig.base.user,target,quads,text,images)!;
    if(accepted && !rig.first_accepted)rig.first_accepted=timestamp();return accepted;
}
fn bool? timing_draw_pages(void* user,void* target,gpu::Quad[] quads,char[] text,char[] images,image::Page[] pages) @private
{
    TimingRig* rig=user;bool accepted=rig.base.draw_pages(rig.base.user,target,quads,text,images,pages)!;
    if(accepted && !rig.first_accepted)rig.first_accepted=timestamp();return accepted;
}
fn void? timing_hidden(Session* session,TimingRig* rig) @private
{
    ui::windows::AnyWindowHandle[2] handles={session.window,session.inspector};
    foreach(window:handles){windowing::State state=session.desktop.window_state(window)!;if(state.visible || state.active){io::eprintfn("TIMING_FAILURE phase=hidden_check visible=%s active=%s",state.visible,state.active);return gpu::INVALID_SCENE~;}}
    foreach(target:rig.targets)if(!target || gpu::errors(target.renderer)!)return gpu::RENDER_FAILED~;
}
fn void? timing_adapters(TimingRig* rig) @private
{
    foreach(index,target:rig.targets)
    {
        if(!target)return gpu::INVALID_SCENE~;
        wgpu::raw::WGPUAdapterInfo info=wgpu::raw::init_adapter_info();
        if(wgpu::raw::wgpuAdapterGetInfo(gpu::state_for(target.renderer)!.adapter,&info)!=wgpu::raw::STATUS_SUCCESS)return gpu::INITIALIZATION_FAILED~;
        defer wgpu::raw::wgpuAdapterInfoFreeMembers(info);
        if(rig.backend!=wgpu::raw::BACKEND_TYPE_UNDEFINED && info.backendType!=rig.backend)return gpu::INITIALIZATION_FAILED~;
        io::printfn("ADAPTER {\"window\":%d,\"backend\":%d,\"adapter_type\":%d,\"vendor_id\":%d,\"device_id\":%d,\"context_identity\":%d}",index+1,info.backendType,info.adapterType,info.vendorID,info.deviceID,gpu::state_for(target.renderer)!.context.identity);
        if(info.device.length>4096 || info.description.length>4096)return gpu::INITIALIZATION_FAILED~;
        String device=info.device.data?(String)info.device.data[:(sz)info.device.length]:"";
        String description=info.description.data?(String)info.description.data[:(sz)info.description.length]:"";
        io::printfn("ADAPTER_TEXT %d\t%s\t%s",index+1,device,description);
    }
}
fn void? timing_native_input(Session* session,desktop::RoutedBatch* batch) @private
{
    foreach(index,event:batch.input.events()!)
    {
        bool consumed;
        if(ui::windows::consumer_event(event.kind)){(void)session.route_key(event,&consumed,batch,(uint)index)!;}
        else if(batch.window.id.equals(session.window.id)){(void)session.handle(event,&consumed,true)!;}
        else{ui::Action action=batch.window.dispatch(event)!;if(action)session.action(action)!;}
    }
}
fn void timing_rows(String phase,TimingSample[] samples) @private
{
    foreach(index,row:samples)io::printfn("TIMING_SAMPLE {\"phase\":\"%s\",\"index\":%d,\"cpu_build_layout_ns\":%d,\"cpu_host_submit_accept_ns\":%d,\"total_ns\":%d,\"accepted_presentations\":%d}",phase,index,row.build_layout_ns,row.host_submit_accept_ns,row.total_ns,row.accepted);
}
fn void? timing_probe(wgpu::raw::WGPUBackendType backend,gpu::InstanceFactory factory,bool preferred) @private
{
    TimingRig rig={.base=platform::desktop::system_driver(),.backend=backend,.factory=factory,.preferred=preferred};
    platform::desktop::Driver driver=rig.base;driver.user=&rig;driver.open=&timing_open;driver.close=&timing_close;driver.draw=&timing_draw;driver.draw_pages=&timing_draw_pages;
    platform::desktop::WindowServices services=platform::desktop::system_window_services();services.open=&timing_open_options;
    Session* session=mem::new(Session);defer mem::free(session);
    ulong start=timestamp();session.init(false,&driver,&services)!;defer session.dispose();
    ulong initialized=timestamp();(void)session.refresh()!;ulong composed=timestamp();
    uint initial=session.desktop.draw()!;ulong presented=timestamp();
    if(initial!=2 || rig.opened!=2 || rig.first_accepted<start || rig.first_accepted>presented)return gpu::RENDER_FAILED~;
    io::printfn("TIMING_STARTUP {\"session_init_ns\":%d,\"first_cpu_build_layout_ns\":%d,\"first_cpu_host_submit_accept_ns\":%d,\"session_start_to_first_accepted_ns\":%d,\"session_start_to_both_accepted_ns\":%d,\"accepted_presentations\":%d}",initialized-start,composed-initialized,presented-composed,rig.first_accepted-start,presented-start,initial);
    timing_adapters(&rig)!;timing_hidden(session,&rig)!;
    // The timed steady workload deliberately selects the real reduced-motion preference.
    Model value=session.model.read(&session.app)!;value.reduced_motion=true;session.publish(value)!;(void)session.refresh()!;(void)session.desktop.draw()!;
    desktop::RoutedBatch* batch=mem::new(desktop::RoutedBatch);defer mem::free(batch);
    for(uint i=0;i<16;i++)
    {
        desktop::Step step=session.desktop.next(batch,false)!;(void)session.runtime.poll_events()!;
        if(step==desktop::Step.INPUT){timing_native_input(session,batch)!;}
        else if(step==desktop::Step.CLOSED || step==desktop::Step.EMPTY)return gpu::INVALID_SCENE~;
        (void)session.refresh()!;(void)session.desktop.draw()!;
    }
    const uint WARMUP=8;const uint SAMPLES=32;
    TimingSample[SAMPLES] frames,interactions;
    for(uint i=0;i<WARMUP+SAMPLES;i++)
    {
        ulong before=timestamp();if(!session.refresh(true)!)return gpu::RENDER_FAILED~;ulong built=timestamp();
        uint accepted=session.desktop.draw()!;ulong after=timestamp();
        if(accepted!=2){io::eprintfn("TIMING_FAILURE phase=forced_frame index=%d accepted=%d",i,accepted);return gpu::RENDER_FAILED~;}
        if(i>=WARMUP)frames[i-WARMUP]={built-before,after-built,after-before,accepted};
    }
    // Copied commands are local values routed by the production Session/Window key path.
    // They never enter the OS input queue or target another application's window.
    for(uint i=0;i<WARMUP+SAMPLES;i++)
    {
        Skin expected=i%2==0?Skin.COPPER:Skin.GLACIER;bool consumed;
        input::Event event={.kind=input::Kind.KEY_DOWN,.key=input::Key.F6};
        ulong before=timestamp();(void)session.handle(event,&consumed)!;ulong built=timestamp();
        uint accepted=session.desktop.draw()!;ulong after=timestamp();
        if(!consumed || session.model.read(&session.app)!.skin!=expected || accepted!=2){io::eprintfn("TIMING_FAILURE phase=synthetic_theme_toggle index=%d consumed=%s skin=%d expected=%d accepted=%d logical_active=%s",i,consumed,(uint)session.model.read(&session.app)!.skin,(uint)expected,accepted,session.tree.state.window_active);return gpu::RENDER_FAILED~;}
        if(i>=WARMUP)interactions[i-WARMUP]={built-before,after-built,after-before,accepted};
    }
    timing_hidden(session,&rig)!;
    timing_rows("forced_frame",frames[..]);timing_rows("synthetic_theme_toggle",interactions[..]);
    uint idle_frames=session.frames;uint idle_draws,idle_redraws;
    ulong idle_start=timestamp();
    for(uint i=0;i<4;i++)
    {
        desktop::Step step=session.desktop.next(batch,true,25)!;(void)session.runtime.poll_events()!;
        if(step==desktop::Step.INPUT){timing_native_input(session,batch)!;}
        else if(step==desktop::Step.CLOSED || step==desktop::Step.EMPTY)return gpu::INVALID_SCENE~;
        if(session.refresh()!)idle_redraws++;idle_draws+=session.desktop.draw()!;
    }
    if(idle_redraws || idle_draws || session.frames!=idle_frames){io::eprintfn("TIMING_FAILURE phase=settled_idle redraws=%d draws=%d frames=%d",idle_redraws,idle_draws,session.frames-idle_frames);return gpu::RENDER_FAILED~;}
    io::printfn("TIMING_IDLE {\"elapsed_ns\":%d,\"polls\":4,\"redraws\":%d,\"accepted_presentations\":%d}",timestamp()-idle_start,idle_redraws,idle_draws);
    timing_hidden(session,&rig)!;
    ulong teardown_start=timestamp();session.desktop.close()!;session.desktop_ready=false;session.tree=null;session.tree_ready=false;
    if(rig.closed!=2 || rig.targets[0] || rig.targets[1]){io::eprintfn("TIMING_FAILURE phase=teardown closed=%d target0=%s target1=%s",rig.closed,rig.targets[0]!=null,rig.targets[1]!=null);return gpu::INVALID_SCENE~;}
    session.dispose();
    io::printfn("TIMING_RESULT {\"warmup_per_phase\":%d,\"samples_per_phase\":%d,\"window_count\":%d,\"closed_windows\":%d,\"teardown_ns\":%d,\"visible\":false,\"active\":false}",WARMUP,SAMPLES,rig.opened,rig.closed,timestamp()-teardown_start);
    io::stdout().flush()!;
}
fn int main(String[] args)
{
    wgpu::raw::WGPUBackendType backend=wgpu::raw::BACKEND_TYPE_UNDEFINED;gpu::InstanceFactory factory;bool preferred=true;
    if(args.len>2)return 2;
    if(args.len==2)
    {
        preferred=false;
        switch(args[1])
        {
            case "--dx12":backend=wgpu::raw::BACKEND_TYPE_D3_D12;
            case "--vulkan":backend=wgpu::raw::BACKEND_TYPE_VULKAN;
            case "--dx12-only":backend=wgpu::raw::BACKEND_TYPE_D3_D12;factory=&dx12_instance;
            case "--vulkan-only":backend=wgpu::raw::BACKEND_TYPE_VULKAN;factory=&vulkan_instance;
            case "--auto":preferred=false;
            case "--d3d12-first":preferred=true;
            default:return 2;
        }
    }
    if(catch error=timing_probe(backend,factory,preferred)){io::eprintfn("Timing probe failed: %s",error);return 1;}return 0;
}


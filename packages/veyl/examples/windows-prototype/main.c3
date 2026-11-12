module waypoint;
import libc, gpu, gpui::desktop,gpui::desktop::modal, platform::windowing, std::io;
fn void? run_native()
{
    Session* session=mem::new(Session);defer mem::free(session);session.init(false)!;defer session.dispose();
    gpu::RendererRegistry registry;
    platform::windowing::Options options=platform::windowing::options("Waypoint / Glacier | GPUI C3",1160,780)!;
    options.close_requests=true;options.min_width=440;options.min_height=520;options.show=false;
    gpu::RendererOwner renderer=gpu::open_with_options(&registry,options,gpu::BackendPreference.WINDOWS_D3D12_FIRST)!;defer renderer.release()!!;session.renderer=renderer;
    platform::windowing::State initial=gpu::window_state(renderer)!;
    gpu::resize_window(renderer,(uint)(1160*initial.scale),(uint)(780*initial.scale))!;
    initial=gpu::window_state(renderer)!;
    session.monitor_scale(initial.scale,{initial.bounds.width,initial.bounds.height})!;
    gpu::Input* batch=mem::new(gpu::Input);defer mem::free(batch);
    (void)session.refresh()!;
    session.presented(gpu::draw(renderer,session.tree.quads()!,session.tree.text_pixels()!,session.tree.image_pixels()!)!)!;
    gpu::window_command(renderer,platform::windowing::Command.SHOW)!;
    gpu::window_command(renderer,platform::windowing::Command.ACTIVATE)!;
    while(true)
    {
        desktop::ModalResult polled=modal::poll{Session}(&session.app,renderer,batch,session,&prepare_native_modal,true,session.app.wait_ms(uint::max)!)!;
        // Fatal preparation errors follow ordinary app cleanup. No second poll
        // can overwrite this captured batch or its pending key decision.
        if(polled.repaint_error)return polled.repaint_error~;
        if(!polled.alive)break;
        platform::windowing::State state=gpu::window_state(renderer)!;
        if(!state.minimized && state.bounds.width && state.bounds.height && session.scale!=state.scale)
        {
            session.monitor_scale(state.scale,{state.bounds.width,state.bounds.height})!;
            // Rebuild before any copied pointer/key in this native batch can
            // query editor/hit geometry from the previous monitor density.
            (void)session.refresh()!;
        }
        if(state.close_request.present()){gpu::decide_window_close(renderer,state.close_request,true)!;break;}
        if(session.maximized!=state.maximized || session.fullscreen!=state.fullscreen){session.maximized=state.maximized;session.fullscreen=state.fullscreen;session.app.invalidate()!;}
        if(batch.dirty)session.app.invalidate()!;
        bool quit=false;
        foreach(event:batch.events()!)
        {
            bool consumed=false;quit=session.handle(event,&consumed)!;
            if(event.key_ticket.present())gpu::key_decision(renderer,event.key_ticket,consumed)!;
            if(quit || session.quit){quit=true;break;}
        }
        if(quit)break;
        bool repaint=session.refresh()!;
        // Event handlers may have already rebuilt the scene before the batch
        // ends; presenting the committed scene is independent of rebuilding it.
        if(repaint || batch.dirty || batch.count)session.presented(gpu::draw(renderer,session.tree.quads()!,session.tree.text_pixels()!,session.tree.image_pixels()!)!)!;
        (void)gpu::text_input(renderer,session.tree.text_input(session.controller.composing)!)!;
    }
    if(gpu::errors(renderer)!)return gpu::RENDER_FAILED~;
}
fn void? launch(bool test)
{if(test){headless()!;}else{run_native()!;}}
fn int main(String[] args)
{
    bool test=args.len==2 && args[1]=="--headless";
    if(args.len>1 && !test){io::printn("Usage: gpui-c3-prototype [--headless]");return 2;}
    if(catch error=launch(test)){io::eprintfn("Waypoint failed: %s",error);return 1;}
    return 0;
}

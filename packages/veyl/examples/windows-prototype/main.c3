module waypoint;
import libc, gpu, gpui::desktop, platform::windowing, std::io;
fn void? run_native()
{
    Session* session=mem::new(Session);defer mem::free(session);session.init(false)!;defer session.dispose();
    gpu::RendererRegistry registry;
    platform::windowing::Options options=platform::windowing::options("Waypoint / Glacier | GPUI C3",1160,780)!;
    options.close_requests=true;options.min_width=440;options.min_height=520;
    gpu::RendererOwner renderer=gpu::open_with_options(&registry,options)!;defer renderer.release()!!;session.renderer=renderer;
    gpu::Input* batch=mem::new(gpu::Input);defer mem::free(batch);
    (void)session.refresh()!;
    (void)gpu::draw(renderer,session.tree.quads()!,session.tree.text_pixels()!,session.tree.image_pixels()!)!;
    while(desktop::poll(&session.app,renderer,batch,true,session.app.wait_ms(uint::max)!)!)
    {
        platform::windowing::State state=gpu::window_state(renderer)!;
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
        if(repaint || batch.dirty || batch.count)(void)gpu::draw(renderer,session.tree.quads()!,session.tree.text_pixels()!,session.tree.image_pixels()!)!;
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

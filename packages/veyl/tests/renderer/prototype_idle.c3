// Bounded hidden-window observation; not visible-compositor qualification.
module waypoint;
import gpui @public,gpu @public,ui,ui::elements @public,text,image,input;
import gpui::desktop,gpui::desktop::modal,platform::windowing,std::io;
fn void? idle_probe()
{
    io::printfn("MEMORY_COMPONENTS {\"session\":%d,\"app\":%d,\"tree_state\":%d,\"scene\":%d,\"text_atlas\":%d,\"image_atlas\":%d,\"renderer_state\":%d,\"input_batch\":%d}",Session::size,gpui::App::size,ui::elements::State::size,ui::Scene::size,text::Atlas::size,image::Atlas::size,gpu::State::size,input::Batch::size);
    Session* session=mem::new(Session);defer mem::free(session);session.init(false)!;defer session.dispose();
    gpu::RendererRegistry registry;windowing::Options options=windowing::options("GPUI hidden idle observation",1160,780)!;options.show=false;options.focus=false;
    gpu::RendererOwner renderer=gpu::open_with_options(&registry,options)!;defer renderer.release()!!;session.renderer=renderer;
    windowing::State state=gpu::window_state(renderer)!;
    if(state.visible||state.active)return gpu::INVALID_SCENE~;
    session.monitor_scale(state.scale,{state.bounds.width,state.bounds.height})!;(void)session.refresh()!;
    session.presented(gpu::draw(renderer,session.tree.quads()!,session.tree.text_pixels()!,session.tree.image_pixels()!)!)!;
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
    io::printfn("IDLE_RESULT {\"elapsed_ms\":%d,\"polls\":%d,\"rapid_polls_under_5ms\":%d,\"input_batches\":%d,\"events\":%d,\"redraws\":%d,\"frames\":%d,\"zero_waits\":%d,\"visible\":false,\"active\":false}",gpu::ticks()-start,polls,rapid,batches,events,redraws,session.frames-frames,zero_waits);
    io::stdout().flush()!;
}
fn int main(){if(catch error=idle_probe()){io::eprintfn("Idle probe failed: %s",error);return 1;}return 0;}

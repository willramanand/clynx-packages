module waypoint;
import gpui::desktop,ui::windows @public,ui::elements @public,input,platform::windowing,std::io;
fn void? run_native()
{
    Session* session=mem::new(Session);defer mem::free(session);session.init(false)!;defer session.dispose();
    desktop::RoutedBatch* batch=mem::new(desktop::RoutedBatch);defer mem::free(batch);
    (void)session.refresh()!;(void)session.desktop.draw()!;
    session.desktop.window_command(session.window,platform::windowing::Command.SHOW)!;
    session.desktop.window_command(session.inspector,platform::windowing::Command.SHOW)!;
    session.desktop.window_command(session.window,platform::windowing::Command.ACTIVATE)!;
    while(!session.quit)
    {
        desktop::Step step=session.desktop.next(batch,true,session.app.wait_ms(uint::max)!)!;
        if(step==desktop::Step.EMPTY)break;
        if(step==desktop::Step.CLOSED)
        {
            if(batch.window.id.equals(session.window.id))break;
            if(batch.window.id.equals(session.inspector.id))session.inspector={};
            continue;
        }
        platform::windowing::State main=session.desktop.window_state(session.window)!;
        if(main.bounds.width && main.bounds.height && !main.minimized)
        {session.scale=main.scale;session.size={main.bounds.width,main.bounds.height};}
        session.maximized=main.maximized;session.fullscreen=main.fullscreen;
        if(step==desktop::Step.INPUT)
        {
            platform::windowing::State state=session.desktop.window_state(batch.window)!;
            if(state.close_request.present())
            {
                session.desktop.decide_window_close(batch.window,state.close_request,true)!;
                bool primary=batch.window.id.equals(session.window.id);batch.window.remove()!;
                if(primary)break;session.inspector={};continue;
            }
            foreach(index,event:batch.input.events()!)
            {
                bool consumed;
                if(ui::windows::consumer_event(event.kind))
                {(void)session.route_key(event,&consumed,batch,(uint)index)!;}
                else if(batch.window.id.equals(session.window.id)){(void)session.handle(event,&consumed,true)!;}
                else
                {
                    ui::Action action=batch.window.dispatch(event)!;
                    if(action)session.action(action)!;
                }
                if(session.quit)break;
            }
        }
        if(session.quit)break;
        session.pump_accessibility(session.window)!;
        if(session.inspector.registry)session.pump_accessibility(session.inspector)!;
        session.expire_keys()!;(void)session.refresh()!;
        if(session.inspector.registry)session.expire_keys(session.inspector)!;
        (void)session.desktop.sync_text_input(session.window,session.controller.composing)!;
        (void)session.desktop.draw()!;
    }
}
fn void? launch(bool test)
{if(test){headless()!;}else{run_native()!;}}
fn int main(String[] args)
{
    if(args.len==2 && args[1]=="--hidden-verify")
    {if(catch error=workbench_checks(true)){io::eprintfn("Hidden workbench failed: %s",error);return 1;}return 0;}
    bool test=args.len==2 && args[1]=="--headless";
    if(args.len>1 && !test){io::printn("Usage: gpui-c3-prototype [--headless|--hidden-verify]");return 2;}
    if(catch error=launch(test)){io::eprintfn("Waypoint failed: %s",error);return 1;}
    return 0;
}

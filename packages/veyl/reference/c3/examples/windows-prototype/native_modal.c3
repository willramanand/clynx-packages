// Borrowed synchronous modal preparation; no native handle or callback owner escapes.
module waypoint;
import gpui @public,gpui::desktop,gpu,input,platform::windowing;
fn desktop::ModalScene? prepare_native_modal(Session* session,gpui::App* app,windowing::State window,bool native_dirty)
{
    if(app!=&session.app)return gpui::WRONG_APP~;
    if(!window.visible || window.minimized || !window.bounds.width || !window.bounds.height)return{};
    input::Size extent={window.bounds.width,window.bounds.height};
    if(session.scale!=window.scale){session.monitor_scale(window.scale,extent)!;}
    else if(session.size.width!=extent.width || session.size.height!=extent.height)
    {session.size=extent;session.app.invalidate()!;}
    if(session.maximized!=window.maximized || session.fullscreen!=window.fullscreen)
    {session.maximized=window.maximized;session.fullscreen=window.fullscreen;session.app.invalidate()!;}
    if(native_dirty)session.app.invalidate()!;
    bool repaint=session.refresh()!;
    return{.quads=session.tree.quads()!,.text=session.tree.text_pixels()!,.images=session.tree.image_pixels()!,.ready=repaint,.image_pages=session.tree.image_pages()!};
}
fn void? check_native_modal(Session* session)
{
    float[3] scales={1.5,2,1};
    foreach(scale:scales)
    {
        windowing::State window={.bounds={0,0,(uint)(1160*scale),(uint)(780*scale)},.scale=scale,.dpi=(uint)(96*scale),.visible=true};
        desktop::ModalScene scene=prepare_native_modal(session,&session.app,window,true)!;
        ensure(scene.ready && scene.quads.len>0 && session.scale==scale,"Modal preparation builds a real fresh committed scene at current monitor density");
        ensure(session.tree.state.nodes[0].bounds.width==1160 && session.tree.state.nodes[0].bounds.height==780,"Modal geometry keeps logical viewport stable across monitor densities");
        uint frames=session.frames;
        scene=prepare_native_modal(session,&session.app,window,false)!;
        ensure(!scene.ready && session.frames==frames,"Unchanged modal preparation does not demand an idle frame");
        window.minimized=true;window.bounds.width=0;window.bounds.height=0;
        scene=prepare_native_modal(session,&session.app,window,true)!;
        ensure(!scene.ready && session.frames==frames,"Minimized modal preparation preserves last usable scene");
    }
}

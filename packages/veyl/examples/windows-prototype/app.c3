module waypoint;
import gpui @public, gpui::desktop, gpui::entity, gpui::tasks, gpui::background, gpu, ui, ui::elements, ui::text_input;
import image, input, text, text::composition, text::editing, platform, platform::clipboard, platform::windowing, platform::services, std::io, std::math, libc;
alias el=module ui::elements;
alias edit=module text::editing;
struct Session
{
    gpui::App app; ModelStore* store; ModelEntity model; el::Tree tree;
    image::Registry images; image::Owner art; ui::text_input::Controller* controller;
    tasks::Task{uint} job; uint chunk; input::Size size;
    float scale; // Monitor density; size is device pixels, UI is logical.
    text::TextSystem text_system;
    ui::GlyphRenderContext glyph_context;
    text::SubpixelSettings glyph_settings;
    bool app_ready,text_ready,text_bound,store_ready,tree_ready,images_ready,headless;
    gpu::RendererOwner renderer; // Borrowed alias; run_native releases it.
    platform::services::Path folder,export_path; // Copied app-owned dialog values.
    bool maximized,fullscreen,quit;
    uint frames;
    Motion motion;
}
fn image::Owner? make_art(image::Registry* registry)
{
    char[] pixels=mem::new_array(char,192*96*4);defer mem::free(pixels);
    for(uint y=0;y<96;y++)for(uint x=0;x<192;x++)
    {
        bool orb=(x>92 && (float)(x-92)*(float)(x-92)+(float)((int)y-44)*(float)((int)y-44)<1250);
        uint band=(x/20+y/15)%3;sz offset=(sz)(y*192+x)*4;
        pixels[offset]=(char)(orb?90+x/2:14+band*12);
        pixels[offset+1]=(char)(orb?145+y/2:45+band*14);
        pixels[offset+2]=(char)(orb?185:72+band*21);pixels[offset+3]=255;
    }
    return image::rgba(registry,192,96,pixels);
}
fn void Session.dispose(&self)
{
    if(self.motion.request.app)self.motion.request.dispose();
    if(self.job.token.app){self.job.cancel()!!;self.job.release()!!;}
    if(self.tree_ready){self.tree.close()!!;self.tree_ready=false;}
    if(self.model.store)self.model.release()!!;
    if(self.store_ready){self.store.close()!!;self.store_ready=false;}
    mem::free(self.store);self.store=null;
    if(self.art.registry)self.art.release()!!;
    if(self.images_ready){self.images.close()!!;self.images_ready=false;}
    mem::free(self.controller);self.controller=null;
    if(self.text_bound){self.app.unbind_text_system()!!;self.text_bound=false;}
    if(self.app_ready){self.app.close()!!;self.app_ready=false;}
    if(self.text_ready){self.text_system.close()!!;self.text_ready=false;}
}
fn void? Session.init(&self,bool headless)
{
    self.headless=headless;self.size={1160,780};self.scale=1;
    self.app.init(headless?&deterministic_clock:&platform::ticks)!;self.app_ready=true;defer catch self.dispose();
    self.text_system.init()!;self.text_ready=true;
    self.app.bind_text_system(&self.text_system)!;self.text_bound=true;
    // Match the service's process-native policy sampling: copied once per
    // session, while renderer support remains current at each rebuild.
    self.glyph_context={.opaque=true,.system_recommended=text::system_subpixel_rendering()};
    self.glyph_settings={.contrast=1};
    text::SubpixelSettings? sampled=text::system_subpixel_settings();
    if(try value=sampled){self.glyph_settings=value;self.glyph_context.settings_available=true;}
    self.store=mem::new(ModelStore);self.store.init(&self.app)!;self.store_ready=true;
    self.model=self.store.new(initial_model()!)!;
    self.motion.init(self.model.read(&self.app)!);
    self.tree.init(&self.app)!;self.tree_ready=true;
    self.images.init()!;self.images_ready=true;self.art=make_art(&self.images)!;
    self.controller=mem::new(ui::text_input::Controller);
}
fn void? Session.publish(&self,Model value)
{
    self.sync_motion(value)!;
    self.model.@update(&self.app;ModelContext context){context.set(value)!;}!;
    self.app.invalidate()!;
}
fn void? Session.spawn_chunk(&self,Model value)
{
    self.job=background::spawn_future{PackWork,uint}(&self.app,{value.job_item,self.chunk,false,self.headless?0:100},&verify_chunk,gpui::BackgroundPriority.LOW)!;
}
fn void? Session.poll_job(&self)
{
    if(!self.job.token.app || !self.job.is_finished()!)return;
    uint checksum=self.job.take_result()!;self.job.release()!;
    Model value=self.model.read(&self.app)!;
    if(!value.running)return;
    self.chunk++;value.progress=self.chunk*100/8;value.checksum=(value.checksum+checksum)%65521;
    if(self.chunk==8)
    {value.running=false;value.ready[value.job_item]=true;value.record(value.job_item,ActivityKind.READY,value.checksum);}
    else {self.spawn_chunk(value)!;}
    self.publish(value)!;
}
fn void? Session.action(&self,ui::Action action)
{
    if(!action || action==SEARCH)return;
    if(action>=WINDOW_MIN && action<=WINDOW_CLOSE)
    {
        if(action==WINDOW_CLOSE){self.quit=true;return;}
        if(self.headless || !self.renderer.registry)return;
        platform::windowing::State state=gpu::window_state(self.renderer)!;
        platform::windowing::Command command=action==WINDOW_MIN?platform::windowing::Command.MINIMIZE:action==WINDOW_FULL?platform::windowing::Command.TOGGLE_FULLSCREEN:state.maximized?platform::windowing::Command.RESTORE:platform::windowing::Command.MAXIMIZE;
        gpu::window_command(self.renderer,command)!;return;
    }
    Model value=self.model.read(&self.app)!;
    if(action==CHOOSE_FOLDER || action==SHOW_ABOUT || action==CHOOSE_EXPORT)
    {
        // Headless exercises production scene/input flows without ever opening
        // a dialog or invoking a desktop shell operation.
        value.service_requests++;value.set_service_note(self.headless?"Desktop request recorded / headless adapter skipped":"Opening native desktop service…");self.publish(value)!;
        if(self.headless)return;
        if(catch error=self.native_service(action))
        {
            Model failed=self.model.read(&self.app)!;char[256] message;
            failed.set_service_note((String)io::bprintf(&message,"Native service failed: %s",error)!);self.publish(failed)!;
        }
        return;
    }
    if(action>=NAV_OVERVIEW && action<=NAV_SETTINGS)
    {value.screen=bitcast((uint)action-1,Screen);(void)self.controller.cancel_composition();self.controller.cancel_pointer();}
    else if((uint)action>=ITEM_ACTION && (uint)action<ITEM_ACTION+8){value.selected=(uint)action-ITEM_ACTION;value.preview=false;}
    else if(action==CHANGE_SKIN)
    {
        value.skin=value.skin==Skin.GLACIER?Skin.COPPER:Skin.GLACIER;
        if(!self.headless && self.renderer.registry)gpu::set_window_title(self.renderer,value.skin==Skin.GLACIER?"Waypoint / Glacier | GPUI C3":"Waypoint / Copper | GPUI C3")!;
    }
    else if(action==CHANGE_DENSITY){value.dense=!value.dense;}
    else if(action==CHANGE_MOTION){value.reduced_motion=!value.reduced_motion;}
    else if(action==CLEAR_ACTIVITY){value.activity_count=0;}
    else if(action==CLEAR_SEARCH){value.search=edit::buffer()!;self.controller.history.clear();}
    else if(action==REMOVE_SAMPLE){value.ready[value.selected]=false;value.preview=false;value.record(value.selected,ActivityKind.REMOVED);}
    else if(action==CANCEL_JOB)
    {
        if(self.job.token.app){self.job.cancel()!;self.job.release()!;}
        if(value.running)value.record(value.job_item,ActivityKind.CANCELLED);
        value.running=false;value.progress=0;
    }
    else if(action==PRIMARY)
    {
        if(value.ready[value.selected])
        {
            if(value.preview && value.screen==Screen.OVERVIEW){value.preview=false;value.record(value.selected,ActivityKind.CLOSED);}
            else {value.opened++;value.preview=true;value.record(value.selected,ActivityKind.OPENED);value.screen=Screen.OVERVIEW;}
        }
        else if(!value.running)
        {
            value.running=true;value.job_item=value.selected;value.progress=0;value.checksum=0;self.chunk=0;
            value.record(value.selected,ActivityKind.PREPARING);self.spawn_chunk(value)!;
        }
    }
    self.publish(value)!;
}
fn bool? Session.refresh(&self,bool force=false)
{
    // This sample presents directly, so it supplies the same copied policy as
    // Host before rebuilding. A headless session has no renderer capability.
    ui::GlyphRenderContext context=self.glyph_context;
    if(self.renderer.registry)context.supported=gpu::supports_subpixel(self.renderer)!;
    self.tree.set_glyph_render_context(context,self.glyph_settings)!;
    (void)self.app.flush()!;self.poll_job()!;(void)self.app.flush()!;
    bool redraw=self.app.take_redraw()!;
    if(!redraw && !force)return false;
    @pool(){render(self)!;};
    gpu::validate_scene(self.tree.quads()!,self.tree.text_pixels()!,self.tree.image_pixels()!)!;
    self.frames++;return true;
}
fn void? Session.monitor_scale(&self,float scale,input::Size size)
{
    self.tree.set_scale(scale)!;
    self.scale=scale;
    if(size.width && size.height)self.size=size;
    self.app.invalidate()!;
}
fn void? Session.focus_search(&self)
{
    self.action(NAV_LIBRARY)!;(void)self.refresh()!;
    el::Key[3] path={(el::Key)1,(el::Key)3,(el::Key)50};self.tree.focus(self.tree.find(path[..])!)!;
    (void)self.refresh()!;
}
fn bool? Session.handle(&self,input::Event event,bool* consumed)
{
    *consumed=false;
    if(event.kind==input::Kind.RESIZE)
    {
        // Minimized native windows can report a zero client extent. Retain the
        // last usable layout until the restore event supplies a real viewport.
        if(!event.size.width || !event.size.height)return false;
        self.size=event.size;
    }
    event=self.tree.logical_event(event)!;
    if(event.kind==input::Kind.KEY_DOWN && event.key_text.mode!=input::KeyTextMode.PREFER_CHARACTER)
    {
        if(event.key==input::Key.ESCAPE && !self.controller.composing){*consumed=true;return true;}
        if(event.key==input::Key.F6){self.action(CHANGE_SKIN)!;*consumed=true;(void)self.refresh()!;return false;}
        if(event.modifiers==input::CONTROL)
        {
            if(event.key==input::Key.F){self.focus_search()!;*consumed=true;return false;}
            if(event.key>=input::Key.DIGIT_1 && event.key<=input::Key.DIGIT_4)
            {self.action((ui::Action)((uint)event.key-(uint)input::Key.DIGIT_1+1))!;*consumed=true;(void)self.refresh()!;return false;}
        }
    }
    ui::Action action=self.tree.dispatch(event)!;
    if(action && action!=SEARCH)
    {
        (void)self.controller.cancel_composition();self.controller.cancel_pointer();
        self.action(action)!;*consumed=true;(void)self.refresh()!;return false;
    }
    Model value=self.model.read(&self.app)!;
    if(value.screen==Screen.LIBRARY)
    {
        el::Key[3] path={(el::Key)1,(el::Key)3,(el::Key)50};
        el::ElementId field=self.tree.find(path[..])!;
        bool was_composing=self.controller.composing;
        clipboard::Service service=self.headless?(clipboard::Service){}:clipboard::system();
        edit::Change changed=self.controller.dispatch(&self.tree,field,&value.search,event,service)!;
        if(changed.changed())self.publish(value)!;
        if(changed.changed() || was_composing!=self.controller.composing || event.kind==input::Kind.COMPOSITION_UPDATE)self.app.invalidate()!;
        if(event.kind==input::Kind.KEY_DOWN && changed.changed())*consumed=true;
    }
    if(event.kind==input::Kind.KEY_DOWN && (event.key==input::Key.TAB || ((event.key==input::Key.ENTER || event.key==input::Key.SPACE) && !self.tree.edit_action()!))) *consumed=true;
    (void)self.refresh()!;return false;
}
fn void ensure(bool condition,String message)
{if(!condition){io::eprintfn("Waypoint headless check failed: %s",message);libc::exit(1);}}
fn void? Session.click(&self,ui::Action wanted)
{
    for(uint y=8;y<self.size.height;y+=8)for(uint x=8;x<self.size.width;x+=8)
    {
        if(self.tree.hit((float)x/self.scale,(float)y/self.scale)!.action!=wanted)continue;
        bool consumed;
        (void)self.handle({.kind=input::Kind.PRESS,.x=(float)x,.y=(float)y},&consumed)!;
        (void)self.handle({.kind=input::Kind.RELEASE,.x=(float)x,.y=(float)y},&consumed)!;
        return;
    }
    io::eprintfn("Missing visible action: %d",wanted);return gpui::INVALID_CALLBACK~;
}
fn void? headless()
{
    ensure(platform::windowing::current_awareness()==platform::windowing::DpiAwareness.PER_MONITOR_V2,"Prototype starts PerMonitorV2 before any window creation");
    io::printn("Headless DPI awareness: PerMonitorV2 (no windows created).");
    Session* session=mem::new(Session);defer mem::free(session);session.init(true)!;defer session.dispose();
    (void)session.refresh()!;
    ensure(session.text_bound && session.tree.state.text_bound && session.tree.state.glyph_context_enabled,"Production Tree uses the bound retained text service and glyph scene");
    ensure(!session.tree.state.glyph_context.supported && session.tree.state.glyph_context.raster_mode()! == text::GlyphRasterMode.OUTLINE,"No headless renderer means the actual grayscale glyph fallback");
    io::printn("Headless text rendering: retained glyph scene / grayscale fallback (renderer unsupported).");
    check_native_modal(session)!;
    bool consumed;
    (void)session.handle({.kind=input::Kind.RESIZE,.size={0,0}},&consumed)!;
    ensure(session.size.width==1160 && session.size.height==780,"Minimize-sized input preserves the last usable production layout");
    for(uint skin=0;skin<2;skin++)
    {
        for(uint compact=0;compact<2;compact++)
        {
            (void)session.handle({.kind=input::Kind.RESIZE,.size=compact?(input::Size){480,760}:(input::Size){1160,780}},&consumed)!;
            for(uint screen=0;screen<4;screen++)
            {
                (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=bitcast((uint)input::Key.DIGIT_1+screen,input::Key),.modifiers=input::CONTROL},&consumed)!;
                ensure((uint)session.model.read(&session.app)!.screen==screen && consumed,"Keyboard navigation changes the production screen model");
                ensure(session.tree.quads()!.len>10,"Every screen builds and paints production scene geometry");
                io::printfn("Headless screen: %s / %s / %dx%d / %d quads",screen_name(bitcast(screen,Screen)),skin?"Copper":"Glacier",session.size.width,session.size.height,session.tree.quads()!.len);
            }
        }
        session.action(CHANGE_SKIN)!;(void)session.refresh()!;
    }
    session.size={1160,780};session.app.invalidate()!;(void)session.refresh()!;
    session.click(NAV_LIBRARY)!;
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.F,.modifiers=input::CONTROL},&consumed)!;
    foreach(byte:"North") (void)session.handle({.kind=input::Kind.TEXT,.scalar=(input::Scalar)byte},&consumed)!;
    ensure(session.model.read(&session.app)!.search.value()! == "North","Production text controller edits the search model");
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.A,.modifiers=input::CONTROL},&consumed)!;
    (void)session.handle({.kind=input::Kind.TEXT,.scalar=(input::Scalar)0x00e9},&consumed)!;
    ensure(session.model.read(&session.app)!.search.value()! == "é","Selection replacement accepts a real UTF8 scalar through the text controller");
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.Z,.modifiers=input::CONTROL},&consumed)!;
    ensure(session.model.read(&session.app)!.search.value()! == "North","Undo restores the production search model and history");
    // Production monitor transitions preserve logical editor geometry and
    // rerasterize physical masks; raw input is converted once by handle().
    el::Key[3] dpi_path={(el::Key)1,(el::Key)3,(el::Key)50};
    ui::Rect initial_caret=session.tree.text_caret(session.tree.find(dpi_path[..])!)!;
    float[4] densities={1,1.5,2,1};
    foreach(density:densities)
    {
        session.monitor_scale(density,{(uint)(1160*density),(uint)(780*density)})!;(void)session.refresh()!;
        el::ElementId field=session.tree.find(dpi_path[..])!;
        ui::Rect caret=session.tree.text_caret(field)!;input::TextInput os=session.tree.text_input()!;
        ensure(math::abs(caret.x-initial_caret.x)<0.01f && math::abs(caret.y-initial_caret.y)<0.01f,"Monitor transitions preserve logical caret and layout");
        ensure(math::abs(os.x-caret.x*density)<0.01f && math::abs(os.height-caret.height*density)<0.01f,"OS caret uses device pixels exactly once");
        session.click(SEARCH)!;
        ensure(session.tree.focused()!.equals(field),"Device pointer input reaches logical search field across DPI changes");
        (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.END},&consumed)!;
        io::printfn("Headless DPI transition: %f scale / %dx%d device / logical caret %f,%f / OS %f,%f",density,session.size.width,session.size.height,caret.x,caret.y,os.x,os.y);
    }
    ensure(matches(CATALOG[2].title,"North") && !matches(CATALOG[0].title,"North"),"Search predicate filters real library content");
    session.click((ui::Action)(ITEM_ACTION+2))!;session.click(PRIMARY)!;
    ensure(session.model.read(&session.app)!.running,"Pointer action starts a real background sample job");
    for(uint turn=0;turn<32 && session.model.read(&session.app)!.running;turn++)
    {(void)session.app.wait_background(5000)!;(void)session.refresh()!;}
    Model done=session.model.read(&session.app)!;
    ensure(!done.running && done.ready[2] && done.progress==100 && done.checksum>0,"Background chunks verify actual embedded content and publish completed model progress");
    session.click(PRIMARY)!;ensure(session.model.read(&session.app)!.preview && session.model.read(&session.app)!.opened==1,"Opening sample updates the overview and activity model");
    session.click(NAV_LIBRARY)!;session.action(CLEAR_SEARCH)!;(void)session.refresh()!;
    el::Key[4] list_path={(el::Key)1,(el::Key)3,(el::Key)70,(el::Key)1};el::ElementId list=session.tree.find(list_path[..])!;
    ensure(session.tree.scroll_info(list)!.limit>0,"Library content exceeds its real scroll viewport");
    (void)session.handle({.kind=input::Kind.WHEEL,.x=300,.y=400,.delta=-3},&consumed)!;
    ensure(session.tree.scroll_info(list)!.offset>0,"Copied wheel input scrolls the production library tree");
    session.action((ui::Action)(ITEM_ACTION+3))!;session.action(PRIMARY)!;(void)session.refresh()!;session.action(CANCEL_JOB)!;(void)session.refresh()!;
    ensure(!session.model.read(&session.app)!.running && !session.model.read(&session.app)!.ready[3],"Cancellation leaves sample unavailable and records the cancelled operation");
    session.click(NAV_SETTINGS)!;session.click(CHANGE_DENSITY)!;session.click(CHANGE_MOTION)!;
    ensure(session.model.read(&session.app)!.dense && session.model.read(&session.app)!.reduced_motion,"Settings controls change real preferences");
    session.click(CHOOSE_FOLDER)!;
    platform::services::Path[1] chosen={platform::services::path("C:/Waypoint sample folder")!};
    session.complete_folder({platform::services::DialogState.ACCEPTED,1},chosen[..])!;
    session.complete_folder({platform::services::DialogState.CANCELLED,0},{})!;
    ensure(session.folder.value()! == "C:/Waypoint sample folder","Copied accepted/cancelled service results use the same production model controller");
    session.click(CHOOSE_EXPORT)!;session.complete_export(platform::services::DialogState.ACCEPTED,platform::services::path("C:/Waypoint sample activity.txt")!)!;
    session.click(SHOW_ABOUT)!;
    ensure(session.model.read(&session.app)!.service_requests==3,"Headless records desktop requests and skips all native modal/shell adapters");
    session.click(NAV_ACTIVITY)!;ensure(session.model.read(&session.app)!.activity_count>=5,"Activity screen contains real application actions");
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.TAB},&consumed)!;
    ensure(session.tree.focused()!.slot>0,"Keyboard traversal reaches a production focusable element");
    el::Key[3] overview_path={(el::Key)1,(el::Key)2,(el::Key)10};session.tree.focus(session.tree.find(overview_path[..])!)!;(void)session.refresh()!;
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.ENTER},&consumed)!;
    (void)session.handle({.kind=input::Kind.KEY_UP,.key=input::Key.ENTER},&consumed)!;
    ensure(session.model.read(&session.app)!.screen==Screen.OVERVIEW,"Keyboard activation runs the same production navigation action as pointer clicks");
    session.check_motion()!;motion_cleanup_check()!;
    io::printfn("Waypoint headless passed: %d production frames, all screens/skins/sizes, pointer+keyboard+text+scroll, async verify/cancel, settings, presentation-driven finite motion/reduced-motion/idle/cancel and checked cleanup.",session.frames);
}

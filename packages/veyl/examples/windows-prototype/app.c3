module waypoint;
import gpui @public, gpui::desktop, gpui::entity, gpui::tasks, gpui::background, gpu, ui, ui::elements @public, ui::text_input;
import image, input, text, text::composition, text::editing, platform, platform::clipboard, platform::windowing, platform::services, std::io, std::math, libc;
import ui::view,ui::views,ui::windows @public,platform::application,platform::application::callbacks,platform::application::callback_values;
import platform::desktop @public,platform::wake @public,input::typed_named_bindings,input::typed_bindings,input::bindings,input::context,input::keyboard;
import gpui::typed_action,gpui::desktop::keys,ui::window::typed_actions,ui::window::action_capture;
import gpui::window_lifecycle_observation,gpui::lifecycle_values;
import ui::accessibility @public,ui::accessibility::capture,ui::accessibility::window,ui::window @public,accessibility @public;
alias el=module ui::elements;
alias edit=module text::editing;
struct Session
{
    gpui::App app; ModelStore* store; ModelEntity model; el::Tree* tree;
    desktop::Host desktop; ui::views::Registry views;ui::windows::AnyWindowHandle window,inspector;
    platform::application::Runtime runtime;
    input::typed_named_bindings::NamedKeymap* keymap;
    bool desktop_ready,views_ready,runtime_ready;
    uint launches,quits,bounds_notices,activation_notices,typed_commands;
    ui::Action pending_action; bool pending_search;
    TestDesktop test_desktop;
    ui::accessibility::Registry semantic_handlers;ui::accessibility::Handler[3] semantic_edits;bool semantics_ready;
    gpui::Subscription[4] observations;
    image::Registry images; image::Owner art; ui::text_input::Controller* controller;
    tasks::Task{uint} job; uint chunk; input::Size size;
    float scale; // Monitor density; size is device pixels, UI is logical.
    text::TextSystem text_system;
    ui::GlyphRenderContext glyph_context;
    text::SubpixelSettings glyph_settings;
    bool app_ready,text_ready,text_bound,store_ready,tree_ready,images_ready,headless;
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
    if(self.runtime_ready){if(self.runtime.status()!!.phase==platform::application::Phase.RUNNING)self.runtime.finish()!!;self.runtime.dispose();self.runtime_ready=false;}
    if(self.desktop_ready){self.desktop.close()!!;self.desktop_ready=false;self.tree=null;self.tree_ready=false;}
    if(self.keymap){self.keymap.release()!!;mem::free(self.keymap);self.keymap=null;}
    if(self.views_ready){self.views.close()!!;self.views_ready=false;}
    if(self.semantics_ready){foreach(&handler:self.semantic_edits)handler.dispose();self.semantic_handlers.dispose();self.semantics_ready=false;}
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
fn void? Session.init(&self,bool headless,platform::desktop::Driver* injected=null,platform::desktop::WindowServices* injected_services=null)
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
    Model initial=initial_model()!;initial.session=self;self.model=self.store.new(initial)!;
    self.motion.init(self.model.read(&self.app)!);
    self.images.init()!;self.images_ready=true;self.art=make_art(&self.images)!;
    self.controller=mem::new(ui::text_input::Controller);
    self.init_workbench(injected,injected_services)!;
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
        if(self.headless)return;
        platform::windowing::State state=self.desktop.window_state(self.window)!;
        platform::windowing::Command command=action==WINDOW_MIN?platform::windowing::Command.MINIMIZE:action==WINDOW_FULL?platform::windowing::Command.TOGGLE_FULLSCREEN:state.maximized?platform::windowing::Command.RESTORE:platform::windowing::Command.MAXIMIZE;
        self.desktop.window_command(self.window,command)!;return;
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
        if(!self.headless)self.desktop.set_window_title(self.window,value.skin==Skin.GLACIER?"Waypoint / Glacier | GPUI C3":"Waypoint / Copper | GPUI C3")!;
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
    // Roots and their retained trees belong to Host in both execution modes.
    ui::GlyphRenderContext context=self.glyph_context;
    if(self.headless)self.tree.set_glyph_render_context(context,self.glyph_settings)!;
    (void)self.app.flush()!;self.poll_job()!;(void)self.app.flush()!;
    bool redraw=self.app.take_redraw()!;
    if(!redraw && !force)return false;
    self.window.refresh()!;
    ui::Rect bounds=self.window.info()!.bounds;
    float width=(float)self.size.width/self.scale;float height=(float)self.size.height/self.scale;
    if(bounds.width!=width || bounds.height!=height)self.window.set_bounds({0,0,width,height})!;
    @pool(){(void)self.window.render()!;if(self.inspector.registry){self.inspector.refresh()!;(void)self.inspector.render()!;}};
    if(!self.tree.focused()!.slot){self.tree.focus_next()!;self.window.refresh()!;(void)self.window.render()!;}
    if(self.inspector.registry)
    {el::Tree* other=&ui::windows::access(self.inspector)!.tree;if(!other.focused()!.slot){other.focus_next()!;self.inspector.refresh()!;(void)self.inspector.render()!;}}
    // The explicit refresh admissions above are satisfied by these commits.
    (void)self.app.take_redraw()!;
    gpu::validate_scene(self.tree.quads()!,self.tree.text_pixels()!,self.tree.image_pixels()!,self.tree.image_pages()!)!;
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
    el::Key[5] path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)3,(el::Key)50};self.tree.focus(self.tree.find(path[..])!)!;
    (void)self.refresh()!;
}
fn bool? Session.handle(&self,input::Event event,bool* consumed,bool logical=false)
{
    *consumed=false;
    if(event.kind==input::Kind.KEYBOARD_LAYOUT || event.kind==input::Kind.FOCUS_IN)(void)self.refresh_key_layout()!;
    if(event.kind==input::Kind.RESIZE)
    {
        // Minimized native windows can report a zero client extent. Retain the
        // last usable layout until the restore event supplies a real viewport.
        if(!event.size.width || !event.size.height)return false;
        self.size=event.size;
    }
    if(!logical)event=self.tree.logical_event(event)!;
    if(ui::windows::consumer_event(event.kind))return self.route_key(event,consumed)!;
    ui::Action action=self.window.dispatch(event)!;
    if(action && action!=SEARCH)
    {
        (void)self.controller.cancel_composition();self.controller.cancel_pointer();
        self.action(action)!;*consumed=true;(void)self.refresh()!;return false;
    }
    Model value=self.model.read(&self.app)!;
    if(value.screen==Screen.LIBRARY)
    {
        el::Key[5] path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)3,(el::Key)50};
        el::ElementId field=self.tree.find(path[..])!;
        bool was_composing=self.controller.composing;
        clipboard::Service service=self.headless?(clipboard::Service){}:clipboard::system();
        edit::Change changed=self.controller.dispatch(self.tree,field,&value.search,event,service)!;
        if(changed.changed())self.publish(value)!;
        if(changed.changed() || was_composing!=self.controller.composing || event.kind==input::Kind.COMPOSITION_UPDATE)self.app.invalidate()!;
        if(event.kind==input::Kind.KEY_DOWN && changed.changed())*consumed=true;
    }
    if(event.kind==input::Kind.KEY_DOWN && (event.key==input::Key.TAB || ((event.key==input::Key.ENTER || event.key==input::Key.SPACE) && !self.tree.edit_action()!))) *consumed=true;
    (void)self.refresh()!;return false;
}
fn void ensure(bool condition,String message)
{if(!condition){io::eprintfn("Waypoint headless check failed: %s",message);libc::exit(1);}}
// Injected desktop adapter exercises the actual Host/Window/root ownership path
// without creating, focusing or sending input to any operating-system window.
struct TestTarget {uint width,height;float scale;bool closed,alive,queued;uint draws,id;input::Event event;input::KeyTicket pending;ulong sequence;}
struct TestDesktop {TestTarget[2] targets;uint opens,closes,keys;}
fn void*? test_open(void* user,String title,uint width,uint height)
{TestDesktop* test=user;TestTarget* target=&test.targets[test.opens++];*target={.width=width,.height=height,.scale=1,.alive=true,.id=test.opens};return target;}
fn void test_close(void* user,void* value)
{TestDesktop* test=user;TestTarget* target=value;ensure(!target.closed,"Host releases each injected native target once");target.closed=true;test.closes++;}
fn bool? test_poll(void* user,void* value,input::Batch* output,bool wait,uint timeout,platform::wake::Signal signal)
{TestTarget* target=value;if(target.pending.present())return input::KEY_PENDING~;*output={.size={target.width,target.height}};if(target.queued){output.count=1;output.storage[0]=target.event;target.pending=target.event.key_ticket;target.queued=false;}return target.alive;}
fn platform::windowing::State? test_query(void* user,void* value)
{TestTarget* target=value;return {.bounds={0,0,target.width,target.height},.restore_bounds={0,0,target.width,target.height},.dpi=(uint)(96*target.scale),.scale=target.scale,.awareness=platform::windowing::DpiAwareness.PER_MONITOR_V2,.visible=true,.active=true};}
fn bool? test_draw(void* user,void* value,gpu::Quad[] quads,char[] text,char[] images)
{TestTarget* target=value;gpu::validate_scene(quads,text,images)!;target.draws++;return true;}
fn bool? test_draw_pages(void* user,void* value,gpu::Quad[] quads,char[] text,char[] images,image::Page[] pages)
{TestTarget* target=value;gpu::validate_scene(quads,text,images,pages)!;target.draws++;return true;}
fn void? test_key(void* user,void* value,input::KeyTicket ticket,bool consumed)
{TestDesktop* test=user;TestTarget* target=value;ensure(target.pending.window==ticket.window && target.pending.sequence==ticket.sequence,"Injected key decisions settle the exact native ticket once");target.pending={};test.keys++;}
fn bool? test_text(void* user,void* value,input::TextInput text)=>false;
struct WorkbenchCommand {ui::Action action;bool search;}
fn bool WorkbenchCommand.equals(self,WorkbenchCommand other)=>self.action==other.action && self.search==other.search;
fn void? command(ui::window::action_capture::View{Session*} capture,gpui::ActionView action,el::ActionEntry entry,ui::windows::ActionControl control,ModelContext model,ui::windows::Context window)
{Session* session=capture.read()!;WorkbenchCommand value=typed_action::downcast{WorkbenchCommand}(action)!.read()!;session.pending_action=value.action;session.pending_search=value.search;session.typed_commands++;}
fn bool? lifecycle(platform::application::callback_values::View{Session*} capture,platform::application::Runtime* runtime,platform::application::Event event)
{Session* session=capture.read()!;if(event.kind==platform::application::CallbackKind.LAUNCH){session.launches++;}else if(event.kind==platform::application::CallbackKind.QUIT){session.quits++;}return true;}
fn void? window_changed(gpui::lifecycle_values::View{Session*} capture,ui::windows::LifecycleChange change,ModelContext model,ui::windows::Context window)
{Session* session=capture.read()!;if(change.kind==ui::windows::LifecycleKind.BOUNDS){session.bounds_notices++;}else{session.activation_notices++;}}
fn void? Session.bind_shortcut(&self,gpui::ActionType type,input::Key key,input::Modifiers modifiers,WorkbenchCommand command)
{
    gpui::ActionOwner owner=typed_action::create{WorkbenchCommand}(type,command)!;defer if(owner.app)owner.release()!!;
    input::typed_bindings::Value value=input::typed_bindings::adopt(&owner)!;defer value.release()!!;
    input::bindings::Stroke[1] keys={{key,modifiers}};
    (void)self.keymap.add_binding(keys[..],{.action=value,.condition="Waypoint && enabled"})!;
}
fn void? Session.bind_logical_shortcut(&self,gpui::ActionType type,String keys,WorkbenchCommand command)
{
    gpui::ActionOwner action=typed_action::create{WorkbenchCommand}(type,command)!;
    input::typed_bindings::Value value=input::typed_bindings::adopt(&action)!;defer value.release()!!;
    (void)self.keymap.add_logical_binding(keys,{.action=value,.condition="Waypoint && enabled"},platform::OperatingSystem.WINDOWS)!;
}
fn bool? Session.refresh_key_layout(&self)
{
    bool changed;
    if(self.headless)
    {
        input::keyboard::Entry[10] entries;String digits="0123456789";String shifted=")!@#$%^&*(";
        foreach(index,&entry:entries)
        {*entry={.key=bitcast((uint)input::Key.DIGIT_0+(uint)index,input::Key),.plain=input::keyboard::label(digits[index:1])!, .shifted=input::keyboard::label(shifted[index:1])!};}
        input::keyboard::Snapshot* snapshot=mem::new(input::keyboard::Snapshot);defer mem::free(snapshot);
        input::keyboard::snapshot("headless-us",entries[..],snapshot)!;changed=self.keymap.set_keyboard(snapshot)!;
    }
    else
    {
        ulong revision=self.keymap.routing.revision;bool? result=self.keymap.refresh_keyboard();
        if(catch error=result)
        {
            if(self.keymap.routing.keyboard_enabled || (error!=input::keyboard::UNAVAILABLE && error!=input::keyboard::PLATFORM_FAILED && error!=input::keyboard::INVALID_LAYOUT))return error~;
            if(self.keymap.routing.revision!=revision)self.app.invalidate()!;return false;
        }
        changed=result;
    }
    if(changed)self.app.invalidate()!;return changed;
}
fn void? Session.init_workbench(&self,platform::desktop::Driver* injected=null,platform::desktop::WindowServices* injected_services=null)
{
    self.views.init(&self.app)!;self.views_ready=true;
    self.semantic_handlers.init(&self.app)!;self.semantics_ready=true;
    accessibility::Action[3] edits={accessibility::Action.SET_VALUE,accessibility::Action.SET_TEXT_SELECTION,accessibility::Action.REPLACE_SELECTED_TEXT};
    foreach(index,action:edits)self.semantic_edits[index]=ui::accessibility::capture::bind{Model,Session*}(&self.semantic_handlers,action,self.model.downgrade()!,self,&semantic_edit)!;
    if(injected){if(!injected_services)return gpui::INVALID_CALLBACK~;desktop::init_driver(&self.desktop,&self.app,*injected,*injected_services)!;}
    else if(self.headless){desktop::init_driver(&self.desktop,&self.app,{.user=&self.test_desktop,.open=&test_open,.close=&test_close,.poll=&test_poll,.draw=&test_draw,.key=&test_key,.text=&test_text,.draw_pages=&test_draw_pages},{.query=&test_query})!;}
    else{self.desktop.init(&self.app,gpu::BackendPreference.WINDOWS_D3D12_FIRST)!;}
    self.desktop_ready=true;
    ui::view::View{Model} root=ui::view::clone_entity{Model}(&self.app,self.model,&render_root)!;defer root.dispose();
    ui::views::AnyView erased=ui::view::erase{Model}(&self.views,&root)!;defer erased.dispose();
    ui::view::View{Model} inspector=ui::view::clone_entity{Model}(&self.app,self.model,&render_inspector)!;defer inspector.dispose();
    ui::views::AnyView second=ui::view::erase{Model}(&self.views,&inspector)!;defer second.dispose();
    if(self.headless)
    {self.window=self.desktop.open(&erased,"Waypoint / Glacier | GPUI C3",1160,780)!;self.inspector=self.desktop.open(&second,"Waypoint / Inspector",420,420)!;}
    else
    {
        platform::windowing::Options options=platform::windowing::options("Waypoint / Glacier | GPUI C3",1160,780)!;
        options.close_requests=true;options.min_width=440;options.min_height=520;options.show=false;options.focus=false;
        self.window=self.desktop.open_options(&erased,options)!;
        options=platform::windowing::options("Waypoint / Inspector",420,420)!;options.close_requests=true;options.show=false;options.focus=false;
        self.inspector=self.desktop.open_options(&second,options)!;
        (void)self.desktop.enable_semantics(self.window,"Waypoint workspace")!;
        (void)self.desktop.enable_semantics(self.inspector,"Waypoint inspector")!;
    }
    self.tree=&ui::windows::access(self.window)!.tree;self.tree_ready=true;
    self.scale=self.window.density()!;ui::Rect bounds=self.window.info()!.bounds;
    self.size={(uint)(bounds.width*self.scale),(uint)(bounds.height*self.scale)};
    self.keymap=mem::new(input::typed_named_bindings::NamedKeymap);
    input::keyboard::Snapshot* keyboard=mem::new(input::keyboard::Snapshot);defer mem::free(keyboard);
    input::keyboard::snapshot("unavailable",{},keyboard)!;(void)self.keymap.set_keyboard(keyboard)!;(void)self.refresh_key_layout()!;
    gpui::ActionType type=typed_action::declare{WorkbenchCommand}(&self.app,{.name="Command",.namespace_name="waypoint",.no_json=true})!;
    String[4] screens={"ctrl-1","ctrl-2","ctrl-3","ctrl-4"};
    foreach(screen,keys:screens)self.bind_logical_shortcut(type,keys,{(ui::Action)(screen+1),false})!;
    self.bind_shortcut(type,input::Key.F,input::CONTROL,{.search=true})!;self.bind_shortcut(type,input::Key.F6,(input::Modifiers)0,{CHANGE_SKIN,false})!;
    self.bind_shortcut(type,input::Key.K,input::CONTROL,{NAV_LIBRARY,false})!;
    gpui::ActionOwner chord=typed_action::create{WorkbenchCommand}(type,{NAV_SETTINGS,false})!;
    input::typed_bindings::Value settings=input::typed_bindings::adopt(&chord)!;defer settings.release()!!;
    input::bindings::Stroke[2] keys={{input::Key.K,input::CONTROL},{input::Key.S,input::CONTROL}};
    (void)self.keymap.add_binding(keys[..],{.action=settings,.condition="Waypoint && enabled"})!;
    (void)ui::window::typed_actions::on_typed_action{Model,Session*}(self.window,self.model,self,&command)!;
    (void)ui::window::typed_actions::on_typed_action{Model,Session*}(self.inspector,self.model,self,&command)!;
    ui::windows::AnyWindowHandle[2] handles={self.window,self.inspector};
    foreach(index,window:handles)
    {
        ui::windows::VisualOrigin origin=ui::windows::visual_origin(&self.app,window)!;
        self.observations[index*2]=gpui::window_lifecycle_observation::observe_bounds{Model,Session*}(&self.app,self.model,origin,self,&window_changed)!;
        self.observations[index*2+1]=gpui::window_lifecycle_observation::observe_activation{Model,Session*}(&self.app,self.model,origin,self,&window_changed)!;
    }
    self.runtime.init(&self.app)!;self.runtime_ready=true;
    (void)platform::application::callbacks::subscribe{Session*}(&self.runtime,platform::application::CallbackKind.LAUNCH,self,&lifecycle)!;
    (void)platform::application::callbacks::subscribe{Session*}(&self.runtime,platform::application::CallbackKind.QUIT,self,&lifecycle)!;
    self.runtime.start()!;
}
fn void? semantic_edit(ui::accessibility::capture::View{Model,Session*} capture,ModelContext model,ui::accessibility::Control control,ui::accessibility::Event event)
{Session* session=capture.read()!;Model value=model.read()!;edit::Change changed=control.edit(session.controller,&value.search)!;if(changed.changed())model.set(value)!;}
fn void? semantic_input(ModelContext model,el::Tree* tree,input::Event event,ui::Action action)
{Model value=model.read()!;value.session.pending_action=action;}
fn bool? Session.accessibility_request(&self,ui::windows::AnyWindowHandle window,accessibility::ActionRequest request)
{
    // This checked preflight invokes no application callback. Keep its stale
    // publication handling separate so callback faults always propagate.
    if(catch error=el::semantic_publication(&ui::windows::access(window)!.tree,request))
    {
        // Earlier queued work may have committed a new publication. Expired
        // native input has no callback authority; other faults remain visible.
        if(error==accessibility::STALE_NODE || error==ui::accessibility::STALE_SEMANTICS)return false;
        return error~;
    }
    ui::accessibility::window::Result{Model} result=ui::accessibility::window::dispatch{Model}(ui::window::downcast{Model}(window)!,request,&semantic_input)!;
    self.finish_key()!;
    return result.delivered || result.fallback!=accessibility::Builtin.NONE;
}
fn void? Session.pump_accessibility(&self,ui::windows::AnyWindowHandle window)
{
    accessibility::ActionRequest[] requests=mem::new_array(accessibility::ActionRequest,16);defer mem::free(requests);
    uint count=self.desktop.drain_accessibility_actions(window,requests)!;
    foreach(request:requests[:count])
    {
        (void)self.accessibility_request(window,request)!;
    }
}
fn void? Session.key_step(&self,ui::windows::KeyStep step,ui::windows::KeyControl control,ModelContext context)
{
    if(step.phase==ui::windows::KeyPhase.ACTION){self.pending_action=step.action.action;control.stop_propagation()!;return;}
    if(step.phase!=ui::windows::KeyPhase.RAW)return;
    if(step.event.kind==input::Kind.KEY_DOWN && step.event.key==input::Key.ESCAPE && !self.controller.composing)
    {self.quit=true;control.stop_propagation()!;return;}
    Model value=context.read()!;
    if(value.screen!=Screen.LIBRARY || !control.window.handle.id.equals(self.window.id))return;
    el::Key[5] path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)3,(el::Key)50};
    bool composing=self.controller.composing;
    edit::DispatchOutcome changed=control.edit(self.controller,self.tree.find(path[..])!,&value.search,self.headless?(clipboard::Service){}:clipboard::system())!;
    if(changed.change.changed())context.set(value)!;
    if(changed.change.changed() || composing!=self.controller.composing || step.event.kind==input::Kind.COMPOSITION_UPDATE)self.app.invalidate()!;
}
fn void? Session.finish_key(&self)
{
    ui::Action action=self.pending_action;bool search=self.pending_search;self.pending_action=(ui::Action)0;self.pending_search=false;
    if(search){self.focus_search()!;}else if(action){self.action(action)!;}
    (void)self.refresh()!;
}
fn bool? Session.route_key(&self,input::Event event,bool* consumed,desktop::RoutedBatch* supplied=null,uint index=0)
{
    desktop::RoutedBatch* batch=supplied;if(!batch){batch=mem::new(desktop::RoutedBatch);batch.window=self.window;batch.input.count=1;batch.input.storage[0]=event;}
    defer if(!supplied)mem::free(batch);
    if(!supplied && self.headless)
    {
        TestTarget* target=&self.test_desktop.targets[0];target.width=self.size.width;target.height=self.size.height;target.scale=self.scale;
        if(event.kind==input::Kind.KEY_DOWN){event.key_ticket={target.id,++target.sequence};event.key_text.mode=input::KeyTextMode.PREVIEW;}
        target.event=event;target.queued=true;
        ensure(self.desktop.next(batch,false)! == desktop::Step.INPUT,"Copied headless input travels through the same Host poll/Window route");
    }
    ui::windows::KeyDispatchResult result=desktop::keys::@dispatch_typed_when{Model}(&self.desktop,batch,index,self.model,self.keymap,self.app.now()!,self.controller.composing;ui::windows::KeyStep step,ui::windows::KeyControl control,ModelContext model,ui::windows::Context window)
    {self.key_step(step,control,model)!;}!;
    *consumed=result.consumed;self.finish_key()!;return self.quit;
}
fn void? Session.expire_keys(&self,ui::windows::AnyWindowHandle handle={})
{
    if(!handle.registry)handle=self.window;
    (void)desktop::keys::@expire_typed_when{Model}(&self.desktop,handle,self.model,self.keymap,self.app.now()!,self.controller.composing;ui::windows::KeyStep step,ui::windows::KeyControl control,ModelContext model,ui::windows::Context window)
    {self.key_step(step,control,model)!;}!;
    self.finish_key()!;
}
fn void? workbench_checks(bool native=false)
{
    for(uint closing=0;closing<2;closing++)
    {
        Session* probe=mem::new(Session);defer mem::free(probe);probe.init(!native)!;defer probe.dispose();
        (void)probe.refresh()!;
        ensure(probe.launches==1 && probe.runtime.status()!.phase==platform::application::Phase.RUNNING,"Workbench starts one owned application Runtime");
        ensure(probe.window.info()!.entity_dependencies>0 && probe.inspector.info()!.entity_dependencies>0,"Both real Window roots capture the common model dependency");
        if(native)
        {
            ui::windows::AnyWindowHandle[2] handles={probe.window,probe.inspector};
            foreach(window:handles){platform::windowing::State state=probe.desktop.window_state(window)!;ensure(!state.visible && !state.active,"Native proof leaves both windows hidden and nonactivating");}
        }
        ensure(probe.desktop.draw()! == 2,"Both committed workbench scenes reach their Host desktop targets");
        probe.action((ui::Action)(ITEM_ACTION+2))!;probe.action(PRIMARY)!;probe.action(NAV_LIBRARY)!;(void)probe.refresh()!;
        ensure(probe.job.token.app && probe.motion.request.app,"Close proof has pending background work and a presentation callback");
        desktop::RoutedBatch* batch=mem::new(desktop::RoutedBatch);defer mem::free(batch);
        batch.window=closing?probe.inspector:probe.window;batch.input.count=1;batch.input.storage[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.modifiers=input::CONTROL};bool consumed;
        (void)probe.route_key(batch.input.storage[0],&consumed,batch)!;
        ensure(consumed && ui::windows::access(batch.window)!.tree.state.chords.resolver.buffered.count==1,"Closing target owns an actual named typed pending chord");
        if(!native)
        {
            TestTarget* target=&probe.test_desktop.targets[closing];
            target.event={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={target.id,++target.sequence},.key_text={.mode=input::KeyTextMode.PREVIEW}};target.queued=true;
            ensure(probe.desktop.next(batch,false)! == desktop::Step.INPUT && ui::windows::access(batch.window)!.desktop.pending.present(),"Close proof also captures an unresolved injected native key ticket");
        }
        gpui::FrameHandle frame=probe.motion.request;
        uint notices=probe.bounds_notices;batch.window.bounds_changed()!;
        batch.window.remove()!;
        ensure(probe.observations[closing*2].status()!.phase==gpui::SubscriptionPhase.CANCELLED && probe.observations[closing*2+1].status()!.phase==gpui::SubscriptionPhase.CANCELLED,"Removing either Window retires its bound subscriptions before queued notice delivery");
        if(closing)
        {probe.inspector={};(void)probe.refresh()!;ensure(probe.bounds_notices==notices && probe.model.read(&probe.app)!.running,"Closing inspector preserves the primary model/work and drops its queued callback");}
        probe.dispose();
        ensure(probe.quits==1 && probe.app.live_resources==0,"Window/job/frame/root cleanup finishes Runtime exactly once and releases all App resources");
        if(!native)ensure(probe.test_desktop.closes==2,"Injected Host closes both targets exactly once in either close order");
        if(catch error=frame.status()){ensure(error==gpui::APP_CLOSED,"Copied pending frame fails checked after application cleanup");}else{ensure(false,"Closed workbench must reject old callbacks");}
    }
    io::printn(native?"Hidden workbench passed: two real nonactivating Host windows, shared roots, pending chord/job/frame, close either, retired observers and checked cleanup.":"Injected workbench passed: two Host windows, shared roots, pending chord/job/frame, close either, retired observers and checked cleanup.");
}
fn void? keyboard_workbench_check()
{
    Session* probe=mem::new(Session);defer mem::free(probe);probe.init(true)!;defer probe.dispose();(void)probe.refresh()!;
    desktop::RoutedBatch* batch=mem::new(desktop::RoutedBatch);defer mem::free(batch);batch.window=probe.inspector;batch.input.count=1;
    batch.input.storage[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.modifiers=input::CONTROL};bool consumed;
    (void)probe.route_key(batch.input.storage[0],&consumed,batch)!;headless_time+=1500;probe.expire_keys(probe.inspector)!;
    ensure(consumed && probe.model.read(&probe.app)!.screen==Screen.LIBRARY && probe.typed_commands==1,"Inspector expiry delivers the named typed short binding to the shared model");
    (void)probe.route_key(batch.input.storage[0],&consumed,batch)!;batch.input.storage[0].key=input::Key.S;
    (void)probe.route_key(batch.input.storage[0],&consumed,batch)!;
    ensure(consumed && probe.model.read(&probe.app)!.screen==Screen.SETTINGS && probe.typed_commands==2,"Inspector typed chord resolves the longer settings command through its real root");
    (void)probe.refresh()!;
    input::keyboard::Snapshot* french=mem::new(input::keyboard::Snapshot);defer mem::free(french);
    input::keyboard::Entry[1] labels={{.key=input::Key.DIGIT_2,.plain=input::keyboard::label("é")!, .shifted=input::keyboard::label("2")!}};
    input::keyboard::snapshot("0000040c",labels[..],french)!;(void)probe.keymap.set_keyboard(french)!;
    (void)probe.route_key({.kind=input::Kind.KEY_DOWN,.key=input::Key.DIGIT_2,.modifiers=input::CONTROL|input::SHIFT},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.screen==Screen.LIBRARY && probe.typed_commands==3,"Production logical digit follows injected French Shift mapping through issued Host ticket");
    (void)probe.refresh()!;(void)probe.handle({.kind=input::Kind.FOCUS_IN},&consumed)!;(void)probe.refresh()!;
    (void)probe.route_key({.kind=input::Kind.KEY_DOWN,.key=input::Key.DIGIT_1,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.screen==Screen.OVERVIEW && probe.typed_commands==4,"Production focus refresh restores current headless layout before the next logical shortcut");
    io::printn("Workbench keyboard passed: inspector named typed expiry/chord updates the shared model.");
}
fn void? semantic_workbench_check()
{
    Session* probe=mem::new(Session);defer mem::free(probe);probe.init(true)!;defer probe.dispose();
    probe.window.enable_accessibility("Waypoint test")!;(void)probe.window.request_accessibility(true)!;
    probe.focus_search()!;
    accessibility::Snapshot* snapshot=mem::new(accessibility::Snapshot);defer mem::free(snapshot);probe.window.copy_accessibility_snapshot(snapshot)!;
    accessibility::NodeId editor;
    foreach(node:snapshot.data.nodes[:snapshot.data.count])if(snapshot.has_string(node.id,accessibility::StringProperty.AUTHOR_ID)! && snapshot.string(node.id,accessibility::StringProperty.AUTHOR_ID)! == "waypoint-search")editor=node.id;
    ensure(editor!=accessibility::ROOT,"Production Library editor projects its semantic identity");
    accessibility::ActionRequest request={snapshot.stamp(editor)!,accessibility::Action.SET_VALUE,accessibility::value_data("North")!};
    ensure(probe.accessibility_request(probe.window,request)! && probe.model.read(&probe.app)!.search.value()! == "North","Scoped semantic editor uses the production controller, history and shared model");
    uint history=probe.controller.history.count;
    ensure(!probe.accessibility_request(probe.window,request)! && probe.controller.history.count==history && probe.model.read(&probe.app)!.search.value()! == "North","Duplicate old native semantic request is dropped without another edit or history record");
    (void)probe.refresh()!;bool consumed;(void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.Z,.modifiers=input::CONTROL},&consumed)!;
    ensure(probe.model.read(&probe.app)!.search.value()! == "","Keyboard undo uses the same semantic-edit history");
    io::printn("Workbench accessibility passed: production SetValue, shared controller/model, expired-request drop and keyboard undo.");
}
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
    el::Key[5] dpi_path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)3,(el::Key)50};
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
    el::Key[6] list_path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)3,(el::Key)70,(el::Key)1};el::ElementId list=session.tree.find(list_path[..])!;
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
    el::Key[5] overview_path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)2,(el::Key)10};session.tree.focus(session.tree.find(overview_path[..])!)!;(void)session.refresh()!;
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.ENTER},&consumed)!;
    (void)session.handle({.kind=input::Kind.KEY_UP,.key=input::Key.ENTER},&consumed)!;
    ensure(session.model.read(&session.app)!.screen==Screen.OVERVIEW,"Keyboard activation runs the same production navigation action as pointer clicks");
    session.check_motion()!;motion_cleanup_check()!;
    workbench_checks()!;keyboard_workbench_check()!;semantic_workbench_check()!;
    io::printfn("Waypoint headless passed: %d production frames, all screens/skins/sizes, pointer+keyboard+text+scroll, async verify/cancel, settings, presentation-driven finite motion/reduced-motion/idle/cancel and checked cleanup.",session.frames);
}

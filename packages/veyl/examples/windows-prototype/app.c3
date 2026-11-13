module waypoint;
import gpui @public, gpui::desktop, gpui::entity, gpui::tasks, gpui::background, gpu, ui, ui::elements @public, ui::text_input;
import image, input, text, text::composition, text::editing, platform, platform::clipboard, platform::windowing, platform::services, std::io, std::math, libc;
import ui::view,ui::views,ui::windows @public,platform::application,platform::application::callbacks,platform::application::callback_values;
import platform::desktop @public,platform::wake @public,input::typed_named_bindings,input::typed_bindings,input::bindings,input::context,input::keyboard;
import gpui::typed_action,gpui::desktop::keys,ui::window::typed_actions,ui::window::action_capture;
import gpui::window_lifecycle_observation,gpui::lifecycle_values;
import ui::input_handler,ui::input_handler::capture,text::unicode;
import ui::processor;
import ui::window::should_close,ui::window::close_capture;
import ui::accessibility @public,ui::accessibility::capture,ui::accessibility::window,ui::window @public,accessibility @public;
alias el=module ui::elements;
alias edit=module text::editing;
alias ih=module ui::input_handler;
struct DensityRequest {bool dense;}
struct DensityResult {bool changed,dense;}
alias DensityRegistry=ui::processor::Registry{Model,uint,DensityRequest,DensityResult};
alias DensityProcessor=ui::processor::Processor{Model,uint,DensityRequest,DensityResult};
struct Session
{
    gpui::App app; ModelStore* store; ModelEntity model; el::Tree* tree;
    desktop::Host desktop; ui::views::Registry views;ui::windows::AnyWindowHandle window,inspector;
    platform::application::Runtime runtime;
    input::typed_named_bindings::NamedKeymap* keymap;
    bool desktop_ready,views_ready,runtime_ready;
    uint launches,quits,sleeps,wakes,bounds_notices,activation_notices,typed_commands;
    uint[2] close_callbacks;
    ui::Action pending_action; bool pending_search;
    TestDesktop test_desktop;
    ui::accessibility::Registry semantic_handlers;ui::accessibility::Handler[3] semantic_edits,notes_semantic_edits;bool semantics_ready;
    ih::Registry text_handlers;ih::Handler search_input,notes_input;bool text_handlers_ready;uint input_requests;
    DensityRegistry density_processors;DensityProcessor density_processor;bool density_processors_ready;
    gpui::Subscription[4] observations;
    image::Registry images; image::Owner art,preview_art; ui::text_input::Controller* controller;NotesController* notes;
    image::Player preview_player;image::PlaybackStep preview_step;gpui::FrameHandle preview_request;uint preview_callbacks;
    tasks::Task{uint} job;desktop::PromptTask info_prompt;desktop::PathTask folder_dialog,export_dialog; uint chunk; input::Size size;
    float scale; // Monitor density; size is device pixels, UI is logical.
    text::TextSystem text_system;
    ui::GlyphRenderContext glyph_context;
    text::SubpixelSettings glyph_settings;
    bool app_ready,text_ready,text_bound,store_ready,tree_ready,images_ready,headless;
    platform::services::Path folder,export_path; // Copied app-owned dialog values.
    clipboard::Service clipboard_service;String clipboard_note;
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
    if(self.info_prompt.token.app){self.info_prompt.cancel()!!;self.info_prompt.release()!!;}
    if(self.folder_dialog.token.app){self.folder_dialog.cancel()!!;self.folder_dialog.release()!!;}
    if(self.export_dialog.token.app){self.export_dialog.cancel()!!;self.export_dialog.release()!!;}
    if(self.motion.request.app)self.motion.request.dispose();
    if(self.preview_request.app)self.preview_request.dispose();
    if(self.job.token.app){self.job.cancel()!!;self.job.release()!!;}
    if(self.runtime_ready){if(self.runtime.status()!!.phase==platform::application::Phase.RUNNING)self.runtime.finish()!!;self.runtime.dispose();self.runtime_ready=false;}
    if(self.desktop_ready){self.desktop.close()!!;self.desktop_ready=false;self.tree=null;self.tree_ready=false;}
    if(self.keymap){self.keymap.release()!!;mem::free(self.keymap);self.keymap=null;}
    if(self.views_ready){self.views.close()!!;self.views_ready=false;}
    if(self.semantics_ready){foreach(&handler:self.semantic_edits)handler.dispose();foreach(&handler:self.notes_semantic_edits)handler.dispose();self.semantic_handlers.dispose();self.semantics_ready=false;}
    if(self.text_handlers_ready){self.search_input.dispose();self.notes_input.dispose();self.text_handlers.dispose();self.text_handlers_ready=false;}
    if(self.density_processor.registry)self.density_processor.release()!!;
    if(self.density_processors_ready){self.density_processors.close()!!;self.density_processors_ready=false;}
    if(self.model.store)self.model.release()!!;
    if(self.store_ready){self.store.close()!!;self.store_ready=false;}
    mem::free(self.store);self.store=null;
    if(self.art.registry)self.art.release()!!;
    if(self.preview_art.registry)self.preview_art.release()!!;
    if(self.images_ready){self.images.close()!!;self.images_ready=false;}
    mem::free(self.controller);self.controller=null;mem::free(self.notes);self.notes=null;
    if(self.text_bound){self.app.unbind_text_system()!!;self.text_bound=false;}
    if(self.app_ready){self.app.close()!!;self.app_ready=false;}
    if(self.text_ready){self.text_system.close()!!;self.text_ready=false;}
}
fn void? Session.init(&self,bool headless,platform::desktop::Driver* injected=null,platform::desktop::WindowServices* injected_services=null,clipboard::Service* injected_clipboard=null)
{
    self.headless=headless;self.size={1160,780};self.scale=1;
    self.clipboard_service=injected_clipboard?*injected_clipboard:headless?(clipboard::Service){}:clipboard::system();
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
    self.density_processors.init(&self.app)!;self.density_processors_ready=true;
    self.model.@update(&self.app;ModelContext model)
    {self.density_processor=ui::processor::bind{Model,uint,DensityRequest,DensityResult}(&self.density_processors,model,0,&process_density)!;}!;
    self.motion.init(self.model.read(&self.app)!);
    self.images.init()!;self.images_ready=true;self.art=make_art(&self.images)!;
    self.preview_art=image::decode(&self.images,$embed("assets/preview.gif"))!;
    self.preview_step=self.preview_player.sample(self.preview_art,self.app.now()!,initial.reduced_motion,true)!;
    self.controller=mem::new(ui::text_input::Controller);self.notes=mem::new(NotesController);
    self.text_handlers.init(&self.app)!;self.text_handlers_ready=true;
    self.search_input=ui::input_handler::capture::bind{Model,Session*}(&self.text_handlers,self.model.downgrade()!,self,&search_input_request)!;
    self.notes_input=ui::input_handler::capture::bind{Model,Session*}(&self.text_handlers,self.model.downgrade()!,self,&notes_input_request)!;
    self.init_workbench(injected,injected_services)!;
}
fn el::ElementId? Session.search_element(&self)
{el::Key[5] path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)3,(el::Key)50};return self.tree.find(path[..]);}
// This application adapter shares the existing single-line model and history.
// The engine's provider contract also admits independent multiline editors.
fn void? search_input_request(ui::input_handler::capture::View{Model,Session*} capture,ModelContext model,ih::Control control,ih::Request request)
{
    Session* session=capture.read()!;session.input_requests++;
    Model value=model.read()!;el::ElementId field=session.search_element()!;
    bool mutation=request.kind==ih::Kind.REPLACE_TEXT||request.kind==ih::Kind.REPLACE_AND_MARK||request.kind==ih::Kind.BEGIN_COMPOSITION||request.kind==ih::Kind.UNMARK;
    if(mutation&&!session.controller.target.equals(field))
    {session.controller.history.clear();session.controller.target=field;(void)session.controller.cancel_composition();}
    text::composition::Preview preview;String displayed=value.search.value()!;edit::Selection selected=value.search.selection()!;
    if(session.controller.composition.active)
    {preview=session.controller.composition.preview(&value.search)!;displayed=preview.value()!;selected=preview.selected;}
    uint low=selected.anchor<selected.caret?selected.anchor:selected.caret;uint high=selected.anchor>selected.caret?selected.anchor:selected.caret;
    switch(request.kind)
    {
        case ih::Kind.ACCEPTS_INPUT:control.accept(value.screen==Screen.LIBRARY)!;
        case ih::Kind.SELECTED_RANGE:control.selected({unicode::utf16_offset(displayed,low)!,unicode::utf16_offset(displayed,high)!},selected.anchor>selected.caret)!;
        case ih::Kind.MARKED_RANGE:
            if(session.controller.composition.active)control.range({unicode::utf16_offset(displayed,preview.marked.start)!,unicode::utf16_offset(displayed,preview.marked.end)!})!;
        case ih::Kind.TEXT_FOR_RANGE:
            if(!request.range.present)return;
            uint start=unicode::utf8_offset(displayed,request.range.value.start)!;uint end=unicode::utf8_offset(displayed,request.range.value.end)!;
            control.text(displayed[start:end-start],request.range.value)!;
        case ih::Kind.BOUNDS_FOR_RANGE:
            if(!request.range.present)return;
            uint start=unicode::utf8_offset(displayed,request.range.value.start)!;uint end=unicode::utf8_offset(displayed,request.range.value.end)!;
            control.bounds(session.tree.text_range_bounds(field,start,end)!)!;
        case ih::Kind.SELECTION_BOUNDS:
            ui::Rect[1] bounds={session.tree.text_range_bounds(field,low,high)!};control.rectangles(bounds[..])!;
        case ih::Kind.INDEX_FOR_POINT:
            text::TextHit hit=session.tree.text_hit(field,request.x,request.y)!;control.index(unicode::utf16_offset(displayed,hit.offset)!)!;
        case ih::Kind.BEGIN_COMPOSITION:
            (void)session.controller.cancel_composition();session.controller.cancel_pointer();
            session.controller.composition.begin(&value.search)!;session.controller.composing=true;control.accept()!;
        case ih::Kind.UNMARK:(void)session.controller.cancel_composition();control.accept()!;
        case ih::Kind.REPLACE_TEXT:
        case ih::Kind.REPLACE_AND_MARK:
            if(!unicode::single_line(request.text)){control.accept(false)!;return;}
            bool selection_changed=false;
            if(request.range.present)
            {
                // Explicit replacements during preedit need application policy;
                // refuse rather than reinterpret offsets in the base text.
                if(session.controller.composition.active)return ih::INVALID_REQUEST~;
                uint start=unicode::utf8_offset(displayed,request.range.value.start)!;uint end=unicode::utf8_offset(displayed,request.range.value.end)!;
                selection_changed=session.controller.history.select(&value.search,start,end)!.changed();
            }
            if(request.kind==ih::Kind.REPLACE_AND_MARK)
            {
                text::composition::Session updated=session.controller.composition;
                if(!updated.active)updated.begin(&value.search)!;
                uint anchor=request.selection.present?unicode::utf8_offset(request.text,request.selection.value.start)!:(uint)request.text.len;
                uint caret=request.selection.present?unicode::utf8_offset(request.text,request.selection.value.end)!:anchor;
                updated.update(&value.search,request.text,anchor,caret)!;
                if(selection_changed)model.set(value)!;
                session.controller.composition=updated;session.controller.composing=true;
            }
            else
            {
                edit::Change change;
                if(session.controller.composition.active){change=session.controller.composition.commit(&value.search,&session.controller.history,request.text)!;}
                else{change=session.controller.history.replace(&value.search,request.text)!;}
                session.controller.composing=false;
                if(change.changed() || selection_changed)model.set(value)!;
            }
            control.accept()!;
    }
}
fn void? Session.publish(&self,Model value)
{
    self.sync_motion(value)!;
    self.sync_preview(value)!;
    self.model.@update(&self.app;ModelContext context){context.set(value)!;}!;
    self.app.invalidate()!;
}
// The processor explicitly retains its shared model target until release.
// The caller supplies Window authority; the typed receipt controls redraw work.
fn DensityResult? process_density(ui::processor::View{Model,uint,DensityRequest,DensityResult} capture,ModelContext model,DensityRequest request,ui::windows::Context window)
{
    Model value=model.read()!;
    if(value.dense==request.dense)return {false,value.dense};
    value.dense=request.dense;model.set(value)!;window.refresh()!;
    return {true,value.dense};
}
fn DensityResult? Session.set_density(&self,bool dense)
{
    DensityResult result=self.density_processor.invoke({dense},self.window,&self.app)!;
    if(result.changed)self.app.invalidate()!;
    return result;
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
    if(!action || action==SEARCH || action==NOTES)return;
    if(action>=WINDOW_MIN && action<=WINDOW_CLOSE)
    {
        if(action==WINDOW_CLOSE){self.quit=true;return;}
        if(self.headless)return;
        platform::windowing::State state=self.desktop.window_state(self.window)!;
        platform::windowing::Command command=action==WINDOW_MIN?platform::windowing::Command.MINIMIZE:action==WINDOW_FULL?platform::windowing::Command.TOGGLE_FULLSCREEN:state.maximized?platform::windowing::Command.RESTORE:platform::windowing::Command.MAXIMIZE;
        self.desktop.window_command(self.window,command)!;return;
    }
    Model value=self.model.read(&self.app)!;
    if(action==CHANGE_DENSITY){(void)self.set_density(!value.dense)!;return;}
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
    {value.screen=bitcast((uint)action-1,Screen);(void)self.controller.cancel_composition();self.controller.cancel_pointer();(void)self.notes.cancel_composition();self.notes.drag=false;}
    else if((uint)action>=ITEM_ACTION && (uint)action<ITEM_ACTION+8){value.selected=(uint)action-ITEM_ACTION;value.preview=false;}
    else if(action==CHANGE_SKIN)
    {
        value.skin=value.skin==Skin.GLACIER?Skin.COPPER:Skin.GLACIER;
        if(!self.headless)self.desktop.set_window_title(self.window,value.skin==Skin.GLACIER?"Waypoint / Glacier | GPUI C3":"Waypoint / Copper | GPUI C3")!;
    }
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
    self.sync_preview(self.model.read(&self.app)!)!;
    // Roots and their retained trees belong to Host in both execution modes.
    ui::GlyphRenderContext context=self.glyph_context;
    if(self.headless)self.tree.set_glyph_render_context(context,self.glyph_settings)!;
    (void)self.app.flush()!;self.poll_job()!;(void)self.app.flush()!;
    // Timer activation can finish a foreground future in the second flush.
    // Consume ready service results before deciding that this turn is idle.
    self.poll_info_prompt()!;self.poll_path_dialogs()!;(void)self.app.flush()!;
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
    if(action && action!=SEARCH && action!=NOTES)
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
        edit::Change changed=self.controller.dispatch(self.tree,field,&value.search,event,self.clipboard_service)!;
        if(changed.changed())self.publish(value)!;
        if(changed.changed() || was_composing!=self.controller.composing || event.kind==input::Kind.COMPOSITION_UPDATE)self.app.invalidate()!;
        if(event.kind==input::Kind.KEY_DOWN && changed.changed())*consumed=true;
    }
    if(value.screen==Screen.OVERVIEW)
    {edit::Change changed=self.notes.pointer(self,event,&value.notes)!;if(changed.changed())self.publish(value)!;}
    if(event.kind==input::Kind.KEY_DOWN && (event.key==input::Key.TAB || ((event.key==input::Key.ENTER || event.key==input::Key.SPACE) && !self.tree.edit_action()!))) *consumed=true;
    (void)self.refresh()!;return false;
}
fn void ensure(bool condition,String message)
{if(!condition){io::eprintfn("Waypoint headless check failed: %s",message);libc::exit(1);}}
// Injected desktop adapter exercises the actual Host/Window/root ownership path
// without creating, focusing or sending input to any operating-system window.
struct TestTarget {int x;uint width,height;float scale;bool closed,alive,queued,inactive;uint draws,id;input::Event event;input::KeyTicket pending;ulong sequence;platform::windowing::CloseRequest close_request;}
struct TestDesktop {TestTarget[2] targets;uint opens,closes,keys;uint[2] close_acks;bool fail_close_ack;}
fn void*? test_open(void* user,String title,uint width,uint height)
{TestDesktop* test=user;TestTarget* target=&test.targets[test.opens++];*target={.width=width,.height=height,.scale=1,.alive=true,.id=test.opens};return target;}
fn void test_close(void* user,void* value)
{TestDesktop* test=user;TestTarget* target=value;ensure(!target.closed,"Host releases each injected native target once");target.closed=true;test.closes++;}
fn bool? test_poll(void* user,void* value,input::Batch* output,bool wait,uint timeout,platform::wake::Signal signal)
{TestTarget* target=value;if(target.pending.present())return input::KEY_PENDING~;*output={.size={target.width,target.height}};if(target.queued){output.count=1;output.storage[0]=target.event;target.pending=target.event.key_ticket;target.queued=false;}return target.alive;}
// Ready (undelivered) BOUNDS notices routed to one window.
fn uint ready_bounds_notices(gpui::App* app,ui::windows::AnyWindowHandle window)
{
    gpui::WindowRoute route=ui::windows::window_route(window);gpui::WindowLifecycleState* state=app.window_lifecycle;uint result;
    foreach(i,ready:state.ready_notices)if(ready && state.notices[i].kind==gpui::WindowNoticeKind.BOUNDS && gpui::same_window_route(state.notices[i].route,route))result++;
    return result;
}
fn platform::windowing::State? test_query(void* user,void* value)
{TestTarget* target=value;return {.bounds={target.x,0,target.width,target.height},.restore_bounds={0,0,target.width,target.height},.dpi=(uint)(96*target.scale),.scale=target.scale,.awareness=platform::windowing::DpiAwareness.PER_MONITOR_V2,.visible=true,.active=!target.inactive,.close_request=target.close_request};}
fn bool? test_draw(void* user,void* value,gpu::Quad[] quads,char[] text,char[] images)
{TestTarget* target=value;gpu::validate_scene(quads,text,images)!;target.draws++;return true;}
fn bool? test_draw_pages(void* user,void* value,gpu::Quad[] quads,char[] text,char[] images,image::Page[] pages)
{TestTarget* target=value;gpu::validate_scene(quads,text,images,pages)!;target.draws++;return true;}
fn void? test_key(void* user,void* value,input::KeyTicket ticket,bool consumed)
{TestDesktop* test=user;TestTarget* target=value;ensure(target.pending.window==ticket.window && target.pending.sequence==ticket.sequence,"Injected key decisions settle the exact native ticket once");target.pending={};test.keys++;}
fn bool? test_text(void* user,void* value,input::TextInput text)=>false;
struct WorkbenchClose {Session* session;ui::windows::AnyWindowHandle target;uint index;}
fn bool? accept_workbench_close(ui::window::close_capture::View{WorkbenchClose} capture,ModelContext model,ui::windows::Context window)
{
    WorkbenchClose value=capture.read()!;
    if(!window.info()!.id.equals(value.target.id) || model.read()!.session!=value.session)return gpui::WRONG_APP~;
    value.session.close_callbacks[value.index]++;return true;
}
fn void? Session.install_close_callbacks(&self)
{
    ui::windows::AnyWindowHandle[2] handles={self.window,self.inspector};
    foreach(index,window:handles)
    {
        // Window owns the callback capture; the returned token only grants
        // optional cancellation and requires no separate owner in Session.
        (void)ui::window::should_close::on_should_close{Model,WorkbenchClose}(window,self.model,{self,window,(uint)index},&accept_workbench_close)!;
    }
}
fn bool Session.closed_window(&self,ui::windows::AnyWindowHandle window)
{
    if(window.id.equals(self.window.id))return true;
    if(window.id.equals(self.inspector.id))self.inspector={};
    return false;
}
struct WorkbenchCommand {ui::Action action;bool search;}
fn bool WorkbenchCommand.equals(self,WorkbenchCommand other)=>self.action==other.action && self.search==other.search;
fn void? command(ui::window::action_capture::View{Session*} capture,gpui::ActionView action,el::ActionEntry entry,ui::windows::ActionControl control,ModelContext model,ui::windows::Context window)
{Session* session=capture.read()!;WorkbenchCommand value=typed_action::downcast{WorkbenchCommand}(action)!.read()!;session.pending_action=value.action;session.pending_search=value.search;session.typed_commands++;}
fn bool? lifecycle(platform::application::callback_values::View{Session*} capture,platform::application::Runtime* runtime,platform::application::Event event)
{
    Session* session=capture.read()!;
    switch(event.kind)
    {
        case platform::application::CallbackKind.LAUNCH: session.launches++;
        case platform::application::CallbackKind.QUIT: session.quits++;
        case platform::application::CallbackKind.SYSTEM_SLEEP: session.sleeps++;
        case platform::application::CallbackKind.SYSTEM_WAKE: session.wakes++;session.app.invalidate()!;
        default: {}
    }
    return true;
}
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
    foreach(index,action:edits)self.notes_semantic_edits[index]=ui::accessibility::capture::bind{Model,Session*}(&self.semantic_handlers,action,self.model.downgrade()!,self,&notes_semantic_edit)!;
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
    // Query-only headless drivers retain the manual/no-request path. Native
    // Host windows and capable injected drivers use the same typed callback.
    if((injected && injected_services.query && injected_services.close) || (!injected && !self.headless))self.install_close_callbacks()!;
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
    if(!self.headless)
    {
        (void)platform::application::callbacks::subscribe{Session*}(&self.runtime,platform::application::CallbackKind.SYSTEM_SLEEP,self,&lifecycle)!;
        (void)platform::application::callbacks::subscribe{Session*}(&self.runtime,platform::application::CallbackKind.SYSTEM_WAKE,self,&lifecycle)!;
    }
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
    if(step.event.kind==input::Kind.KEY_DOWN && step.event.key==input::Key.ESCAPE && !self.controller.composing && !self.notes.composition.active)
    {self.quit=true;control.stop_propagation()!;return;}
    Model value=context.read()!;
    if(value.screen==Screen.OVERVIEW && control.window.handle.id.equals(self.window.id))
    {
        if(!step.default_prevented && self.tree.focused()!.equals(self.notes_element()!))
        {edit::DispatchOutcome changed=self.notes.key(self,step.event,&value.notes)!;if(changed.change.changed())context.set(value)!;if(changed.handled){control.prevent_default()!;self.app.invalidate()!;}}
        return;
    }
    if(value.screen!=Screen.LIBRARY || !control.window.handle.id.equals(self.window.id))return;
    el::Key[5] path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)3,(el::Key)50};
    bool composing=self.controller.composing;
    edit::DispatchOutcome? result=control.edit(self.controller,self.tree.find(path[..])!,&value.search,self.clipboard_service);
    if(catch error=result)
    {
        // A busy/unavailable clipboard or inadmissible paste is recoverable UI
        // feedback. History admits the copy/read before changing the model.
        bool clipboard_key=step.event.kind==input::Kind.KEY_DOWN && (step.event.modifiers & input::CONTROL) &&
            (step.event.key==input::Key.C || step.event.key==input::Key.X || step.event.key==input::Key.V);
        if(!clipboard_key)return error~;
        if(error==clipboard::UNAVAILABLE || error==clipboard::PLATFORM_FAILED){self.clipboard_note="Clipboard unavailable. Try again.";}
        else if(error==edit::INVALID_TEXT || error==clipboard::INVALID_TEXT){self.clipboard_note="Search accepts single-line text only.";}
        else if(error==edit::CAPACITY || error==clipboard::CAPACITY){self.clipboard_note="Clipboard text is too long for search.";}
        else {return error~;}
        self.app.invalidate()!;control.stop_propagation()!;return;
    }
    edit::DispatchOutcome changed=result;
    if(changed.handled && self.clipboard_note.len){self.clipboard_note="";self.app.invalidate()!;}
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
    ui::windows::KeyDispatchResult result=desktop::keys::@dispatch_typed_when{Model}(&self.desktop,batch,index,self.model,self.keymap,self.app.now()!,self.controller.composing || self.notes.composition.active;ui::windows::KeyStep step,ui::windows::KeyControl control,ModelContext model,ui::windows::Context window)
    {self.key_step(step,control,model)!;}!;
    *consumed=result.consumed;self.finish_key()!;return self.quit;
}
fn void? Session.expire_keys(&self,ui::windows::AnyWindowHandle handle={})
{
    if(!handle.registry)handle=self.window;
    (void)desktop::keys::@expire_typed_when{Model}(&self.desktop,handle,self.model,self.keymap,self.app.now()!,self.controller.composing || self.notes.composition.active;ui::windows::KeyStep step,ui::windows::KeyControl control,ModelContext model,ui::windows::Context window)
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
        uint bounds=ready_bounds_notices(&probe.app,batch.window);
        if(!native)
        {
            TestTarget* target=&probe.test_desktop.targets[closing];target.x+=16;
            target.event={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={target.id,++target.sequence},.key_text={.mode=input::KeyTextMode.PREVIEW}};target.queued=true;
            ensure(probe.desktop.next(batch,false)! == desktop::Step.INPUT && ui::windows::access(batch.window)!.desktop.pending.present(),"Close proof also captures an unresolved injected native key ticket");
        }
        else
        {
            platform::windowing::State state=probe.desktop.window_state(batch.window)!;
            probe.desktop.resize_window(batch.window,state.bounds.width+16,state.bounds.height)!;
            desktop::RoutedBatch* resized=mem::new(desktop::RoutedBatch);defer mem::free(resized);
            for(uint poll=0;poll<16 && probe.desktop.next(resized,false)! != desktop::Step.IDLE;poll++){}
        }
        // Injected: a move-only change, which only the Host producer announces.
        // Native: a resize, announced once (DPI layout and producer do not
        // double-publish). No manual bounds_changed either way.
        ensure(ready_bounds_notices(&probe.app,batch.window)==bounds+1,"Host producer queues exactly one bounds notice for the closing window");
        gpui::FrameHandle frame=probe.motion.request;
        uint notices=probe.bounds_notices;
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
excuse { WORKBENCH_CLOSE_RETRY }
fn void? test_accept_close(void* user,void* value,platform::windowing::CloseRequest request,bool accept)
{
    TestDesktop* test=user;TestTarget* target=value;
    ensure(request.window==target.id && request.window==target.close_request.window && request.sequence==target.close_request.sequence && accept,
        "Production close callback accepts and acknowledges the exact requested native target/ticket");
    if(test.fail_close_ack)return WORKBENCH_CLOSE_RETRY~;
    test.close_acks[target.id-1]++;target.close_request={};target.alive=false;
}
fn void? close_callback_workbench_check() @noinline
{
    for(uint first=0;first<2;first++)
    {
        Session* probe=mem::new(Session);defer mem::free(probe);
        platform::desktop::Driver driver={.user=&probe.test_desktop,.open=&test_open,.close=&test_close,.poll=&test_poll,.draw=&test_draw,.key=&test_key,.text=&test_text,.draw_pages=&test_draw_pages};
        platform::desktop::WindowServices services={.query=&test_query,.close=&test_accept_close};
        probe.init(true,&driver,&services)!;defer probe.dispose();(void)probe.refresh()!;
        desktop::RoutedBatch* batch=mem::new(desktop::RoutedBatch);defer mem::free(batch);
        ui::windows::AnyWindowHandle[2] handles={probe.window,probe.inspector};uint second=1-first;
        gpui::FrameHandle frame=probe.motion.request;
        TestTarget* target=&probe.test_desktop.targets[first];target.close_request={target.id,1};probe.test_desktop.fail_close_ack=true;
        if(catch error=probe.desktop.next(batch,false)){ensure(error==WORKBENCH_CLOSE_RETRY,"Injected acknowledgement failure remains recoverable");}
        else {ensure(false,"Injected acknowledgement failure must reach production caller");}
        ensure(probe.close_callbacks[first]==1 && !probe.close_callbacks[second] && !probe.test_desktop.closes,
            "Production callback runs only for its exact window before acknowledgement retry");
        probe.test_desktop.fail_close_ack=false;
        ensure(probe.desktop.next(batch,false)! == desktop::Step.CLOSED && batch.window.id.equals(handles[first].id),
            "Production accepted close retires the requested window through Host CLOSED delivery");
        ensure(probe.closed_window(batch.window)==(first==0) && probe.close_callbacks[first]==1 && probe.test_desktop.close_acks[first]==1 && probe.test_desktop.closes==1,
            "Production close routing preserves primary/inspector policy and never repeats callback on retry");
        ensure(handles[second].info()!.id.equals(handles[second].id) && probe.observations[first*2].status()!.phase==gpui::SubscriptionPhase.CANCELLED,
            "Closing either window retires its observers and preserves the peer");
        ensure(probe.desktop.next(batch,false)! == desktop::Step.IDLE && probe.close_callbacks[first]==1 && !probe.close_callbacks[second],
            "Polling the survivor does not replay the retired callback or close its peer");
        if(first==1)(void)probe.refresh()!;
        target=&probe.test_desktop.targets[second];target.close_request={target.id,2};
        ensure(probe.desktop.next(batch,false)! == desktop::Step.CLOSED && batch.window.id.equals(handles[second].id),
            "The surviving production window independently receives and accepts its own close request");
        ensure(probe.closed_window(batch.window)==(second==0) && probe.close_callbacks[0]==1 && probe.close_callbacks[1]==1 &&
            probe.test_desktop.close_acks[0]==1 && probe.test_desktop.close_acks[1]==1 && probe.test_desktop.closes==2,
            "Both production callbacks and native targets complete exactly once in either order");
        ensure(probe.desktop.next(batch,false)! == desktop::Step.EMPTY,"Accepted close of both windows leaves an empty Host");
        probe.dispose();ensure(probe.quits==1 && !probe.app.live_resources && probe.test_desktop.closes==2,
            "Production callback/window/model/frame cleanup releases every App resource once");
        if(frame.app)
        {if(catch error=frame.status()){ensure(error==gpui::APP_CLOSED,"Old presentation authority remains checked after callback teardown");}else{ensure(false,"Disposed close proof must reject copied presentation authority");}}
    }
    io::printn("Workbench close callbacks passed: exact primary/inspector routing, acknowledgement retry without callback replay, close either/survivor and checked cleanup (no OS windows).");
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
// The public clipboard service has operation-scoped callbacks with no captured
// owner. This fake exists only during the serial, window-free workbench proof.
char[clipboard::LIMIT] check_clipboard_bytes;
sz check_clipboard_length;
uint check_clipboard_reads,check_clipboard_writes;
bool check_clipboard_fail_read,check_clipboard_fail_write;
fn sz? check_clipboard_read(char[] output)
{
    check_clipboard_reads++;
    if(check_clipboard_fail_read)return clipboard::UNAVAILABLE~;
    if(check_clipboard_length>output.len)return clipboard::CAPACITY~;
    foreach(index,byte:check_clipboard_bytes[:check_clipboard_length])output[index]=byte;
    return check_clipboard_length;
}
fn void? check_clipboard_write(String value)
{
    check_clipboard_writes++;
    if(check_clipboard_fail_write)return clipboard::UNAVAILABLE~;
    if(value.len>check_clipboard_bytes.len)return clipboard::CAPACITY~;
    foreach(index,byte:value)check_clipboard_bytes[index]=byte;
    check_clipboard_length=value.len;
}
fn void? clipboard_workbench_check()
{
    check_clipboard_length=0;check_clipboard_reads=0;check_clipboard_writes=0;
    check_clipboard_fail_read=false;check_clipboard_fail_write=false;
    defer {check_clipboard_fail_read=false;check_clipboard_fail_write=false;check_clipboard_length=0;}
    clipboard::Service service={&check_clipboard_read,&check_clipboard_write,platform::thread_id()};
    Session* probe=mem::new(Session);defer mem::free(probe);probe.init(true,null,null,&service)!;defer probe.dispose();
    (void)probe.refresh()!;probe.focus_search()!;bool consumed;
    check_clipboard_write("caf\u00e9 \U0001f600")!;
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.V,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.search.value()! == "caf\u00e9 \U0001f600","Production paste reads exact UTF8 through injected service and Host key ticket");
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.A,.modifiers=input::CONTROL},&consumed)!;
    uint history=probe.controller.history.count;
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.C,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && (String)check_clipboard_bytes[:check_clipboard_length]=="caf\u00e9 \U0001f600" && probe.controller.history.count==history,"Production copy consumes key and copies the selection without an undo entry");
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.X,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.search.value()! == "","Production cut copies before deleting the selected search text");
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.Z,.modifiers=input::CONTROL},&consumed)!;
    edit::Buffer before=probe.model.read(&probe.app)!.search;
    ensure(before.value()! == "caf\u00e9 \U0001f600" && before.selection()!.anchor==0 && before.selection()!.caret==10,"Production cut undo restores UTF8 text and its selection");
    history=probe.controller.history.cursor;uint keys=probe.test_desktop.keys;
    check_clipboard_fail_write=true;
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.X,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.search.revision==before.revision && probe.controller.history.cursor==history && probe.clipboard_note.len>0 && probe.test_desktop.keys==keys+1 && !probe.test_desktop.targets[0].pending.present(),"Unavailable production cut preserves model/history, shows feedback and settles its exact ticket");
    check_clipboard_fail_write=false;check_clipboard_fail_read=true;
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.V,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.search.value()! == before.value()! && probe.controller.history.cursor==history,"Unavailable production paste preserves search and undo history");
    check_clipboard_fail_read=false;check_clipboard_write("two\nlines")!;
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.V,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.search.revision==before.revision && probe.clipboard_note=="Search accepts single-line text only.","Multiline paste is rejected as recoverable single-line search feedback");
    check_clipboard_length=edit::LIMIT+1;foreach(&byte:check_clipboard_bytes[:check_clipboard_length])*byte='x';
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.V,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.search.revision==before.revision && probe.clipboard_note=="Clipboard text is too long for search.","Over-capacity production paste leaves search unchanged and allows later input");
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.C,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && !probe.clipboard_note.len && (String)check_clipboard_bytes[:check_clipboard_length]==before.value()!,"Successful clipboard retry clears feedback without disturbing the selection");
    uint reads=check_clipboard_reads;uint writes=check_clipboard_writes;
    desktop::RoutedBatch* batch=mem::new(desktop::RoutedBatch);defer mem::free(batch);batch.window=probe.inspector;batch.input.count=1;
    batch.input.storage[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.V,.modifiers=input::CONTROL};
    (void)probe.route_key(batch.input.storage[0],&consumed,batch)!;
    ensure(!consumed && check_clipboard_reads==reads && check_clipboard_writes==writes && probe.model.read(&probe.app)!.search.revision==before.revision,"Inspector clipboard keys cannot mutate another window's search editor");
    el::Key[5] nav_path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)2,(el::Key)10};
    probe.tree.focus(probe.tree.find(nav_path[..])!)!;(void)probe.refresh()!;
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.V,.modifiers=input::CONTROL},&consumed)!;
    ensure(!consumed && !probe.tree.edit_action()! && check_clipboard_reads==reads && probe.model.read(&probe.app)!.search.revision==before.revision,"Unfocused search cannot read clipboard or mutate text while its field remains visible");
    probe.action(NAV_OVERVIEW)!;(void)probe.refresh()!;
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.V,.modifiers=input::CONTROL},&consumed)!;
    ensure(!consumed && check_clipboard_reads==reads,"Clipboard remains untouched when the production search editor is absent");
    io::printn("Workbench clipboard passed: injected UTF8 copy/cut/paste/undo, recoverable unavailable/invalid/capacity failures, exact key settlement and window/focus isolation; OS clipboard untouched.");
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
// Inspect and activate the real application composition with copied snapshots;
// no standalone imitation of button state or action handlers is involved.
fn accessibility::Node? semantic_named(accessibility::Snapshot* snapshot,String label)
{
    foreach(node:snapshot.data.nodes[:snapshot.data.count])
        if(snapshot.has_string(node.id,accessibility::StringProperty.LABEL)! && snapshot.string(node.id,accessibility::StringProperty.LABEL)! == label)return node;
    io::eprintfn("Missing production semantic control: %s",label);return accessibility::INVALID_NODE~;
}
fn void? semantic_activate(Session* probe,accessibility::Snapshot* snapshot,String label)
{
    probe.window.copy_accessibility_snapshot(snapshot)!;accessibility::Node node=semantic_named(snapshot,label)!;
    ensure((bool)(node.actions & (1U<<(uint)accessibility::Action.CLICK)),"Production semantic control advertises its supported default action");
    ensure(probe.accessibility_request(probe.window,{snapshot.stamp(node.id)!,accessibility::Action.CLICK,{}})!,"Semantic default action reaches the production pointer/action route");
}
fn void? semantic_controls_workbench_check() @noinline
{
    Session* probe=mem::new(Session);defer mem::free(probe);probe.init(true)!;defer probe.dispose();
    probe.window.enable_accessibility("Waypoint controls test")!;(void)probe.window.request_accessibility(true)!;(void)probe.refresh()!;
    accessibility::Snapshot* snapshot=mem::new(accessibility::Snapshot);defer mem::free(snapshot);probe.window.copy_accessibility_snapshot(snapshot)!;
    accessibility::Node overview=semantic_named(snapshot,"Overview")!;accessibility::Node library=semantic_named(snapshot,"Library")!;
    ensure(overview.role==accessibility::Role.BUTTON && overview.selected.present && overview.selected.value && library.selected.present && !library.selected.value,"Only the current navigation button projects selected state");
    ensure(semantic_named(snapshot,"Workspace navigation")!.role==accessibility::Role.NAVIGATION && semantic_named(snapshot,"Window controls")!.role==accessibility::Role.TOOLBAR,"Navigation and window toolbar expose named semantic containers");
    ensure(semantic_named(snapshot,"Minimize window")!.role==accessibility::Role.BUTTON && semantic_named(snapshot,"Maximize window")!.role==accessibility::Role.BUTTON && semantic_named(snapshot,"Enter fullscreen")!.role==accessibility::Role.BUTTON && semantic_named(snapshot,"Close workspace")!.role==accessibility::Role.BUTTON,"Abbreviated chrome buttons expose their full action names");
    ensure(!semantic_named(snapshot,"Explore the library")!.selected.present,"Accent primary action is not advertised as selected");
    ensure(probe.accessibility_request(probe.window,{snapshot.stamp(library.id)!,accessibility::Action.FOCUS,{}})!,"Semantic focus accepts the same navigation control as keyboard focus");
    probe.window.copy_accessibility_snapshot(snapshot)!;ensure(snapshot.focus()! == library.id,"Semantic focus projects the retained navigation focus");
    semantic_activate(probe,snapshot,"Library")!;
    ensure(probe.model.read(&probe.app)!.screen==Screen.LIBRARY,"Semantic navigation runs the actual production navigation action");
    probe.window.copy_accessibility_snapshot(snapshot)!;
    ensure(semantic_named(snapshot,"Library")!.selected.value && !semantic_named(snapshot,"Overview")!.selected.value && semantic_named(snapshot,"Sample library")!.role==accessibility::Role.LIST_BOX,"Navigation state and named library list update after semantic activation");
    semantic_activate(probe,snapshot,"Northstar Studio")!;probe.window.copy_accessibility_snapshot(snapshot)!;
    accessibility::Node card=semantic_named(snapshot,"Northstar Studio")!;
    ensure(probe.model.read(&probe.app)!.selected==2 && card.role==accessibility::Role.LIST_BOX_OPTION && card.selected.present && card.selected.value && !semantic_named(snapshot,"Ember & Ash")!.selected.value && snapshot.focus()! == card.id,"Semantic library selection updates the real model, selected option and retained focus together");
    semantic_activate(probe,snapshot,"Prepare sample pack")!;
    ensure(probe.model.read(&probe.app)!.running && probe.model.read(&probe.app)!.job_item==2,"Semantic preparation starts the actual sample background workflow");
    semantic_activate(probe,snapshot,"Cancel preparation")!;
    Model cancelled=probe.model.read(&probe.app)!;
    ensure(!cancelled.running && !cancelled.ready[2] && cancelled.activity[cancelled.activity_count-1].kind==ActivityKind.CANCELLED,"Semantic cancellation stops the production job and records cancellation");
    semantic_activate(probe,snapshot,"Settings")!;
    Model before=probe.model.read(&probe.app)!;
    semantic_activate(probe,snapshot,"Library density: comfortable")!;
    semantic_activate(probe,snapshot,"Reduced motion: off")!;
    semantic_activate(probe,snapshot,"Glacier / switch to Copper")!;
    Model after=probe.model.read(&probe.app)!;
    ensure(after.screen==Screen.SETTINGS && after.dense!=before.dense && after.reduced_motion!=before.reduced_motion && after.skin!=before.skin && !after.service_requests,"Semantic settings actions update shared app preferences without desktop services");
    probe.window.copy_accessibility_snapshot(snapshot)!;
    ensure(semantic_named(snapshot,"Library density: compact")!.role==accessibility::Role.BUTTON && semantic_named(snapshot,"Reduced motion: on")!.role==accessibility::Role.BUTTON && semantic_named(snapshot,"Copper / switch to Glacier")!.role==accessibility::Role.BUTTON,"Settings semantic names track their current production state");
    semantic_activate(probe,snapshot,"Activity")!;semantic_activate(probe,snapshot,"Clear activity")!;probe.window.copy_accessibility_snapshot(snapshot)!;
    accessibility::Node clear=semantic_named(snapshot,"Clear activity")!;
    ensure((bool)(clear.flags & (1U<<(uint)accessibility::Flag.DISABLED)) && !(clear.actions & (1U<<(uint)accessibility::Action.CLICK)) && !(clear.actions & (1U<<(uint)accessibility::Action.FOCUS)),"Empty activity disables both production interaction and advertised semantic actions");
    ensure(!probe.accessibility_request(probe.window,{snapshot.stamp(clear.id)!,accessibility::Action.CLICK,{}})! && !probe.model.read(&probe.app)!.activity_count,"Disabled semantic action cannot mutate the production model");
    io::printn("Workbench semantic controls passed: named buttons/navigation/options/toolbar, retained focus and selection, production prepare/cancel/settings and disabled-action rejection; no OS preference or file mutation.");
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
// Keep independent checks in separate frames. At -O0, inline checked model
// reads and fluent element builders retain value temporaries for a whole frame;
// combining every scenario here exhausted the default Windows thread stack.
fn void? check_activity_placeholder(Session* session,bool excluded) @noinline
{
    el::Key[6] path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)3,(el::Key)81,(el::Key)1};
    el::ElementId id=session.tree.find(path[..])!;
    foreach(&node:session.tree.state.nodes[:session.tree.state.node_count])
    {
        if(!node.id.equals(id))continue;
        ensure(node.style.no_display==excluded && (excluded?node.bounds.height==0:node.bounds.height==70),"Activity placeholder keeps its keyed description and enters or leaves layout with display-none");
        return;
    }
    ensure(false,"Activity placeholder has a current production description");
}
fn void? headless_screens(Session* session) @noinline
{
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
                if(screen==(uint)Screen.ACTIVITY)check_activity_placeholder(session,false)!;
                io::printfn("Headless screen: %s / %s / %dx%d / %d quads",screen_name(bitcast(screen,Screen)),skin?"Copper":"Glacier",session.size.width,session.size.height,session.tree.quads()!.len);
            }
        }
        session.action(CHANGE_SKIN)!;(void)session.refresh()!;
    }
}
fn void? headless_search(Session* session) @noinline
{
    bool consumed;
    session.size={1160,780};session.app.invalidate()!;(void)session.refresh()!;
    session.click(NAV_LIBRARY)!;
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.F,.modifiers=input::CONTROL},&consumed)!;
    foreach(byte:"North") (void)session.handle({.kind=input::Kind.TEXT,.scalar=(input::Scalar)byte},&consumed)!;
    ensure(session.model.read(&session.app)!.search.value()! == "North","Production text controller edits the search model");
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.A,.modifiers=input::CONTROL},&consumed)!;
    (void)session.handle({.kind=input::Kind.TEXT,.scalar=(input::Scalar)0x00e9},&consumed)!;
    ensure(session.model.read(&session.app)!.search.value()! == "é","Selection replacement accepts a real UTF8 scalar through the text controller");
    ensure(session.window.has_input_handler()! && session.input_requests>0,"Production Window routes text through its committed generic input handler");
    char[8] provider_text;ih::Reply provider_reply={.output=provider_text[..]};
    ensure(session.window.input_request({.kind=ih::Kind.TEXT_FOR_RANGE,.range={{0,1},true}},&provider_reply)! && provider_reply.present &&
        (String)provider_text[:provider_reply.written]=="\u00e9","Production generic provider translates UTF16 ranges to the shared UTF8 search model");
    input::TextInput provider_caret=session.window.input_handler_configuration()!;
    ensure(provider_caret.target.slot>0 && provider_caret.width>0 && !provider_caret.composing,"Production generic provider supplies committed native caret settings");
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.Z,.modifiers=input::CONTROL},&consumed)!;
    ensure(session.model.read(&session.app)!.search.value()! == "North","Undo restores the production search model and history");
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.LEFT,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && session.model.read(&session.app)!.search.selection()!.caret==0,"Production Ctrl Left reaches the word start through Window key consumption");
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.RIGHT,.modifiers=input::CONTROL|input::SHIFT},&consumed)!;
    ensure(consumed && session.model.read(&session.app)!.search.selection()!.anchor==0 && session.model.read(&session.app)!.search.selection()!.caret==5,"Production Ctrl Shift Right selects the search word");
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.DELETE,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && session.model.read(&session.app)!.search.value()! == "","Production Ctrl Delete removes the selected word");
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.Z,.modifiers=input::CONTROL},&consumed)!;
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.END},&consumed)!;
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.BACKSPACE,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && session.model.read(&session.app)!.search.value()! == "","Production Ctrl Backspace deletes the preceding word");
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.Z,.modifiers=input::CONTROL},&consumed)!;
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.END},&consumed)!;
    ensure(session.model.read(&session.app)!.search.value()! == "North","Production word deletions undo through the shared search history");
    (void)session.handle({.kind=input::Kind.COMPOSITION_START},&consumed)!;
    (void)session.handle({.kind=input::Kind.COMPOSITION_UPDATE,.composition=input::composition("\u00e9",2,2)!},&consumed)!;
    ensure(session.controller.composition.active && session.model.read(&session.app)!.search.value()! == "North" &&
        session.tree.text_value(session.search_element()!)! == "North\u00e9","Production generic preedit paints through the shared controller without committing search text");
    ensure(session.window.input_handler_configuration()!.composing,"Production provider reports its marked text to native configuration");
    (void)session.handle({.kind=input::Kind.COMPOSITION_COMMIT,.composition=input::composition("\u00e9",2,2)!},&consumed)!;
    (void)session.handle({.kind=input::Kind.COMPOSITION_END},&consumed)!;
    ensure(!session.controller.composing && session.model.read(&session.app)!.search.value()! == "North\u00e9","Production generic composition commits exactly once to the search model");
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.Z,.modifiers=input::CONTROL},&consumed)!;
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.END},&consumed)!;
    ensure(session.model.read(&session.app)!.search.value()! == "North","Production generic composition undoes as one shared-history edit");
}
fn void? headless_density(Session* session) @noinline
{
    bool consumed;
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
}
fn void? headless_workflow(Session* session) @noinline
{
    bool consumed;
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
    session.click(NAV_SETTINGS)!;
    DensityResult unchanged=session.set_density(false)!;
    ensure(!unchanged.changed && !unchanged.dense && !session.app.take_redraw()!,"Typed processor no-op returns unchanged density without scheduling redraw");
    DensityResult changed=session.set_density(true)!;
    ensure(changed.changed && changed.dense && session.model.read(&session.app)!.dense && session.app.take_redraw()!,"Typed processor changed receipt controls shared-model redraw work");
    (void)session.refresh(true)!;
    DensityResult restored=session.set_density(false)!;
    ensure(restored.changed && !restored.dense && !session.model.read(&session.app)!.dense,"Typed processor updates can restore the shared preference");
    (void)session.refresh()!;session.click(CHANGE_DENSITY)!;session.click(CHANGE_MOTION)!;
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
    check_activity_placeholder(session,true)!;
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.TAB},&consumed)!;
    ensure(session.tree.focused()!.slot>0,"Keyboard traversal reaches a production focusable element");
    el::Key[5] overview_path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)2,(el::Key)10};session.tree.focus(session.tree.find(overview_path[..])!)!;(void)session.refresh()!;
    (void)session.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.ENTER},&consumed)!;
    (void)session.handle({.kind=input::Kind.KEY_UP,.key=input::Key.ENTER},&consumed)!;
    ensure(session.model.read(&session.app)!.screen==Screen.OVERVIEW,"Keyboard activation runs the same production navigation action as pointer clicks");
}
fn void? headless()
{
    ensure(platform::windowing::current_awareness()==platform::windowing::DpiAwareness.PER_MONITOR_V2,"Prototype starts PerMonitorV2 before any window creation");
    io::printn("Headless DPI awareness: PerMonitorV2 (no windows created).");
    Session* session=mem::new(Session);defer mem::free(session);session.init(true)!;defer session.dispose();
    headless_screens(session)!;headless_search(session)!;headless_density(session)!;headless_workflow(session)!;
    session.check_motion()!;motion_cleanup_check()!;
    animation_preview_check()!;about_prompt_workbench_check()!;path_dialog_workbench_check()!;
    workbench_checks()!;close_callback_workbench_check()!;keyboard_workbench_check()!;clipboard_workbench_check()!;semantic_workbench_check()!;semantic_controls_workbench_check()!;notes_workbench_check()!;notes_semantic_workbench_check()!;
    session.dispose();
    ensure(!session.density_processor.registry && session.density_processors.closed && !session.store_ready,"Production teardown explicitly releases the model-retaining processor and closes its registry before the store");
    io::printfn("Waypoint headless passed: %d production frames, all screens/skins/sizes, pointer+keyboard+text+scroll, async verify/cancel, settings, presentation-driven finite motion/reduced-motion/idle/cancel and checked cleanup.",session.frames);
}

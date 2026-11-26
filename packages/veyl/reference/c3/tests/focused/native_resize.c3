// Actual hidden Host/Win32 geometry at the current OS DPI. Public resize uses
// NOMOVE|NOZORDER|NOACTIVATE; only fixture-owned HWNDs are queried. No monitor
// transitions, activation, visible desktop, IME interaction or OS parity claim.
module native_resize_focused;
import gpui @public,gpui::entity,gpui::desktop @public;
import ui,ui::windows @public,ui::view,ui::views,ui::elements @public;
import ui::input_handler @public,ui::input_handler::capture;
import input,platform::desktop @public,platform::windowing,platform::windows::raw @public;
import gpu @public,std::io,std::math,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;
alias entity=module gpui::entity;alias el=module ui::elements;
alias ih=module ui::input_handler;alias backend=module platform::desktop;
alias raw=module platform::windows::raw;
struct NativeRect {int left,top,right,bottom;}
struct CandidateForm {uint index,style;int x,y;NativeRect area;}
extern fn int get_client_rect(void* window,NativeRect* bounds) @cname("GetClientRect");
extern fn uint get_dpi(void* window) @cname("GetDpiForWindow");
extern fn int is_window(void* window) @cname("IsWindow");
extern fn void* ime_context(void* window) @cname("ImmGetContext");
extern fn int ime_release(void* window,void* context) @cname("ImmReleaseContext");
extern fn int ime_candidate(void* context,uint index,CandidateForm* form) @cname("ImmGetCandidateWindow");
struct Model {uint tag;}
struct Payload {uint* drops;}
fn void Payload.dispose(&self){if(self.drops)(*self.drops)++;*self={};}
fn Payload? Payload.clone(self){Payload copy=self;copy.drops=null;return copy;}
ih::WeakHandler[2] render_handlers;
backend::TextFn native_text;
void*[2] text_targets;
input::TextInput[2] transported;
uint[2] text_calls;
fn void check(bool condition,String message)
{if(!condition){io::eprintfn("NATIVE HOST RESIZE FAILED: %s",message);libc::exit(1);}}
fn bool near(float a,float b)=>math::abs(a-b)<0.02f;
// Observe the private production transport boundary while forwarding every
// call to the actual system driver, including its unavailable-IMM result.
fn bool? text_transport(void* user,void* target,input::TextInput settings)
{
    bool found;
    for(uint i=0;i<2;i++)if(text_targets[i]==target)
    {transported[i]=settings;text_calls[i]++;found=true;break;}
    check(found,"Caret transport targets only the fixture's real native windows");
    return native_text(user,target,settings);
}
fn void? provider(capture::View{Model,Payload} capture,entity::Context{Model} model,ih::Control control,ih::Request request)
{
    (void)capture;(void)model;
    switch(request.kind)
    {
        case ih::Kind.ACCEPTS_INPUT:control.accept()!;
        case ih::Kind.SELECTED_RANGE:control.selected({0,0})!;
        case ih::Kind.BOUNDS_FOR_RANGE:
            control.bounds({request.element_bounds.x+request.element_bounds.width-4,request.element_bounds.y+3,0,12})!;
        default:
    }
}
fn void? render(entity::Context{Model} context,el::ComposeContext builder)
{
    Model model=context.read()!;ih::Handler handler=render_handlers[model.tag].upgrade()!;
    defer handler.release()!!;
    (void)builder.add(el::box((el::Key)3,36).bg(ui::rgb(0x284058)).handle_input(handler)!)!;
}
fn void* handle(windows::AnyWindowHandle window)
{
    backend::Target* target=windows::access(window)!!.desktop.target;
    gpu::State* state=gpu::state_for(target.renderer)!!;raw::WindowHandles handles;
    check(raw::handles(state.window.state,&handles)==1&&handles.window!=null,"Private fixture obtains only its own native HWND");
    return handles.window;
}
fn ui::Rect field_bounds(windows::AnyWindowHandle window)
{
    el::State* state=windows::access(window)!!.tree.state;
    foreach(node:state.nodes[:state.node_count])if(node.style.key==(el::Key)3)return node.bounds;
    check(false,"Committed responsive provider element exists");return {};
}
fn uint drain(host::Host* desktop,host::RoutedBatch* batch,windows::AnyWindowHandle expected={})
{
    uint resizes;
    for(uint poll=0;poll<32;poll++)
    {
        host::Step step=desktop.next(batch,false)!!;
        if(step==host::Step.IDLE)return resizes;
        check(step==host::Step.INPUT,"Bounded ordinary Host pump retains hidden owned windows");
        foreach(i,event:batch.input.events()!!)
        {
            check(!event.key_ticket.present(),"Geometry pump does not acquire native key tickets");
            if(event.kind==input::Kind.RESIZE)
            {
                if(expected.registry)check(batch.window.id.equals(expected.id),"Only requested window receives actual native resize");
                platform::windowing::State native=desktop.window_state(batch.window)!!;
                check(event.size.width==native.bounds.width&&event.size.height==native.bounds.height&&batch.input.size.width==native.bounds.width&&batch.input.size.height==native.bounds.height,"Native WM_SIZE event and Host batch preserve actual device extent");
                resizes++;
            }
            (void)desktop.dispatch_batch_event(batch.window,&batch.input,(uint)i)!!;
        }
    }
    check(false,"Native geometry pump settles within bounded polls");return 0;
}
fn input::TextInput snapshot(host::Host* desktop,windows::AnyWindowHandle window,void* native,uint width,uint height)
{
    NativeRect actual;check(get_client_rect(native,&actual)!=0&&actual.left==0&&actual.top==0&&actual.right==(int)width&&actual.bottom==(int)height,"Independent GetClientRect observes requested real client extent");
    platform::windowing::State state=desktop.window_state(window)!!;
    uint dpi=get_dpi(native);
    check(dpi&&state.dpi==dpi&&state.scale==(float)dpi/96.0f,"Public native geometry reports actual current OS window DPI");
    check(state.bounds.width==width&&state.bounds.height==height&&!state.visible&&!state.active&&!state.minimized&&!state.maximized&&!state.fullscreen,"Queried owned HWND stays hidden inactive and windowed");
    ui::Rect bounds=window.info()!!.bounds;float scale=window.density()!!;
    check(scale==state.scale&&near(bounds.width,(float)width/scale)&&near(bounds.height,(float)height/scale),"Host retained viewport converts actual device extent to logical geometry once");
    ui::Rect field=field_bounds(window);
    check(near(field.width,bounds.width)&&near(field.height,36),"Retained responsive layout follows native logical viewport");
    input::TextInput caret=windows::access(window)!!.tree.provider_text_input()!!;
    check(caret.target.slot&&near(caret.x,(field.x+field.width-4)*scale)&&near(caret.y,(field.y+3)*scale)&&near(caret.width,1)&&near(caret.height,12*scale),"Width-relative provider caret converts to device pixels exactly once");
    return caret;
}
fn bool sync_caret(host::Host* desktop,windows::AnyWindowHandle window,void* native,input::TextInput caret)
{
    uint owner=text_targets[0]==windows::access(window)!!.desktop.target?0:1;
    uint calls=text_calls[owner];
    bool available=desktop.sync_text_input(window)!!;
    input::TextInput sent=transported[owner];
    check(text_calls[owner]==calls+1&&sent.target.tree==caret.target.tree&&sent.target.generation==caret.target.generation&&sent.target.slot==caret.target.slot&&sent.x==caret.x&&sent.y==caret.y&&sent.width==caret.width&&sent.height==caret.height&&sent.composing==caret.composing,"Host sync forwards the already-device caret once to the actual native text driver even when IMM is unavailable");
    if(!available)return false;
    void* context=ime_context(native);check(context!=null,"Successful native caret sync retains an IMM context");
    CandidateForm form;int read=ime_candidate(context,0,&form);int released=ime_release(native,context);
    check(read!=0&&released!=0&&form.style==0x80&&form.area.left==(int)math::floor(caret.x)&&form.area.top==(int)math::floor(caret.y)&&form.area.right==(int)math::ceil(caret.x+caret.width)&&form.area.bottom==(int)math::ceil(caret.y+caret.height)&&form.x==form.area.left&&form.y==form.area.bottom,"Native IMM candidate readback matches transported device caret");
    return true;
}
fn void exercise(uint first_close) @noinline
{
    gpui::App app;app.init()!!;entity::Store{Model} models;models.init(&app)!!;
    ui::views::Registry views;views.init(&app)!!;ih::Registry handlers;handlers.init(&app)!!;
    entity::Entity{Model}[2] model;ih::Handler[2] owned;uint[2] drops;
    ui::views::AnyView[2] roots;
    for(uint i=0;i<2;i++)
    {
        model[i]=models.new({i})!!;Payload payload={&drops[i]};
        owned[i]=capture::adopt{Model,Payload}(&handlers,model[i].downgrade()!!,&payload,&provider)!!;
        render_handlers[i]=owned[i].downgrade()!!;
        ui::view::View{Model} root=ui::view::clone_entity{Model}(&app,model[i],&render)!!;
        roots[i]=ui::view::erase{Model}(&views,&root)!!;
    }
    host::Host desktop;desktop.init(&app,gpu::BackendPreference.WINDOWS_D3D12_FIRST)!!;
    platform::windowing::Options options=platform::windowing::options("GPUI hidden Host resize check",192,144)!!;
    options.show=false;options.focus=false;
    windows::AnyWindowHandle[2] window={desktop.open_options(&roots[0],options)!!,desktop.open_options(&roots[1],options)!!};
    void*[2] native={handle(window[0]),handle(window[1])};
    native_text=windows::access(window[0])!!.desktop.driver.text;
    text_calls={};transported={};
    for(uint i=0;i<2;i++)
    {
        text_targets[i]=windows::access(window[i])!!.desktop.target;
        windows::access(window[i])!!.desktop.driver.text=&text_transport;
    }
    host::RoutedBatch* batch=mem::new(host::RoutedBatch);defer mem::free(batch);
    (void)drain(&desktop,batch);
    foreach(value:window)
    {
        windows::access(value)!!.tree.focus(value.find({(el::Key)1,(el::Key)2,(el::Key)3})!!)!!;
        windows::access(value)!!.tree.window_focus(true)!!;
    }
    (void)desktop.draw()!!;(void)drain(&desktop,batch);(void)desktop.draw()!!;
    input::TextInput[2] before={snapshot(&desktop,window[0],native[0],192,144),snapshot(&desktop,window[1],native[1],192,144)};
    uint dpi=get_dpi(native[0]);float scale=window[0].density()!!;
    uint available;foreach(i,value:window)if(sync_caret(&desktop,value,native[i],before[i]))available++;
    check(desktop.draw()!!==0,"Initial hidden responsive windows settle without repeated redraw");
    ulong peer_epoch=windows::access(window[1])!!.tree.state.committed_epoch;
    desktop.resize_window(window[0],304,208)!!;
    check(drain(&desktop,batch,window[0])>0,"Public resize produces actual Win32 WM_SIZE through Host polling");
    input::TextInput resized=snapshot(&desktop,window[0],native[0],304,208);
    input::TextInput peer=snapshot(&desktop,window[1],native[1],192,144);
    check(resized.x>before[0].x&&peer.x==before[1].x&&windows::access(window[1])!!.tree.state.committed_epoch==peer_epoch,"First resize changes its retained caret while peer layout remains committed and unchanged");
    check(desktop.draw()!!==1,"Native resize presents only its changed retained window");
    if(sync_caret(&desktop,window[0],native[0],resized))available++;
    check(desktop.draw()!!==0,"Unchanged native geometry settles after one redraw");
    ulong first_epoch=windows::access(window[0])!!.tree.state.committed_epoch;
    desktop.resize_window(window[1],248,176)!!;
    check(drain(&desktop,batch,window[1])>0,"Independent peer resize routes through ordinary Host pump");
    peer=snapshot(&desktop,window[1],native[1],248,176);
    input::TextInput unchanged=snapshot(&desktop,window[0],native[0],304,208);
    check(peer.x>before[1].x&&unchanged.x==resized.x&&windows::access(window[0])!!.tree.state.committed_epoch==first_epoch,"Peer resize preserves first HWND geometry layout and device caret");
    check(desktop.draw()!!==1,"Peer resize presents only peer retained window");
    if(sync_caret(&desktop,window[1],native[1],peer))available++;
    for(uint i=0;i<2;i++){owned[i].release()!!;check(!drops[i],"Committed trees retain handlers after fixture owners release");}
    uint survivor=1-first_close;window[first_close].remove()!!;render_handlers[first_close]={};
    check(is_window(native[first_close])==0&&is_window(native[survivor])!=0&&drops[first_close]==1&&!drops[survivor]&&desktop.windows.count==1,"Either close order retires only selected HWND and handler capture");
    desktop.resize_window(window[survivor],280,192)!!;
    check(drain(&desktop,batch,window[survivor])>0,"Surviving window still receives real native resizes after peer teardown");
    input::TextInput final_caret=snapshot(&desktop,window[survivor],native[survivor],280,192);
    check(desktop.draw()!!==1,"Survivor redraws after independent peer teardown");
    if(sync_caret(&desktop,window[survivor],native[survivor],final_caret))available++;
    check(desktop.draw()!!==0,"Survivor settles without repeated presentation");
    desktop.close()!!;render_handlers[survivor]={};
    check(is_window(native[survivor])==0&&drops[0]==1&&drops[1]==1&&!gpu::device_contexts,"Final Host close retires both HWNDs captures and shared GPU owners exactly once");
    views.close()!!;handlers.close()!!;foreach(value:model)value.release()!!;models.close()!!;app.close()!!;
    io::printfn("NATIVE_HOST_RESIZE order=%s: two real hidden HWNDs, actual DPI=%s scale=%s, public client resize, retained viewport/layout/caret, five checked forwards to actual native text driver, independent redraw, survivor resize, exactly-once teardown; native candidate readbacks=%s",first_close,dpi,scale,available);
}
fn int main()
{
    exercise(0);exercise(1);
    io::printn("NATIVE_HOST_RESIZE passed; no visible/monitor-transition/actual IME/accessibility/platform qualification");return 0;
}

// Real Win32 messages on two Host-owned offscreen/hidden HWNDs drive the Host
// bounds/activation producer (pinned gpui_windows events.rs WM_MOVE/WM_SIZE/
// WM_DPICHANGED/WM_ACTIVATE -> window.rs bounds_changed/activation observers).
// No manual bounds_changed/activation_changed calls. Maximize uses a hidden
// WS_MAXIMIZE style transition (IsZoomed) instead of a visible SW_MAXIMIZE;
// DPI keeps the current OS scale: a synthetic WM_DPICHANGED cannot change the
// GetDpiForWindow value the Host queries, so only same-scale geometry is
// covered. SetActiveWindow on hidden same-thread windows needs an interactive
// desktop session (not a service/session-0 or locked workstation run).
// Visible maximize, real monitor DPI moves and foreground activation stay
// human-check items (Q1); no OS parity claim.
module native_lifecycle_focused;
import gpui @public,gpui::entity,gpui::desktop @public,gpui::lifecycle_values;
import ui,ui::windows @public,ui::view,ui::views,ui::elements @public;
import input,platform::desktop @public,platform::windowing,platform::windows::raw @public;
import gpu @public,std::io,std::math,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;
alias entity=module gpui::entity;alias el=module ui::elements;
alias backend=module platform::desktop;alias raw=module platform::windows::raw;
alias controls=module platform::windowing;
struct NativeRect {int left,top,right,bottom;}
extern fn int set_window_pos(void* window,void* after,int x,int y,int width,int height,uint flags) @cname("SetWindowPos");
extern fn int show_window(void* window,int command) @cname("ShowWindow");
extern fn void* set_active_window(void* window) @cname("SetActiveWindow");
extern fn void* get_active_window() @cname("GetActiveWindow");
extern fn iptr get_window_long(void* window,int index) @cname("GetWindowLongPtrW");
extern fn iptr set_window_long(void* window,int index,iptr value) @cname("SetWindowLongPtrW");
extern fn iptr send_message(void* window,uint message,uptr wparam,iptr lparam) @cname("SendMessageW");
extern fn uint get_dpi(void* window) @cname("GetDpiForWindow");
extern fn int get_window_rect(void* window,NativeRect* bounds) @cname("GetWindowRect");
extern fn int is_zoomed(void* window) @cname("IsZoomed");
extern fn int is_iconic(void* window) @cname("IsIconic");
const uint SWP_NOSIZE=0x1;const uint SWP_NOMOVE=0x2;const uint SWP_NOZORDER=0x4;const uint SWP_NOACTIVATE=0x10;const uint SWP_FRAMECHANGED=0x20;
const int SW_HIDE=0;const int SW_SHOWNOACTIVATE=4;const int SW_SHOWMINNOACTIVE=7;
const int GWL_STYLE=-16;const iptr WS_MAXIMIZE=0x01000000;const uint WM_DPICHANGED=0x02E0;
const int ORIGIN_X=-24000;const int ORIGIN_Y=-18000;
struct Model {uint tag;}
struct Notice {uint window;windows::LifecycleKind kind;ui::Rect bounds;float scale;bool active;}
struct Trace {Notice[64] log;uint count;windows::AnyWindowHandle[2] windows;}
struct Payload {Trace* trace;}
fn void check(bool condition,String message)
{if(!condition){io::eprintfn("NATIVE LIFECYCLE FAILED: %s",message);libc::exit(1);}}
fn bool near(float a,float b)=>math::abs(a-b)<0.02f;
fn void? render(entity::Context{Model} context,el::ComposeContext builder)
{(void)context;(void)builder.add(el::box((el::Key)3,24).bg(ui::rgb(0x305070)))!;}
fn void? changed(lifecycle_values::View{Payload} capture,windows::LifecycleChange change,entity::Context{Model} model,windows::Context window)
{
    (void)model;Payload payload=capture.read()!;Trace* trace=payload.trace;
    check(trace.count<trace.log.len,"Notice log stays bounded");
    uint index=2;foreach(i,value:trace.windows)if(value.id.equals(window.handle.id))index=(uint)i;
    check(index<2,"Notice routes to a fixture-owned window");
    trace.log[trace.count++]={index,change.kind,change.state.bounds,change.state.scale,change.state.active};
}
fn void* handle(windows::AnyWindowHandle window)
{
    backend::Target* target=windows::access(window)!!.desktop.target;
    gpu::State* state=gpu::state_for(target.renderer)!!;raw::WindowHandles handles;
    check(raw::handles(state.window.state,&handles)==1&&handles.window!=null,"Private fixture obtains only its own native HWND");
    return handles.window;
}
// Ordinary Host pump: every routed event is dispatched (FOCUS_IN/OUT included),
// then one App.flush delivers the queued lifecycle notices.
fn void pump(gpui::App* app,host::Host* desktop,host::RoutedBatch* batch,Trace* trace)
{
    trace.count=0;
    for(uint poll=0;poll<64;poll++)
    {
        host::Step step=desktop.next(batch,false)!!;
        if(step==host::Step.IDLE){(void)app.flush()!!;return;}
        check(step==host::Step.INPUT,"Bounded Host pump retains both owned windows");
        foreach(i,event:batch.input.events()!!)(void)desktop.dispatch_batch_event(batch.window,&batch.input,(uint)i)!!;
    }
    check(false,"Native lifecycle pump settles within bounded polls");
}
// Producer-only pump: Host.next + App.flush, no dispatch. Routed batches are
// held so the caller can dispatch them afterwards; any notice seen here came
// from the Host producer, not from dispatched FOCUS_IN/FOCUS_OUT.
fn uint pump_held(gpui::App* app,host::Host* desktop,host::RoutedBatch* batch,host::RoutedBatch* held,uint capacity,Trace* trace)
{
    trace.count=0;uint length;
    for(uint poll=0;poll<64;poll++)
    {
        host::Step step=desktop.next(batch,false)!!;
        if(step==host::Step.IDLE){(void)app.flush()!!;return length;}
        check(step==host::Step.INPUT&&length<capacity,"Held Host pump retains bounded routed batches");
        held[length++]=*batch;
    }
    check(false,"Held lifecycle pump settles within bounded polls");return length;
}
fn void dispatch_held(gpui::App* app,host::Host* desktop,host::RoutedBatch* held,uint length,Trace* trace)
{
    trace.count=0;
    for(uint i=0;i<length;i++)foreach(index,event:held[i].input.events()!!)(void)desktop.dispatch_batch_event(held[i].window,&held[i].input,(uint)index)!!;
    (void)app.flush()!!;
}
fn uint count(Trace* trace,uint window,windows::LifecycleKind kind)
{uint result;foreach(notice:trace.log[:trace.count])if(notice.window==window&&notice.kind==kind)result++;return result;}
fn Notice last(Trace* trace,uint window,windows::LifecycleKind kind)
{
    for(uint i=trace.count;i>0;i--){Notice notice=trace.log[i-1];if(notice.window==window&&notice.kind==kind)return notice;}
    check(false,"Expected notice exists");return {};
}
fn void viewport(host::Host* desktop,windows::AnyWindowHandle window,Notice notice,String message)
{
    controls::State state=desktop.window_state(window)!!;ui::Rect bounds=window.info()!!.bounds;
    check(notice.scale==state.scale&&near(notice.bounds.width,bounds.width)&&near(notice.bounds.height,bounds.height),message);
    if(state.bounds.width&&state.bounds.height)check(near(bounds.width,(float)state.bounds.width/state.scale)&&near(bounds.height,(float)state.bounds.height/state.scale),message);
}
fn void exercise() @noinline
{
    gpui::App app;app.init()!!;entity::Store{Model} models;models.init(&app)!!;
    ui::views::Registry views;views.init(&app)!!;
    entity::Entity{Model} model=models.new({1})!!;
    ui::views::AnyView[2] roots;
    for(uint i=0;i<2;i++){ui::view::View{Model} typed=ui::view::clone_entity{Model}(&app,model,&render)!!;roots[i]=ui::view::erase{Model}(&views,&typed)!!;typed.dispose();}
    host::Host desktop;desktop.init(&app,gpu::BackendPreference.WINDOWS_D3D12_FIRST)!!;
    controls::Options options=controls::options("GPUI native lifecycle check",240,160)!!;
    options.show=false;options.focus=false;options.positioned=true;options.bounds.x=ORIGIN_X;options.bounds.y=ORIGIN_Y;
    windows::AnyWindowHandle[2] window;void*[2] native;
    window[0]=desktop.open_options(&roots[0],options)!!;options.bounds.x=ORIGIN_X+400;window[1]=desktop.open_options(&roots[1],options)!!;
    for(uint i=0;i<2;i++)native[i]=handle(window[i]);
    Trace* trace=mem::new(Trace);defer mem::free(trace);trace.windows=window;
    gpui::Subscription[4] tokens;
    for(uint i=0;i<2;i++)
    {
        windows::VisualOrigin origin=windows::visual_origin(&app,window[i])!!;
        tokens[i*2]=gpui::window_lifecycle_observation::observe_bounds{Model,Payload}(&app,model,origin,{trace},&changed)!!;
        tokens[i*2+1]=gpui::window_lifecycle_observation::observe_activation{Model,Payload}(&app,model,origin,{trace},&changed)!!;
    }
    host::RoutedBatch* batch=mem::new(host::RoutedBatch);defer mem::free(batch);
    pump(&app,&desktop,batch,trace);
    check(trace.count==0,"Creation geometry/activation is a baseline, not a change notice");
    for(uint i=0;i<2;i++){controls::State state=desktop.window_state(window[i])!!;check(!state.visible&&!state.active,"Fixture windows start hidden and inactive");}
    float scale=window[0].density()!!;uint dpi=get_dpi(native[0]);

    // Move only (WM_MOVE / WM_WINDOWPOSCHANGED): one bounds notice, no resize.
    controls::State before=desktop.window_state(window[0])!!;
    NativeRect frame;check(get_window_rect(native[0],&frame)!=0,"Read outer rect");
    check(set_window_pos(native[0],null,frame.left+37,frame.top+29,0,0,SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE)!=0,"SetWindowPos move");
    pump(&app,&desktop,batch,trace);
    controls::State moved=desktop.window_state(window[0])!!;
    check(moved.bounds.x==before.bounds.x+37&&moved.bounds.y==before.bounds.y+29&&moved.bounds.width==before.bounds.width,"Native client origin moved by requested delta");
    check(trace.count==1&&count(trace,0,windows::LifecycleKind.BOUNDS)==1,"Native move publishes exactly one bounds notice without a manual bounds_changed");
    viewport(&desktop,window[0],last(trace,0,windows::LifecycleKind.BOUNDS),"Move notice carries the retained logical viewport and native scale");
    pump(&app,&desktop,batch,trace);check(trace.count==0,"Settled geometry does not repeat notices");

    // Move + resize in one SetWindowPos: coalesced into one notice.
    check(set_window_pos(native[0],null,ORIGIN_X+11,ORIGIN_Y+13,300,220,SWP_NOZORDER|SWP_NOACTIVATE)!=0,"SetWindowPos move+resize");
    pump(&app,&desktop,batch,trace);
    check(trace.count==1&&count(trace,0,windows::LifecycleKind.BOUNDS)==1,"Native move+resize burst publishes exactly one bounds notice");
    Notice resized=last(trace,0,windows::LifecycleKind.BOUNDS);viewport(&desktop,window[0],resized,"Resize notice carries the new logical viewport");
    check(resized.bounds.width>before.bounds.width/scale,"Resize notice reflects the larger client extent");

    // Synthetic WM_DPICHANGED at the current DPI with a new suggested rect.
    NativeRect suggested={ORIGIN_X+50,ORIGIN_Y+60,ORIGIN_X+50+360,ORIGIN_Y+60+260};
    (void)send_message(native[0],WM_DPICHANGED,(uptr)(dpi|(dpi<<16)),(iptr)&suggested);
    NativeRect outer;check(get_window_rect(native[0],&outer)!=0&&outer.left==suggested.left&&outer.top==suggested.top&&outer.right==suggested.right&&outer.bottom==suggested.bottom,"Native WM_DPICHANGED applies the suggested rect");
    pump(&app,&desktop,batch,trace);
    check(trace.count==1&&count(trace,0,windows::LifecycleKind.BOUNDS)==1,"WM_DPICHANGED publishes exactly one bounds notice");
    viewport(&desktop,window[0],last(trace,0,windows::LifecycleKind.BOUNDS),"DPI notice carries native scale and new logical viewport");
    check(last(trace,0,windows::LifecycleKind.BOUNDS).scale==(float)dpi/96.0f,"DPI notice scale follows the window DPI");

    // Hidden maximize style transition (IsZoomed) and back.
    iptr style=get_window_long(native[1],GWL_STYLE);
    set_window_long(native[1],GWL_STYLE,style|WS_MAXIMIZE);
    check(set_window_pos(native[1],null,0,0,0,0,SWP_NOMOVE|SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE|SWP_FRAMECHANGED)!=0&&is_zoomed(native[1])!=0,"Hidden window reports IsZoomed");
    pump(&app,&desktop,batch,trace);
    check(trace.count==1&&count(trace,1,windows::LifecycleKind.BOUNDS)==1,"Maximize state transition publishes exactly one bounds notice");
    check(desktop.window_bounds(window[1])!!.state==controls::OpenState.MAXIMIZED,"Observers can read the maximized WindowBounds after the notice");
    set_window_long(native[1],GWL_STYLE,style);
    check(set_window_pos(native[1],null,0,0,0,0,SWP_NOMOVE|SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE|SWP_FRAMECHANGED)!=0&&is_zoomed(native[1])==0,"Hidden window leaves zoomed state");
    pump(&app,&desktop,batch,trace);
    check(trace.count==1&&count(trace,1,windows::LifecycleKind.BOUNDS)==1&&desktop.window_bounds(window[1])!!.state==controls::OpenState.WINDOWED,"Restore-from-maximize publishes exactly one bounds notice");

    // Offscreen minimize/restore without activation, then hide again.
    check(windows::access(window[1])!!.bounds.width>0,"Window has a usable logical viewport before minimize");
    (void)show_window(native[1],SW_SHOWMINNOACTIVE);check(is_iconic(native[1])!=0&&get_active_window()!=native[1],"SW_SHOWMINNOACTIVE minimizes without activation");
    pump(&app,&desktop,batch,trace);
    check(trace.count==1&&count(trace,1,windows::LifecycleKind.BOUNDS)==1&&desktop.window_state(window[1])!!.minimized,"Minimize publishes exactly one bounds notice");
    (void)show_window(native[1],SW_SHOWNOACTIVATE);check(is_iconic(native[1])==0,"SW_SHOWNOACTIVATE restores");
    (void)show_window(native[1],SW_HIDE);
    pump(&app,&desktop,batch,trace);
    check(trace.count==1&&count(trace,1,windows::LifecycleKind.BOUNDS)==1&&!desktop.window_state(window[1])!!.minimized,"Restore-from-minimize publishes exactly one bounds notice");
    viewport(&desktop,window[1],last(trace,1,windows::LifecycleKind.BOUNDS),"Restore notice carries the usable logical viewport again");

    // Thread-local activation between the two hidden windows.
    // Producer only: nothing dispatched, so these notices come from the Host.
    (void)set_active_window(native[0]);check(get_active_window()==native[0],"SetActiveWindow activates hidden window 0");
    host::RoutedBatch[] held=mem::new_array(host::RoutedBatch,4);defer mem::free(held);
    uint held_count=pump_held(&app,&desktop,batch,held.ptr,4,trace);
    check(held_count>0,"Native activation routes a held FOCUS batch");
    check(trace.count==2&&trace.log[0].window==0&&trace.log[0].kind==windows::LifecycleKind.ACTIVATION&&trace.log[0].active&&trace.log[1].window==0&&trace.log[1].kind==windows::LifecycleKind.BOUNDS,"Host producer publishes ACTIVATION then BOUNDS without dispatch");
    check(window[0].is_active()!!,"Host producer applies native activation");
    dispatch_held(&app,&desktop,held.ptr,held_count,trace);
    check(trace.count==0,"Dispatching the held FOCUS batch afterwards announces nothing new");
    pump(&app,&desktop,batch,trace);check(trace.count==0,"Settled producer activation does not repeat notices");
    (void)set_active_window(native[1]);check(get_active_window()==native[1],"SetActiveWindow moves activation to hidden window 1");
    pump(&app,&desktop,batch,trace);
    check(count(trace,0,windows::LifecycleKind.ACTIVATION)==1&&count(trace,1,windows::LifecycleKind.ACTIVATION)==1&&count(trace,0,windows::LifecycleKind.BOUNDS)==1&&count(trace,1,windows::LifecycleKind.BOUNDS)==1&&trace.count==4,"Activation transfer notifies each window exactly once");
    check(!last(trace,0,windows::LifecycleKind.ACTIVATION).active&&last(trace,1,windows::LifecycleKind.ACTIVATION).active&&!window[0].is_active()!!&&window[1].is_active()!!,"Activation transfer reports inactive/active states");
    check(desktop.window_state(window[1])!!.active&&!desktop.window_state(window[0])!!.active,"Native query agrees with announced activation");
    pump(&app,&desktop,batch,trace);check(trace.count==0,"Settled activation does not repeat notices");

    foreach(token:tokens)token.cancel()!!;
    desktop.close()!!;foreach(&value:roots)value.dispose();views.close()!!;model.release()!!;models.close()!!;app.close()!!;
    io::printfn("NATIVE_LIFECYCLE: move, move+resize, WM_DPICHANGED(dpi=%s), hidden maximize/restore, offscreen minimize/restore, activation transfer; each one notice",dpi);
}
fn int main()
{
    exercise();
    io::printn("NATIVE_LIFECYCLE passed; visible maximize, monitor DPI transitions and foreground activation remain human checks");return 0;
}

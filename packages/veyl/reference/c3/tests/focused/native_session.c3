// Real hidden system Host/renderer windows; synthetic session messages target
// only the HWNDs owned by this fixture. --request-quit exercises the deferred
// Runtime path to this thread's actual quit queue. No OS shutdown is requested.
module native_session_focused;
import gpui @public,gpui::desktop @public,gpui::entity;
import ui,ui::windows @public,ui::view,ui::views,ui::elements;
import platform::application @public,platform::application::callbacks,platform::application::callback_values;
import platform::desktop @public,platform::windowing,platform::windows::raw @public;
import gpu @public,std::io,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;
alias entity=module gpui::entity;alias el=module ui::elements;
alias runtime=module platform::application;alias backend=module platform::desktop;
alias raw=module platform::windows::raw;
extern fn sz send_timeout(void* window,uint message,usz first,sz second,uint flags,uint timeout,usz* result) @cname("SendMessageTimeoutW");
extern fn int is_window(void* window) @cname("IsWindow");
extern fn int peek_message(void* message,void* window,uint first,uint last,uint remove) @cname("PeekMessageW");
struct Model { uint height; }
struct Trace {host::Host* desktop;uint launches,quits;}
fn void check(bool condition,String message)
{if(!condition){io::eprintfn("NATIVE HOST SESSION FAILED: %s",message);libc::exit(1);}}
fn void? render(entity::Context{Model} value,el::ComposeContext context)
{(void)context.add(el::box((el::Key)3,(float)value.read()!.height).bg(ui::rgb(0xffffff)))!;}
fn bool? observe(callback_values::View{Trace*} capture,runtime::Runtime* application,runtime::Event event)
{
    Trace* trace=capture.read()!;
    if(event.kind==runtime::CallbackKind.LAUNCH)trace.launches++;
    if(event.kind==runtime::CallbackKind.QUIT)
    {
        check(!trace.desktop.windows.count,"Runtime quit callback follows Host retirement of both real windows");
        trace.quits++;
    }
    return false;
}
fn void* handle(windows::AnyWindowHandle window)
{
    backend::Target* target=windows::access(window)!!.desktop.target;
    gpu::State* state=gpu::state_for(target.renderer)!!;raw::WindowHandles handles;
    check(raw::handles(state.window.state,&handles)==1&&handles.window!=null,"Private fixture obtains only its own native HWND");
    return handles.window;
}
fn void send(void* window,uint message,usz first,sz second,usz expected)
{
    usz result;
    check(send_timeout(window,message,first,second,3,500,&result)!=0&&result==expected,"Own hidden HWND accepts bounded synthetic session message");
}
fn bool native_quit_pending()
{
    // Private aligned scratch accommodates Win64 MSG; inspect only presence,
    // leaving WM_QUIT in the owning thread queue for the ordinary Host pump.
    ulong[8] message;
    return peek_message(&message,null,0x12,0x12,0)!=0;
}
fn int main(String[] args)
{
    uint ending;bool requested;
    if(args.len==2&&args[1]=="--second"){ending=1;}
    else if(args.len==2&&args[1]=="--request-quit"){requested=true;}
    else if(args.len!=1){return 2;}
    gpui::App app;app.init()!!;
    entity::Store{Model} store;store.init(&app)!!;
    ui::views::Registry erased;erased.init(&app)!!;
    entity::Entity{Model} model=store.new({12})!!;
    ui::view::View{Model} root=ui::view::adopt{Model}(&app,&model,&render)!!;
    ui::views::AnyView first_root=ui::view::erase{Model}(&erased,&root)!!;
    ui::views::AnyView second_root=first_root.clone()!!;
    host::Host desktop;desktop.init(&app,gpu::BackendPreference.WINDOWS_D3D12_FIRST)!!;
    platform::windowing::Options options=platform::windowing::options("GPUI hidden Host session check",64,64)!!;
    options.show=false;options.focus=false;
    windows::AnyWindowHandle[2] windows={desktop.open_options(&first_root,options)!!,desktop.open_options(&second_root,options)!!};
    void*[2] handles={handle(windows[0]),handle(windows[1])};
    foreach(window:windows)
    {platform::windowing::State state=desktop.window_state(window)!!;check(!state.visible&&!state.active,"Real system Host HWND remains hidden and inactive");}
    runtime::Runtime application;application.init(&app)!!;
    Trace trace={.desktop=&desktop};
    (void)callbacks::subscribe{Trace*}(&application,runtime::CallbackKind.LAUNCH,&trace,&observe)!!;
    (void)callbacks::subscribe{Trace*}(&application,runtime::CallbackKind.QUIT,&trace,&observe)!!;
    host::RoutedBatch* batch=mem::new(host::RoutedBatch);defer mem::free(batch);
    application.@run()
    {
        check(trace.launches==1&&!trace.quits,"Runtime launch runs once before native session dispatch");
        for(uint i=0;i<4;i++)
        {host::Step step=desktop.next(batch,false)!!;check(step==host::Step.INPUT||step==host::Step.IDLE,"Initial real Host polls retain both windows");}
        if(requested)
        {
            runtime::Status before=application.status()!!;
            check(before.phase==runtime::Phase.RUNNING&&!before.quit_requested&&!before.quit_posted&&!native_quit_pending(),"Real thread queue starts without quit and Runtime starts without request state");
            check(application.request_quit()!!&&!application.request_quit()!!,"Runtime queues one deferred request and suppresses a duplicate before flush");
            runtime::Status pending=application.status()!!;
            check(pending.phase==runtime::Phase.RUNNING&&pending.quit_requested&&!pending.quit_posted&&!trace.quits,"Pending request retains running Runtime and defers quit callback");
            check(!native_quit_pending()&&desktop.windows.count==2&&is_window(handles[0])!=0&&is_window(handles[1])!=0,"Deferred request leaves real quit queue empty and both owned HWNDs alive before flush");
            (void)app.flush()!!;
            runtime::Status posted=application.status()!!;
            check(posted.phase==runtime::Phase.RUNNING&&!posted.quit_requested&&posted.quit_posted&&!trace.quits&&native_quit_pending(),"Foreground flush posts real WM_QUIT and retires pending state without finishing Runtime");
            check(!application.request_quit()!!,"Posted request suppresses another quit request");
            (void)app.flush()!!;
            check(desktop.windows.count==2&&is_window(handles[0])!=0&&is_window(handles[1])!=0&&!trace.quits,"Repeated flush retains both HWNDs until ordinary Host polling");
        }
        else
        {
            foreach(handle:handles){send(handle,0x11,0,(sz)0x80000000,1);send(handle,0x16,0,(sz)0x80000000,0);}
            check(!trace.quits&&desktop.windows.count==2,"Query/canceled session does not invoke Runtime callback or retire retained windows");
            for(uint i=0;i<2;i++)
            {host::Step step=desktop.next(batch,false)!!;check(step==host::Step.INPUT||step==host::Step.IDLE,"Canceled session preserves actual system Host liveness");}
            send(handles[ending],0x16,1,(sz)0x80000000,0);
            send(handles[1-ending],0x16,1,0,0);
            check(!trace.quits&&desktop.windows.count==2&&is_window(handles[0])!=0&&is_window(handles[1])!=0,"Native ending dispatch defers C3 callbacks and owner cleanup");
        }
        check(desktop.next(batch,false)!!==host::Step.CLOSED,"Thread quit closes first retained Host window");
        windows::WindowId first_closed=batch.window.id;
        check(desktop.windows.count==1&&!trace.quits,"First checked owner retirement leaves peer for ordinary Host cleanup");
        check(desktop.next(batch,false)!!==host::Step.CLOSED&&!batch.window.id.equals(first_closed),"Thread quit closes the distinct peer window on next Host poll");
        check(desktop.next(batch,false)!!==host::Step.EMPTY&&!desktop.windows.count,"Both real HWNDs retire through ordinary Host.next without a native callback");
        check(is_window(handles[0])==0&&is_window(handles[1])==0&&!gpu::device_contexts,"Window cleanup retires both HWNDs and shared device owners");
        check(!trace.quits&&application.status()!!.phase==runtime::Phase.RUNNING,"Runtime remains running until caller exits scoped loop");
    }!!;
    check(trace.quits==1&&application.status()!!.phase==runtime::Phase.FINISHED,"Scoped loop exit invokes Runtime quit callback exactly once");
    application.finish()!!;check(trace.quits==1,"Repeated explicit finish does not redeliver quit callback");
    desktop.close()!!;application.close()!!;erased.close()!!;store.close()!!;app.close()!!;
    io::printfn("NATIVE_HOST_SESSION passed: ending_window=%s, request_quit=%s, real hidden system Host/GPU, deferred thread quit peer retirement, exactly-once Runtime finish; no OS shutdown or visible/IME/accessibility qualification",ending,requested);
    return 0;
}

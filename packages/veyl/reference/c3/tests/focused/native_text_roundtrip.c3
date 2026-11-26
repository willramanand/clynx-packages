// Actual hidden Host/Win32 text transport. Messages target only this fixture's
// two HWNDs; logical Tree focus does not activate either OS window. This is not
// keyboard injection, clipboard, actual IME, accessibility or desktop qualification.
module native_text_roundtrip_focused;
import gpui @public,gpui::entity,gpui::desktop @public,gpui::desktop::keys;
import ui,ui::windows @public,ui::view,ui::views,ui::elements;
import ui::input_handler @public,ui::input_handler::capture;
import input,input::bindings,text::unicode;
import platform::desktop @public,platform::windowing,platform::windows::raw @public;
import gpu @public,std::io,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;
alias entity=module gpui::entity;alias el=module ui::elements;
alias ih=module ui::input_handler;alias backend=module platform::desktop;
alias raw=module platform::windows::raw;
extern fn sz send_timeout(void* window,uint message,usz first,sz second,uint flags,uint timeout,usz* result) @cname("SendMessageTimeoutW");
extern fn int post_message(void* window,uint message,usz first,sz second) @cname("PostMessageW");
extern fn int is_window(void* window) @cname("IsWindow");
extern fn int get_keyboard_state(char* state) @cname("GetKeyboardState");
extern fn int set_keyboard_state(char* state) @cname("SetKeyboardState");
struct Model {char[128] text;uint length,units,changes,tag;}
struct Payload {uint* drops;uint tag;}
fn void Payload.dispose(&self){if(self.drops)(*self.drops)++;*self={};}
fn Payload? Payload.clone(self){Payload result=self;result.drops=null;return result;}
// Rendering checks a weak upgrade each time; committed Tree pins keep the
// resource alive after the fixture's explicit strong owner is released.
ih::WeakHandler[2] render_handlers;
fn void check(bool condition,String message)
{if(!condition){io::eprintfn("NATIVE HOST TEXT FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch error=#expression)return error==expected;return false;}
fn String contents(Model* model)=>(String)model.text[:model.length];
fn void? provider(capture::View{Model,Payload} capture,entity::Context{Model} model,ih::Control control,ih::Request request)
{
    Payload payload=capture.clone_owned()!;defer payload.dispose();
    Model value=model.read()!;check(payload.tag==value.tag,"Each handler keeps its own model and capture");
    switch(request.kind)
    {
        case ih::Kind.ACCEPTS_INPUT:control.accept()!;
        case ih::Kind.SELECTED_RANGE:control.selected({value.units,value.units})!;
        case ih::Kind.BOUNDS_FOR_RANGE:control.bounds({request.element_bounds.x+2,request.element_bounds.y+2,0,12})!;
        case ih::Kind.REPLACE_TEXT:
            check(!request.range.present&&request.text.len&&value.length+request.text.len<=value.text.len,"Native text reaches generic UTF16 provider as a selection replacement");
            foreach(byte:request.text)value.text[value.length++]=byte;
            value.units+=unicode::utf16_offset(request.text,(uint)request.text.len)!;
            value.changes++;model.set(value)!;control.accept()!;
        default:
    }
}
fn void? render(entity::Context{Model} model,el::ComposeContext context)
{Model value=model.read()!;ih::Handler handler=render_handlers[value.tag].upgrade()!;defer handler.release()!!;(void)context.add(el::box((el::Key)3,30).width(el::px(52)).handle_input(handler)!)!;}
fn void* handle(windows::AnyWindowHandle window)
{
    backend::Target* target=windows::access(window)!!.desktop.target;
    gpu::State* state=gpu::state_for(target.renderer)!!;raw::WindowHandles handles;
    check(raw::handles(state.window.state,&handles)==1&&handles.window!=null,"Private fixture obtains only its own HWND");return handles.window;
}
fn void character(void* window,uint unit)
{usz result;check(send_timeout(window,0x102,unit,1,3,500,&result)!=0&&result==0,"Own HWND accepts bounded WM_CHAR");}
fn windows::KeyDispatchResult dispatch(host::Host* desktop,host::RoutedBatch* batch,uint index,entity::Entity{Model} model,bool consume=false)
{
    input::bindings::Keymap map;
    return keys::@dispatch{Model}(desktop,batch,index,model,&map,0;windows::KeyStep step,windows::KeyControl control,entity::Context{Model} context,windows::Context window)
    {if(consume&&step.phase==windows::KeyPhase.RAW)control.prevent_default()!!;}!!;
}
fn uint window_index(windows::AnyWindowHandle window,windows::AnyWindowHandle[] windows)
{foreach(i,candidate:windows)if(window.id.equals(candidate.id))return(uint)i;check(false,"Host publishes only fixture-owned windows");return 0;}
fn void drain(host::Host* desktop,host::RoutedBatch* batch,windows::AnyWindowHandle[] windows,entity::Entity{Model}[] models)
{
    for(uint poll=0;poll<32;poll++)
    {
        host::Step step=desktop.next(batch,false)!!;
        if(step==host::Step.IDLE)return;
        check(step==host::Step.INPUT,"Bounded input drain retains live hidden windows");uint owner=window_index(batch.window,windows);
        foreach(i,event:batch.input.events()!!)
        {
            check(!event.key_ticket.present(),"Ordinary native text and key release never acquire key tickets");
            if(windows::consumer_event(event.kind)){(void)dispatch(desktop,batch,(uint)i,models[owner]);}
            else {(void)desktop.dispatch_batch_event(batch.window,&batch.input,(uint)i)!!;}
        }
    }
    check(false,"Native message drain reaches idle within bounded polls");
}
fn input::KeyTicket queued_space(host::Host* desktop,host::RoutedBatch* batch,windows::AnyWindowHandle window,void* native)
{
    check(post_message(native,0x100,0x20,0x390001)!=0,"Post WM_KEYDOWN only to own hidden HWND");
    for(uint poll=0;poll<16;poll++)
    {
        host::Step step=desktop.next(batch,false)!!;
        check(step==host::Step.INPUT||step==host::Step.IDLE,"Queued key poll stays bounded and live");
        if(step!=host::Step.INPUT)continue;
        check(batch.window.id.equals(window.id),"Queued key remains isolated to its receiving Host window");
        foreach(event:batch.input.events()!!)
        {
            if(event.kind!=input::Kind.KEY_DOWN)continue;
            check(event.key==input::Key.SPACE&&event.key_ticket.present(),"Actual Win32 queued key carries an owned translation ticket");
            check(batch.input.count==1,"Prepared idle fixture publishes the queued key alone");return event.key_ticket;
        }
        check(!batch.input.count,"No unrelated input precedes the queued key");
    }
    check(false,"Posted key reaches Host within bounded polls");return {};
}
fn int main()
{
    gpui::App app;app.init()!!;entity::Store{Model} store;store.init(&app)!!;
    ui::views::Registry views;views.init(&app)!!;ih::Registry handlers;handlers.init(&app)!!;
    entity::Entity{Model}[2] models;ih::Handler[2] owned_handlers;uint[2] drops;
    ui::views::AnyView[2] roots;
    for(uint i=0;i<2;i++)
    {
        models[i]=store.new({.tag=i})!!;Payload payload={&drops[i],i};
        owned_handlers[i]=capture::adopt{Model,Payload}(&handlers,models[i].downgrade()!!,&payload,&provider)!!;
        render_handlers[i]=owned_handlers[i].downgrade()!!;
        ui::view::View{Model} root=ui::view::clone_entity{Model}(&app,models[i],&render)!!;
        roots[i]=ui::view::erase{Model}(&views,&root)!!;
    }
    host::Host desktop;desktop.init(&app,gpu::BackendPreference.WINDOWS_D3D12_FIRST)!!;
    platform::windowing::Options options=platform::windowing::options("GPUI hidden Host text check",64,64)!!;
    options.show=false;options.focus=false;
    windows::AnyWindowHandle[2] windows={desktop.open_options(&roots[0],options)!!,desktop.open_options(&roots[1],options)!!};
    void*[2] natives={handle(windows[0]),handle(windows[1])};
    host::RoutedBatch* batch=mem::new(host::RoutedBatch);defer mem::free(batch);
    host::RoutedBatch* peer=mem::new(host::RoutedBatch);defer mem::free(peer);
    drain(&desktop,batch,windows[..],models[..]);
    foreach(window:windows)
    {
        platform::windowing::State state=desktop.window_state(window)!!;
        check(!state.visible&&!state.active,"Real windows remain hidden and inactive");
        el::Key[3] path={(el::Key)1,(el::Key)2,(el::Key)3};
        windows::access(window)!!.tree.focus(window.find(path[..])!!)!!;
        windows::access(window)!!.tree.window_focus(true)!!;
    }
    (void)desktop.draw()!!;drain(&desktop,batch,windows[..],models[..]);
    character(natives[0],'A');character(natives[1],'B');
    check(!models[0].read(&app)!!.changes&&!models[1].read(&app)!!.changes,"Native WndProc only queues text until C3 Host dispatch");
    drain(&desktop,batch,windows[..],models[..]);
    character(natives[0],0xd83d);character(natives[1],'C');
    drain(&desktop,batch,windows[..],models[..]);
    Model first=models[0].read(&app)!!;Model second=models[1].read(&app)!!;
    check(contents(&first)=="A"&&contents(&second)=="BC","Pending high surrogate waits while peer receives ordinary text");
    character(natives[1],0xde00);character(natives[0],0xde00);character(natives[0],0xd800);character(natives[0],'Q');
    drain(&desktop,batch,windows[..],models[..]);first=models[0].read(&app)!!;second=models[1].read(&app)!!;
    check(contents(&first)=="A\U0001f600\ufffdQ"&&first.units==5&&first.changes==4,"Native surrogate pair and malformed-prefix replacement preserve scalar order and UTF16 selection units");
    check(contents(&second)=="BC\ufffd"&&second.units==3&&second.changes==3,"Orphan peer low surrogate cannot complete another window's pending high surrogate");
    // SetKeyboardState changes only this thread's keyboard state. Preserve and
    // restore it so Space translation is independent of held desktop modifiers.
    char[256] saved,neutral;check(get_keyboard_state(&saved[0])!=0&&set_keyboard_state(&neutral[0])!=0,"Fixture scopes neutral thread keyboard state");
    defer check(set_keyboard_state(&saved[0])!=0,"Restore thread keyboard state");
    input::KeyTicket first_ticket=queued_space(&desktop,batch,windows[0],natives[0]);
    input::KeyTicket second_ticket=queued_space(&desktop,peer,windows[1],natives[1]);
    check(first_ticket.window!=second_ticket.window,"Both real windows own distinct simultaneous key tickets");
    host::RoutedBatch* fenced=mem::new(host::RoutedBatch);
    check(@fault_is(desktop.next(fenced,false),input::KEY_PENDING),"Pending decisions fence further native polling");mem::free(fenced);
    check(@fault_is(desktop.key_decision(windows[1],first_ticket,true),input::STALE_KEY),"Foreign-window translation decision rejects without consuming either ticket");
    check(dispatch(&desktop,batch,0,models[0],true).consumed,"Scoped raw prevention consumes first native ticket");
    check(!dispatch(&desktop,peer,0,models[1]).consumed,"Unbound peer key acknowledges false and requests native TranslateMessage");
    check(@fault_is(desktop.key_decision(windows[0],first_ticket,true),input::STALE_KEY)&&@fault_is(desktop.key_decision(windows[1],second_ticket,false),input::STALE_KEY),"Each native ticket accepts exactly one decision");
    drain(&desktop,batch,windows[..],models[..]);first=models[0].read(&app)!!;second=models[1].read(&app)!!;
    check(contents(&first)=="A\U0001f600\ufffdQ"&&first.changes==4,"Consumed real key produces no WM_CHAR or provider replacement");
    check(contents(&second)=="BC\ufffd "&&second.units==4&&second.changes==4,"Unconsumed real key translates once into same-window generic provider text");
    input::KeyTicket next_ticket=queued_space(&desktop,batch,windows[0],natives[0]);
    check(next_ticket.window==first_ticket.window&&next_ticket.sequence>first_ticket.sequence,"Acknowledged window resumes with a fresh monotonic native ticket");
    check(!dispatch(&desktop,batch,0,models[0]).consumed,"Previously consumed window can later request translation");
    foreach(native:natives)check(post_message(native,0x101,0x20,(sz)0xc0390001)!=0,"Post own native key release");
    drain(&desktop,batch,windows[..],models[..]);first=models[0].read(&app)!!;second=models[1].read(&app)!!;
    check(contents(&first)=="A\U0001f600\ufffdQ "&&first.changes==5&&second.changes==4,"Resumed translation and ticket-free releases preserve peer isolation");
    foreach(window:windows)
    {platform::windowing::State state=desktop.window_state(window)!!;check(!state.visible&&!state.active,"Synthetic input and logical focus leave both OS windows hidden and inactive");}
    for(uint i=0;i<2;i++){owned_handlers[i].release()!!;check(!drops[i],"Committed Tree retains handler after fixture owner release");}
    character(natives[0],0xd800);windows[0].remove()!!;render_handlers[0]={};
    check(is_window(natives[0])==0&&drops[0]==1&&is_window(natives[1])!=0&&!drops[1],"Removing first window retires native decoder and its handler while peer stays owned");
    character(natives[1],'Z');drain(&desktop,batch,windows[1:1],models[1:1]);second=models[1].read(&app)!!;
    check(contents(&second)=="BC\ufffd Z"&&second.changes==5&&models[0].read(&app)!!.changes==5,"Surviving window delivers text without flushing retired peer surrogate");
    desktop.close()!!;render_handlers[1]={};check(is_window(natives[1])==0&&drops[1]==1&&!gpu::device_contexts,"Final Host close retires HWND, handler captures and shared device owners");
    views.close()!!;handlers.close()!!;foreach(model:models)model.release()!!;store.close()!!;app.close()!!;
    io::printn("NATIVE_HOST_TEXT passed: two hidden real Host/GPU HWNDs, generic UTF16 providers, deferred WM_CHAR/surrogate ordering, isolated native key tickets, consumed/unconsumed TranslateMessage, exactly-once capture teardown; no OS keyboard injection/IME/clipboard/accessibility qualification");return 0;
}

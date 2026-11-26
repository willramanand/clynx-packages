// Hidden real Win32 key transport; only this fixture's HWND and thread state.
// No global input injection, layout switch, clipboard or desktop qualification.
module native_number_shortcuts_focused;
import gpui @public,gpui::typed_action,gpui::entity,gpui::desktop @public,gpui::desktop::keys;
import ui,ui::windows @public,ui::view,ui::views,ui::elements;
import ui::input_handler @public,ui::input_handler::capture;
import ui::window::typed_actions,ui::window::action_capture;
import input,input::typed_bindings,input::typed_named_bindings,input::keyboard,input::keystroke;
import platform::desktop @public,platform::windowing,platform::windows::raw @public;
import gpu @public,std::io,libc;
alias host=module gpui::desktop;alias w=module ui::windows;alias e=module ui::elements;
alias ih=module ui::input_handler;alias raw=module platform::windows::raw;
alias n=module input::typed_named_bindings;
extern fn int post_message(void* window,uint message,usz first,sz second) @cname("PostMessageW");
extern fn int get_keyboard_state(char* state) @cname("GetKeyboardState");
extern fn int set_keyboard_state(char* state) @cname("SetKeyboardState");
extern fn uint map_virtual_key(uint code,uint kind) @cname("MapVirtualKeyW");
struct Model {uint actions,last,length;char[32] text;}
struct Command {uint value;}
fn bool Command.equals(self,Command other)=>self.value==other.value;
fn Command? Command.clone(self)=>self;
ih::WeakHandler weak_handler;
fn void check(bool yes,String message){if(!yes){io::eprintfn("NATIVE NUMBER FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void? provider(capture::View{Model,uint} capture,entity::Context{Model} model,ih::Control control,ih::Request request)
{
    Model value=model.read()!;
    switch(request.kind)
    {
        case ih::Kind.ACCEPTS_INPUT:control.accept()!;
        case ih::Kind.SELECTED_RANGE:control.selected({value.length,value.length})!;
        case ih::Kind.BOUNDS_FOR_RANGE:control.bounds({0,0,0,12})!;
        case ih::Kind.REPLACE_TEXT:
            check(value.length+request.text.len<=value.text.len,"Bounded provider text");
            foreach(byte:request.text)value.text[value.length++]=byte;
            model.set(value)!;control.accept()!;
        default:
    }
}
fn void? render(entity::Context{Model} model,e::ComposeContext context)
{
    ih::Handler handler=weak_handler.upgrade()!;defer handler.release()!!;
    (void)context.add(e::box((e::Key)3,30).width(e::px(52)).on_typed_action(Command).handle_input(handler)!)!;
    (void)context.add(e::box((e::Key)4,20).focusable().on_typed_action(Command))!;
}
fn void? command(ui::window::action_capture::View{uint} capture,gpui::ActionView action,e::ActionEntry entry,w::ActionControl control,entity::Context{Model} model,w::Context window)
{Model value=model.read()!;value.actions++;value.last=typed_action::downcast{Command}(action)!.read()!.value;model.set(value)!;}
fn void drain(host::Host* desktop,host::RoutedBatch* batch,entity::Entity{Model} model,n::NamedKeymap* map)
{
    for(uint poll=0;poll<32;poll++)
    {
        host::Step step=desktop.next(batch,false)!!;if(step==host::Step.IDLE)return;
        check(step==host::Step.INPUT,"Hidden Host stays live");
        foreach(i,event:batch.input.events()!!)
        {
            check(!event.key_ticket.present(),"Drain contains no undecided key");
            if(w::consumer_event(event.kind))
            {(void)gpui::desktop::keys::@dispatch_typed_when{Model}(desktop,batch,(uint)i,model,map,0;w::KeyStep key_step,w::KeyControl key_control,entity::Context{Model} context,w::Context key_window){}!!;}
            else{(void)desktop.dispatch_batch_event(batch.window,&batch.input,(uint)i)!!;}
        }
    }
    check(false,"Hidden queue drains within bound");
}
fn void key_case(host::Host* desktop,host::RoutedBatch* batch,w::AnyWindowHandle window,void* native,entity::Entity{Model} model,gpui::App* app,n::NamedKeymap* map,uint vk,input::Key expected,bool control,uint expected_action)
{
    char[256] state;state[vk]=0x80;if(control){state[0x11]=0x80;state[0xa2]=0x80;}
    check(set_keyboard_state(&state[0])!=0,"Scope this thread's actual keyboard state");
    uint scan=map_virtual_key(vk,0);check(scan!=0,"Native key has a scan code");
    check(post_message(native,0x100,vk,(sz)(1|(scan<<16)))!=0,"Post WM_KEYDOWN to own hidden HWND");
    Model before=model.read(app)!!;
    for(uint poll=0;poll<16;poll++)
    {
        host::Step step=desktop.next(batch,false)!!;if(step==host::Step.IDLE)continue;
        check(step==host::Step.INPUT&&batch.window.id.equals(window.id),"Key remains in owned Host window");
        foreach(i,event:batch.input.events()!!)
        {
            if(event.kind!=input::Kind.KEY_DOWN)continue;
            check(event.key==expected&&event.modifiers==(control?input::CONTROL:(input::Modifiers)0)&&event.key_ticket.present(),"Native VK, actual modifier bits and owned ticket survive transport");
            io::printfn("NATIVE_NUMBER vk=%x scan=%x mods=%d mode=%d text_len=%d text='%s'",vk,scan,event.modifiers,(uint)event.key_text.mode,event.key_text.length,event.key_text.value()!!);
            input::KeyTicket stale=event.key_ticket;stale.sequence++;
            check(@fault_is(desktop.key_decision(window,stale,true),input::STALE_KEY),"Stale owned sequence cannot consume pending native key");
            w::KeyDispatchResult result=gpui::desktop::keys::@dispatch_typed_when{Model}(desktop,batch,(uint)i,model,map,0;w::KeyStep key_step,w::KeyControl key_control,entity::Context{Model} context,w::Context current){}!!;
            check(@fault_is(desktop.key_decision(window,event.key_ticket,false),input::STALE_KEY),"Dispatched native ticket accepts exactly one decision");
            io::printfn("NATIVE_NUMBER result commands=%d consumed=%s",result.commands,result.consumed);
            check(result.commands==(expected_action?1:0)&&result.consumed==(expected_action!=0),"Logical digit typed action has expected native consumption");
            check(post_message(native,0x101,vk,(sz)(0xc0000001|(scan<<16)))!=0,"Post own key release");
            drain(desktop,batch,model,map);Model after=model.read(app)!!;
            check(after.actions==before.actions+(expected_action?1:0)&&(!expected_action||after.last==expected_action),"Typed action receives intended digit payload exactly once");
            check(!expected_action||after.length==before.length,"Consumed shortcut generates no provider text");return;
        }
        check(!batch.input.count,"No other input precedes queued key");
    }
    check(false,"Native key arrives within bounded polls");
}
fn int main()
{
    gpui::App app;app.init()!!;entity::Store{Model} store;store.init(&app)!!;entity::Entity{Model} model=store.new({})!!;
    ui::views::Registry views;views.init(&app)!!;ih::Registry handlers;handlers.init(&app)!!;uint payload;
    ih::Handler handler=capture::adopt{Model,uint}(&handlers,model.downgrade()!!,&payload,&provider)!!;weak_handler=handler.downgrade()!!;
    ui::view::View{Model} root=ui::view::clone_entity{Model}(&app,model,&render)!!;ui::views::AnyView erased=ui::view::erase{Model}(&views,&root)!!;
    host::Host desktop;desktop.init(&app,gpu::BackendPreference.WINDOWS_D3D12_FIRST)!!;
    platform::windowing::Options options=platform::windowing::options("GPUI native number shortcut check",64,64)!!;options.show=false;options.focus=false;
    w::AnyWindowHandle window=desktop.open_options(&erased,options)!!;
    platform::desktop::Target* target=w::access(window)!!.desktop.target;gpu::State* gpu_state=gpu::state_for(target.renderer)!!;raw::WindowHandles handles;check(raw::handles(gpu_state.window.state,&handles)==1,"Get only fixture HWND");
    host::RoutedBatch* batch=mem::new(host::RoutedBatch);defer mem::free(batch);n::NamedKeymap* map=mem::new(n::NamedKeymap);defer mem::free(map);
    input::keyboard::Snapshot* snapshot=mem::new(input::keyboard::Snapshot);defer mem::free(snapshot);
    input::keyboard::capture(snapshot)!!;io::printfn("NATIVE_NUMBER layout=%s entries=%d",snapshot.id.value()!!,snapshot.count);(void)map.set_keyboard(snapshot)!!;
    gpui::ActionType type=typed_action::declare{Command}(&app,{.name="NativeNumberCommand",.no_json=true})!!;
    String[4] shortcuts={"ctrl-1","ctrl-2","ctrl-3","ctrl-4"};
    foreach(i,shortcut:shortcuts)
    {
        gpui::ActionOwner owner=typed_action::create{Command}(type,{(uint)i+1})!!;input::typed_bindings::Value value=input::typed_bindings::adopt(&owner)!!;
        (void)map.add_logical_binding(shortcut,{.action=value},platform::OperatingSystem.WINDOWS)!!;value.release()!!;
    }
    gpui::ActionOwner search_owner=typed_action::create{Command}(type,{5})!!;input::typed_bindings::Value search=input::typed_bindings::adopt(&search_owner)!!;
    input::bindings::Stroke[1] search_keys={{input::Key.F,input::CONTROL}};
    (void)map.add_binding(search_keys[..],{.action=search})!!;search.release()!!;
    w::ActionBinding binding=ui::window::typed_actions::on_typed_action{Model,uint}(window,model,0,&command)!!;
    drain(&desktop,batch,model,map);e::Key[3] path={(e::Key)1,(e::Key)2,(e::Key)3};
    w::access(window)!!.tree.focus(window.find(path[..])!!)!!;w::access(window)!!.tree.window_focus(true)!!;
    (void)desktop.draw()!!;drain(&desktop,batch,model,map);
    char[256] saved;check(get_keyboard_state(&saved[0])!=0,"Save this thread's keyboard state");defer check(set_keyboard_state(&saved[0])!=0,"Restore this thread's keyboard state");
    for(uint vk=0x31;vk<=0x34;vk++)key_case(&desktop,batch,window,handles.window,model,&app,map,vk,bitcast((uint)input::Key.DIGIT_1+vk-0x31,input::Key),true,vk-0x30);
    key_case(&desktop,batch,window,handles.window,model,&app,map,0x46,input::Key.F,true,5);
    key_case(&desktop,batch,window,handles.window,model,&app,map,0x35,input::Key.DIGIT_5,true,0);
    key_case(&desktop,batch,window,handles.window,model,&app,map,0x74,input::Key.F5,false,0);
    path[2]=(e::Key)4;w::access(window)!!.tree.focus(window.find(path[..])!!)!!;
    key_case(&desktop,batch,window,handles.window,model,&app,map,0x34,input::Key.DIGIT_4,true,4);
    path[2]=(e::Key)3;w::access(window)!!.tree.focus(window.find(path[..])!!)!!;
    key_case(&desktop,batch,window,handles.window,model,&app,map,0x34,input::Key.DIGIT_4,false,0);
    Model final=model.read(&app)!!;check(final.actions==6&&final.length==1&&final.text[0]=='4',"All four Ctrl shortcuts and ordinary translated 4 reach intended routes");
    platform::windowing::State state=desktop.window_state(window)!!;check(!state.visible&&!state.active,"Native checks retain hidden inactive window");
    map.release()!!;binding.cancel()!!;handler.release()!!;desktop.close()!!;weak_handler={};views.close()!!;handlers.close()!!;model.release()!!;store.close()!!;app.close()!!;
    io::printn("NATIVE_NUMBER_SHORTCUTS passed: owned hidden HWND, actual scoped Win32 keyboard state, four logical Ctrl digit typed actions and ordinary TranslateMessage provider text; no global input injection/IME/accessibility qualification");return 0;
}

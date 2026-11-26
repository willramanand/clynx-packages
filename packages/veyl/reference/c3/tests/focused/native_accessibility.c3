// SDK UIA client, two own hidden/inactive Host HWNDs, ordinary checked action pump.
// No global desktop traversal, OS policy changes or screen-reader qualification.
module native_accessibility_focused;
import gpui @public,gpui::entity,gpui::desktop @public;
import ui,ui::windows @public,ui::view,ui::views,ui::elements @public,ui::accessibility @public;
import accessibility @public,platform::desktop @public,platform::windowing,platform::windows::raw @public;
import ui::accessibility::capture,text::editing @public;
import gpu @public,std::io,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;alias el=module ui::elements;
alias entity=module gpui::entity;alias sem=module ui::accessibility;alias a11y=module accessibility;
alias backend=module platform::desktop;alias raw=module platform::windows::raw;
alias edit=module text::editing;alias capture=module ui::accessibility::capture;
extern fn void* client_start(void* first,void* second) @cname("gpui_host_a11y_start");
extern fn int client_phase(void* probe) @cname("gpui_host_a11y_phase");
extern fn void client_advance(void* probe,int phase) @cname("gpui_host_a11y_advance");
extern fn void client_finish(void* probe) @cname("gpui_host_a11y_finish");
extern fn ulong tick() @cname("GetTickCount64");
extern fn void pause(uint milliseconds) @cname("Sleep");
extern fn int is_window(void* window) @cname("IsWindow");
const String INITIAL="A\u0301\U0001f600\nB";
const String CHANGED="Z\u0301\U0001f642\nC";
struct Model {edit::Buffer value;uint tag,values,selections,invocations;bool read_only;}
struct Payload {edit::History* history;uint* drops;uint tag;}
fn void Payload.dispose(&self){if(self.drops)(*self.drops)++;*self={};}
fn Payload? Payload.clone(self){Payload result=self;result.drops=null;return result;}
sem::WeakHandler[3][2] render_handlers;
windows::AnyWindowHandle[2] owned_windows;
a11y::ActionRequest captured_value;
uint delivered;
fn void check(bool ok,String message)
{if(!ok){io::eprintfn("NATIVE HOST ACCESSIBILITY FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void? action(capture::View{Model,Payload} capture,entity::Context{Model} context,sem::Control control,sem::Event event)
{
    Payload payload=capture.clone_owned()!;defer payload.dispose();Model model=context.read()!;
    check(payload.tag==model.tag,"Native semantic handler retains its own model/capture");
    if(event.request.action==a11y::Action.CLICK){model.invocations++;context.set(model)!;return;}
    control.validate_editor(model.value.value()!)!;
    edit::History* staged=mem::new(edit::History);defer mem::free(staged);*staged=*payload.history;
    if(event.request.action==a11y::Action.SET_VALUE){
        (void)staged.set_value(&model.value,(String)event.request.data.value[:event.request.data.length])!;model.values++;
    }else{
        edit::Selection selected=control.selection(model.value.value()!)!;
        (void)staged.select(&model.value,selected.anchor,selected.caret)!;model.selections++;
    }
    context.set(model)!;*payload.history=*staged;
}
fn void? render(entity::Context{Model} context,el::ComposeContext compose)
{
    Model model=context.read()!;
    sem::Handler[3] handlers;foreach(i,&handler:handlers)*handler=render_handlers[model.tag][i].upgrade()!;
    defer foreach(&handler:handlers)handler.dispose();
    (void)compose.add(el::box((el::Key)3,24).width(el::px(96)).accessible_button(model.tag==0 ? "Host button zero":"Host button one").a11y_handlers(handlers[2:1])!)!;
    sem::Semantics properties;properties.editor_text(model.value.value()!,model.value.selection()!)!;
    properties.handlers[0]=handlers[0];properties.handlers[1]=handlers[1];properties.handler_count=2;
    if(model.read_only)properties.flag(a11y::Flag.READ_ONLY)!;
    (void)compose.add(el::box((el::Key)4,30).width(el::px(120)).semantics(&properties).role(a11y::Role.MULTILINE_TEXT_INPUT).aria_label(model.tag==0 ? "Host editor zero":"Host editor one"))!;
}
fn void* handle(windows::AnyWindowHandle window)
{
    backend::Target* target=windows::access(window)!!.desktop.target;
    gpu::State* renderer=gpu::state_for(target.renderer)!!;raw::WindowHandles handles;
    check(raw::handles(renderer.window.state,&handles)==1&&handles.window!=null,"Only fixture-owned native HWNDs are passed to client");return handles.window;
}
fn void pump(host::Host* desktop,host::RoutedBatch* batch)
{
    host::Step step=desktop.next(batch,false)!!;
    check(step==host::Step.INPUT||step==host::Step.IDLE,"Ordinary bounded Host pump retains own windows");
    a11y::ActionRequest[] requests=mem::new_array(a11y::ActionRequest,4);defer mem::free(requests);
    foreach(window:owned_windows){
        uint count=desktop.drain_accessibility_actions(window,requests[:4])!!;
        for(uint i=0;i<count;i++){
            if(requests[i].action==a11y::Action.SET_VALUE)captured_value=requests[i];
            check(window.dispatch_accessibility(requests[i])!!.delivered,"Actual native queue delivers through checked semantic handlers");delivered++;
        }
    }
    (void)desktop.draw()!!;
}
fn void wait(host::Host* desktop,host::RoutedBatch* batch,void* probe,int phase)
{
    ulong deadline=tick()+10000;
    while(client_phase(probe)<phase){check(client_phase(probe)>=0,"SDK action client succeeds");check(tick()<deadline,"Client phase completes within ten seconds");pump(desktop,batch);pause(1);}
}
fn void settle(host::Host* desktop,host::RoutedBatch* batch,uint expected)
{ulong deadline=tick()+3000;while(delivered<expected){check(tick()<deadline,"Native action reaches owner within three seconds");pump(desktop,batch);pause(1);}pump(desktop,batch);check(delivered==expected,"No duplicate or peer action was delivered");}
fn int main()
{
    gpui::App app;app.init()!!;entity::Store{Model}* models=mem::new(entity::Store{Model});defer mem::free(models);models.init(&app)!!;ui::views::Registry views;views.init(&app)!!;
    entity::Entity{Model}[2] model;ui::views::AnyView[2] roots;sem::Registry handlers;handlers.init(&app)!!;
    sem::Handler[3][2] owned_handlers;edit::History[] histories=mem::new_array(edit::History,2);defer mem::free(histories);uint[2] drops;
    for(uint i=0;i<2;i++){
        Model value={.value=edit::multiline_buffer(INITIAL)!!,.tag=i};(void)value.value.select(9,3)!!;model[i]=models.new(value)!!;
        a11y::Action[3] kinds={a11y::Action.SET_VALUE,a11y::Action.SET_TEXT_SELECTION,a11y::Action.CLICK};
        foreach(j,kind:kinds){Payload payload={&histories[i],&drops[i],i};owned_handlers[i][j]=capture::adopt{Model,Payload}(&handlers,kind,model[i].downgrade()!!,&payload,&action)!!;render_handlers[i][j]=owned_handlers[i][j].downgrade()!!;}
        ui::view::View{Model} root=ui::view::clone_entity{Model}(&app,model[i],&render)!!;
        roots[i]=ui::view::erase{Model}(&views,&root)!!;
    }
    host::Host desktop;desktop.init(&app,gpu::BackendPreference.WINDOWS_D3D12_FIRST)!!;
    platform::windowing::Options options=platform::windowing::options("GPUI hidden Host accessibility check",192,144)!!;options.show=false;options.focus=false;
    windows::AnyWindowHandle[2] window={desktop.open_options(&roots[0],options)!!,desktop.open_options(&roots[1],options)!!};
    owned_windows=window;
    void*[2] native={handle(window[0]),handle(window[1])};
    foreach(value:window){a11y::ProviderStatus status=desktop.enable_semantics(value,"Hidden Host semantics")!!;check(status.installed&&!status.active,"Host installs inactive native placeholder before actual client demand");}
    host::RoutedBatch* batch=mem::new(host::RoutedBatch);defer mem::free(batch);
    void* probe=client_start(native[0],native[1]);wait(&desktop,batch,probe,1);
    for(uint poll=0;poll<64;poll++){
        pump(&desktop,batch);
        if(desktop.accessibility_status(window[0])!!.published_tree&&desktop.accessibility_status(window[1])!!.published_tree)break;
    }
    foreach(value:window){a11y::ProviderStatus status=desktop.accessibility_status(value)!!;platform::windowing::State state=desktop.window_state(value)!!;
        check(status.active&&status.published_tree&&status.published_revision,"Actual UIA placeholder demand produces committed Host publication");check(!state.visible&&!state.active,"UIA reads retain hidden inactive native windows");}
    client_advance(probe,2);wait(&desktop,batch,probe,3);settle(&desktop,batch,1);
    Model first=model[0].read(&app)!!;Model peer=model[1].read(&app)!!;
    check(first.value.value()!!==CHANGED&&first.values==1&&histories[0].count==2,"SDK SetValue commits Unicode model and one undo transaction");
    check(peer.value.value()!!==INITIAL&&!peer.values&&!histories[1].count,"SDK SetValue preserves peer model/history");
    check(@fault_is(window[0].dispatch_accessibility(captured_value),a11y::STALE_NODE),"Captured actual native request expires after refreshed publication");
    edit::Buffer undone=first.value;edit::History* undo=mem::new(edit::History);*undo=histories[0];
    (void)undo.undo(&undone)!!;check(undone.value()!!==INITIAL&&undone.selected.anchor==9&&undone.selected.caret==3,"Native SetValue undo restores exact prior reversed selection");mem::free(undo);
    client_advance(probe,4);wait(&desktop,batch,probe,5);settle(&desktop,batch,2);
    first=model[0].read(&app)!!;check(first.selections==1&&first.value.selected.anchor==0&&first.value.selected.caret==9&&histories[0].count==2,"SDK Select commits grapheme byte positions without extra undo entry");
    client_advance(probe,6);wait(&desktop,batch,probe,7);settle(&desktop,batch,3);
    first=model[0].read(&app)!!;check(first.invocations==1&&!model[1].read(&app)!!.invocations,"SDK Invoke changes only its bound model");
    model[0].@update(&app;entity::Context{Model} context){Model value=context.read()!!;value.read_only=true;context.set(value)!!;}!!;pump(&desktop,batch);
    client_advance(probe,8);wait(&desktop,batch,probe,9);pump(&desktop,batch);
    first=model[0].read(&app)!!;check(delivered==3&&first.value.value()!!==CHANGED&&first.values==1,"Read-only native SetValue rejects before owner mutation");
    peer=model[1].read(&app)!!;check(peer.value.value()!!==INITIAL&&peer.value.selected.anchor==9&&peer.value.selected.caret==3&&!peer.values&&!peer.selections&&!peer.invocations&&!histories[1].count,"All native actions preserve complete peer text/selection/history/counters");
    foreach(value:window){platform::windowing::State state=desktop.window_state(value)!!;check(!state.visible&&!state.active,"All SDK actions retain hidden inactive native windows");}
    desktop.clear_accessibility(window[0])!!;client_advance(probe,10);wait(&desktop,batch,probe,11);
    window[0].remove()!!;check(!is_window(native[0])&&is_window(native[1]),"First Host close preserves independent peer HWND");
    window[1].remove()!!;check(!is_window(native[1])&&!gpu::device_contexts,"Both owned HWNDs and shared GPU retire");
    client_advance(probe,12);ulong deadline=tick()+10000;
    while(client_phase(probe)<13){check(client_phase(probe)>=0&&tick()<deadline,"Closed provider read completes within deadline");pause(1);}
    client_finish(probe);desktop.close()!!;views.close()!!;
    foreach(&group:owned_handlers)foreach(&handler:group)handler.dispose();check(drops[0]==3&&drops[1]==3,"All semantic capture owners drop exactly once after committed Trees retire");handlers.close()!!;
    foreach(value:model)value.release()!!;models.close()!!;app.close()!!;
    io::printn("NATIVE_HOST_ACCESSIBILITY passed: two hidden inactive Host HWNDs, actual SDK MTA UIA reads/SetValue/Select/Invoke, Unicode model/history/selection publication, stale/read-only/retired rejection, peer isolation, capture/COM/Host/GPU cleanup; no screen-reader/broad AT qualification");return 0;
}

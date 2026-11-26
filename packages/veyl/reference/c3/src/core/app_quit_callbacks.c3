module gpui::app_quit <PayloadType>;
import gpui @public,gpui::app_quit_values;
alias View=app_quit_values::View{PayloadType};
alias Callback=fn void?(View capture,gpui::QuitContext context);
struct Capture @private { PayloadType value; Callback callback; }
fn void dispose(void* payload) @private
{
    Capture* capture=payload;
    $if $defined(PayloadType.dispose):capture.value.dispose();$endif
    mem::free(capture);
}
fn void? deliver(void* payload,gpui::QuitContext context) @private
{ Capture* capture=payload;capture.callback({context},context)!; }
fn gpui::QuitSubscription? adopt(gpui::App* app,PayloadType* source,Callback callback)
{
    if(!callback)return gpui::INVALID_CALLBACK~;
    uint index=gpui::quit_admission(app,source)!;
    Capture* capture=mem::new(Capture);capture.value=*source;capture.callback=callback;
    gpui::QuitSubscription result=gpui::register_quit(app,index,capture,&capture.value,PayloadType,&deliver,&dispose);
    *source={};return result;
}
macro gpui::QuitSubscription? subscribe(gpui::App* app,PayloadType value,Callback callback)
{
    $assert !$defined(PayloadType.dispose):"Disposable quit capture requires explicit adopt";
    return adopt(app,&value,callback);
}

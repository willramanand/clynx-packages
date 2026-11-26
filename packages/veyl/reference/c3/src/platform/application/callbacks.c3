module platform::application::callbacks <PayloadType>;
import gpui, platform::application @public, platform::application::callback_values;
alias app=module platform::application;
alias View=callback_values::View{PayloadType};
alias Callback=fn bool?(View capture,app::Runtime* runtime,app::Event event);
struct Capture @private { PayloadType value; Callback callback; }
fn void dispose(void* payload) @private
{
    Capture* capture=payload;
    $if $defined(PayloadType.dispose): capture.value.dispose(); $endif
    mem::free(capture);
}
fn bool? deliver(void* payload,app::Runtime* runtime,app::CallbackScope scope,app::Event event) @private
{ Capture* capture=payload; return capture.callback({scope},runtime,event); }
fn app::CallbackToken? adopt(app::Runtime* runtime,app::CallbackKind kind,PayloadType* source,Callback callback)
{
    if (!callback) return gpui::INVALID_CALLBACK~;
    app::admit_callback(runtime,kind,source)!;
    Capture* capture=mem::new(Capture); defer catch mem::free(capture);
    capture.value=*source; capture.callback=callback;
    app::CallbackToken token=app::register_callback(runtime,kind,capture,&capture.value,PayloadType,&deliver,&dispose)!;
    *source={}; return token;
}
macro app::CallbackToken? subscribe(app::Runtime* runtime,app::CallbackKind kind,PayloadType value,Callback callback)
{
    $assert !$defined(PayloadType.dispose) : "Disposable captures require explicit adopt";
    return adopt(runtime,kind,&value,callback);
}

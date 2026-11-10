module gpui::deferred_app <PayloadType>;
import gpui @public, gpui::deferred_values;
alias View = deferred_values::View{PayloadType};
alias Callback = fn void?(View capture, gpui::App* app);
struct Capture { PayloadType value; Callback callback; }
fn void dispose(void* state) @private
{
    Capture* capture = state;
    $if $defined(PayloadType.dispose): capture.value.dispose(); $endif
    mem::free(capture);
}
fn bool? deliver(void* state, gpui::App* app, gpui::Deferred token) @private
{
    Capture* capture = state; capture.callback({token}, app)!; return true;
}
fn gpui::Deferred? adopt(gpui::App* app, PayloadType* source, Callback callback)
{
    if (!callback) return gpui::INVALID_CALLBACK~;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    uint index = gpui::deferred_room(app, source)!;
    Capture* capture = mem::new(Capture); capture.value = *source; capture.callback = callback; *source = {};
    return gpui::publish_deferred(app, index, {}, PayloadType, capture, &capture.value, &deliver, &dispose);
}
macro gpui::Deferred? schedule(gpui::App* app, PayloadType value, Callback callback)
{
    $assert !$defined(PayloadType.dispose) : "Disposable deferred captures require explicit adopt or typed operations";
    return adopt(app, &value, callback);
}

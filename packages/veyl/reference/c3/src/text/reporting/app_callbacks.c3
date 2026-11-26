// Generation-aware App.on_missing_glyphs callback replacement, GPUI app.rs,
// Zed Industries, Apache-2.0. Explicit capture adopt/clone replaces closures.
module gpui::missing_glyphs <PayloadType>;
import gpui @public, gpui::missing_glyph_capture, text @public;
alias CaptureView=missing_glyph_capture::View{PayloadType};
alias Callback=fn void?(CaptureView capture,gpui::MissingGlyphReportView report,gpui::App* app);
struct Capture @private
{ PayloadType value; Callback callback; gpui::Subscription token; gpui::MissingGlyphBridge* bridge; }
fn void drop_capture(void* state) @private
{ Capture* capture=state; $if $defined(PayloadType.dispose): capture.value.dispose(); $endif mem::free(capture); }
fn void? prepare_cancel(void* state,gpui::App* app) @private
{
    Capture* capture=state; gpui::MissingGlyphBridge* bridge=capture.bridge;
    if (!bridge.finished && gpui::same_missing_registration(bridge.current,capture.token))
    { text::text_system_ok(bridge.system)!; text::missing_reporting_reset_preflight(bridge.system)!; }
}
fn void cancelled(void* state,gpui::App* app) @private
{
    Capture* capture=state; gpui::MissingGlyphBridge* bridge=capture.bridge;
    if (!gpui::same_missing_registration(bridge.current,capture.token)) return;
    if (!bridge.finished) bridge.system.disable_missing_glyph_reporting()!!;
    bridge.current={};
}
fn void? deliver(void* state,gpui::App* app) @private
{
    Capture* capture=state; gpui::MissingGlyphBridge* bridge=capture.bridge;
    gpui::MissingGlyphReportView report={{app,app.identity,bridge.identity,bridge.delivery_generation},capture.token};
    capture.callback({report},report,app)!;
}
fn gpui::Subscription? adopt(gpui::App* app,PayloadType* payload,Callback callback)
{
    gpui::observer_capture_source(app,payload)!;
    if (!callback) return gpui::INVALID_CALLBACK~;
    gpui::MissingGlyphBridge* bridge=gpui::missing_bridge(app)!;
    if (bridge.finished) return gpui::TEXT_SERVICE_CLOSED~;
    (void)gpui::observer_room(app,false)!;
    gpui::prepare_missing_worker(bridge)!;
    Capture* capture=mem::new(Capture); defer catch mem::free(capture);
    capture.value=*payload; capture.callback=callback; capture.bridge=bridge;
    gpui::Subscription result=gpui::subscribe(app,{},{},capture,&deliver,&drop_capture,false)!;
    capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];
    slot.kind=gpui::EffectKind.MISSING_GLYPH; slot.payload=&capture.value; slot.value_type=PayloadType;
    slot.cancel_prepare=&prepare_cancel; slot.cancel_notify=&cancelled;
    gpui::Subscription old=bridge.current; bridge.current=result;
    bridge.system.enable_missing_glyph_reporting()!!;
    old.cancel()!!;
    *payload={}; return result;
}
macro gpui::Subscription? on_missing_glyphs(gpui::App* app,PayloadType payload,Callback callback)
{
    $assert !$defined(PayloadType.dispose):"Disposable missing-glyph capture requires adopt or clone";
    return adopt(app,&payload,callback);
}
macro gpui::Subscription? clone(gpui::App* app,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone):"Missing-glyph capture requires explicit clone";
    PayloadType copy=payload.clone()!; bool admitted=false;
    $if $defined(PayloadType.dispose): defer if (!admitted) copy.dispose(); $endif
    gpui::Subscription result=adopt(app,&copy,callback)!; admitted=true; return result;
}

// Ephemeral checked views over one foreground missing-glyph callback.
module gpui;
import text @public;
struct MissingGlyphReportToken { App* app; ulong app_identity,binding,generation; }
struct MissingGlyphReportView { MissingGlyphReportToken token; Subscription handler; }
fn MissingGlyphBridge*? missing_report_bridge(MissingGlyphReportView view) @private
{
    MissingGlyphBridge* bridge=missing_bridge(view.token.app)!;
    if (view.token.app_identity!=bridge.app_identity || view.token.binding!=bridge.identity ||
        view.token.generation!=bridge.delivery_generation || !bridge.running ||
        !same_missing_registration(view.handler,bridge.delivering)) return STALE_CONTEXT~;
    return bridge;
}
fn ObserverSlot*? missing_report_slot(MissingGlyphReportView view) @private
{
    MissingGlyphBridge* bridge=missing_report_bridge(view)!;
    if (!view.handler.slot || view.handler.slot>LIMIT) return STALE_CONTEXT~;
    ObserverSlot* slot=&bridge.app.observers[view.handler.slot-1];
    if (slot.generation!=view.handler.generation || !slot.running || !slot.state || slot.kind!=EffectKind.MISSING_GLYPH) return STALE_CONTEXT~;
    return slot;
}
fn uint? MissingGlyphReportView.count(self) => missing_report_bridge(self)!.count;
fn text::MissingGlyph? MissingGlyphReportView.get(self,uint index)
{ MissingGlyphBridge* bridge=missing_report_bridge(self)!; if (index>=bridge.count) return text::INVALID_TEXT~; return bridge.batch[index]; }
fn uint? MissingGlyphReportView.copy(self,text::MissingGlyph[] output)
{
    MissingGlyphBridge* bridge=missing_report_bridge(self)!;
    if (output.len<bridge.count) return text::TEXT_FULL~;
    foreach (i,value : bridge.batch[:bridge.count]) output[i]=value;
    return bridge.count;
}

module gpui::missing_glyph_capture <PayloadType>;
import gpui @public;
struct View { gpui::MissingGlyphReportView report; }
fn PayloadType*? access(View view) @private
{
    gpui::ObserverSlot* slot=gpui::missing_report_slot(view.report)!;
    if (!slot.payload || slot.value_type!=PayloadType) return gpui::STALE_CONTEXT~;
    return slot.payload;
}
macro PayloadType? View.read(self)
{ $assert !$defined(PayloadType.dispose):"Disposable missing-glyph capture requires explicit clone_owned"; return *access(self)!; }
macro PayloadType? View.clone_owned(self)
{ $assert $defined(PayloadType.clone):"Missing-glyph capture requires explicit clone"; return access(self)!.clone(); }
macro void? View.set(self,PayloadType value)
{
    $assert !$defined(PayloadType.dispose):"Disposable missing-glyph capture requires explicit owned operations";
    PayloadType* payload=access(self)!;
    if (self.report.token.app.global_mutating) return gpui::GLOBAL_BUSY~;
    *payload=value;
}
fn gpui::App*? View.app(self) { (void)access(self)!; return self.report.token.app; }

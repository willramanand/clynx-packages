module ui::windows;
import input::bindings,input::keystroke,ui;
struct KeystrokeInfo {input::keystroke::Keystroke keystroke;InputPreference preference;ui::Action action;}
// Explicit caller output; contexts occupy~35KiB. Do not return this by value.
struct KeystrokeSnapshot {KeystrokeInfo info;input::bindings::ScopePath contexts;}

module gpui::keystroke_values;
import gpui @public,ui::windows,input::bindings;
struct View {gpui::KeyReportToken token;gpui::ScopeToken scope;gpui::Subscription observer;}
fn gpui::KeyReportPacket*? access(View value) @private
{
    gpui::ScopeRecord* scope=gpui::validate_scope(value.scope,true)!;
    if(value.scope.app!=value.token.app)return gpui::WRONG_APP~;
    gpui::ObserverSlot* slot=gpui::subscription_slot(value.observer)!;
    if(value.observer.app!=value.scope.app || slot.kind!=gpui::EffectKind.KEYSTROKE || !slot.running || !slot.target.equals(scope.entity))return gpui::STALE_CONTEXT~;
    return gpui::key_report_packet(value.token);
}
fn windows::KeystrokeInfo? View.info(self)=>access(self)!.value.info;
fn void? View.contexts(self,input::bindings::ScopePath* output)
{gpui::KeyReportPacket* packet=access(self)!;if(!output)return gpui::STALE_EVENT~;*output=packet.value.contexts;}
fn void? View.snapshot(self,windows::KeystrokeSnapshot* output)
{gpui::KeyReportPacket* packet=access(self)!;if(!output)return gpui::STALE_EVENT~;*output=packet.value;}

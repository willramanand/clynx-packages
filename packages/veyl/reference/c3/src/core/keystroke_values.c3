module ui::windows;
import input::bindings,input::keystroke,ui;
struct KeystrokeInfo {input::keystroke::Keystroke keystroke;InputPreference preference;ui::Action action;bool typed;typeid concrete;}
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
fn gpui::ActionOwner? View.clone_action(self)
{gpui::KeyReportPacket* packet=access(self)!;if(!packet.value.info.typed)return gpui::ACTION_TYPE_MISMATCH~;return packet.action.clone();}
macro void? View.@with_action(self;@body(gpui::ActionView action))
{gpui::KeyReportPacket* packet=access(self)!;if(!packet.value.info.typed)return gpui::ACTION_TYPE_MISMATCH~;gpui::@with_action(packet.action;gpui::ActionView action){@body(action);}!;}

// App callbacks carry no entity scope. Their own running subscription and report
// token authorize access, including self-cancellation until callback exit.
struct AppView {gpui::KeyReportToken token;gpui::Subscription observer;}
fn gpui::ObserverSlot*? app_slot(AppView value) @private
{
    gpui::ObserverSlot* slot=gpui::subscription_slot(value.observer)!;
    if(value.observer.app!=value.token.app || slot.kind!=gpui::EffectKind.KEYSTROKE || !slot.running || !slot.state || slot.target.store || slot.subject.store)return gpui::STALE_CONTEXT~;
    (void)gpui::key_report_packet(value.token)!;return slot;
}
fn windows::KeystrokeInfo? AppView.info(self)
{(void)app_slot(self)!;return gpui::key_report_packet(self.token)!.value.info;}
fn void? AppView.contexts(self,input::bindings::ScopePath* output)
{(void)app_slot(self)!;if(!output)return gpui::STALE_EVENT~;*output=gpui::key_report_packet(self.token)!.value.contexts;}
fn void? AppView.snapshot(self,windows::KeystrokeSnapshot* output)
{(void)app_slot(self)!;if(!output)return gpui::STALE_EVENT~;*output=gpui::key_report_packet(self.token)!.value;}
fn gpui::ActionOwner? AppView.clone_action(self)
{(void)app_slot(self)!;gpui::KeyReportPacket* packet=gpui::key_report_packet(self.token)!;if(!packet.value.info.typed)return gpui::ACTION_TYPE_MISMATCH~;return packet.action.clone();}
macro void? AppView.@with_action(self;@body(gpui::ActionView action))
{(void)app_slot(self)!;gpui::KeyReportPacket* packet=gpui::key_report_packet(self.token)!;if(!packet.value.info.typed)return gpui::ACTION_TYPE_MISMATCH~;gpui::@with_action(packet.action;gpui::ActionView action){@body(action);}!;}

module gpui::app_keystroke_capture <PayloadType>;
import gpui @public,gpui::keystroke_values @public;
struct View {keystroke_values::AppView report;}
fn PayloadType*? access(View value) @private
{
    gpui::ObserverSlot* slot=keystroke_values::app_slot(value.report)!;
    if(!slot.payload || slot.value_type!=PayloadType)return gpui::STALE_CONTEXT~;return slot.payload;
}
macro PayloadType? View.read(self)
{$assert !$defined(PayloadType.dispose):"Disposable App keystroke capture requires clone_owned";return *access(self)!;}
macro PayloadType? View.clone_owned(self)
{$assert $defined(PayloadType.clone):"App keystroke capture requires explicit clone";return access(self)!.clone();}
macro void? View.set(self,PayloadType value)
{$assert !$defined(PayloadType.dispose):"Disposable App keystroke capture requires owned admission";PayloadType* payload=access(self)!;if(self.report.token.app.global_mutating)return gpui::GLOBAL_BUSY~;*payload=value;}
fn gpui::App*? View.app(self){(void)access(self)!;return self.report.token.app;}

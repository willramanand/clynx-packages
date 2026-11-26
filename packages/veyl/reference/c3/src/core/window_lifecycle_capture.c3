module gpui::lifecycle_values <PayloadType>;
import gpui @public;
struct View {gpui::Subscription token;gpui::ScopeToken scope;}
fn PayloadType*? access(View value) @private
{
    gpui::ScopeRecord* scope=gpui::validate_scope(value.scope,true)!;
    gpui::ObserverSlot* slot=gpui::subscription_slot(value.token)!;
    if(value.token.app!=value.scope.app)return gpui::WRONG_APP~;
    gpui::EntityId expected=slot.target.store ? slot.target : slot.subject;
    if(!slot.running || !slot.state || !slot.payload || slot.value_type!=PayloadType || !scope.entity.equals(expected))return gpui::STALE_CONTEXT~;
    return slot.payload;
}
macro PayloadType? View.read(self)
{$assert !$defined(PayloadType.dispose) : "Disposable lifecycle capture requires clone_owned";return *access(self)!;}
macro PayloadType? View.clone_owned(self)
{$assert $defined(PayloadType.clone) : "Lifecycle capture cloning requires explicit clone";return access(self)!.clone();}
macro void? View.set(self,PayloadType value)
{
    $assert !$defined(PayloadType.dispose) : "Disposable lifecycle capture requires owned admission";
    PayloadType* target=access(self)!;if(self.scope.app.global_mutating)return gpui::GLOBAL_BUSY~;*target=value;
}
fn gpui::App*? View.app(self){(void)access(self)!;return self.scope.app;}

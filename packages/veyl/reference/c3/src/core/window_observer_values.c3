// Scoped typed capture views. No assignment-retain or implicit destructor.
module gpui::window_observer_values <PayloadType>;
import gpui @public;
struct View { gpui::Subscription token;gpui::ScopeToken scope; }
fn PayloadType*? access(View value) @private
{ return gpui::window_observer_payload(value.token,value.scope,PayloadType); }
macro PayloadType? View.read(self)
{
    $assert !$defined(PayloadType.dispose) : "Disposable window observer capture requires clone_owned or typed operations";
    return *access(self)!;
}
macro PayloadType? View.clone_owned(self)
{
    $assert $defined(PayloadType.clone) : "Window observer capture clone requires explicit clone";
    return access(self)!.clone();
}
macro void? View.set(self,PayloadType value)
{
    $assert !$defined(PayloadType.dispose) : "Disposable window observer capture requires owned admission";
    gpui::App* app=self.scope.app;
    PayloadType* payload=access(self)!;
    if(app.global_mutating)return gpui::GLOBAL_BUSY~;
    *payload=value;
}
fn gpui::App*? View.app(self){(void)access(self)!;return self.scope.app;}

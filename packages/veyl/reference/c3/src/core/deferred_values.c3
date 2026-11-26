module gpui::deferred_values <PayloadType>;
import gpui @public;
struct View { gpui::Deferred token; }
fn PayloadType*? access(View view) @private => gpui::deferred_payload(view.token, PayloadType)!;
macro PayloadType? View.read(self)
{
    $assert !$defined(PayloadType.dispose) : "Disposable deferred captures require explicit clone_owned or typed operations";
    return *access(self)!;
}
macro PayloadType? View.clone_owned(self)
{
    $assert $defined(PayloadType.clone) : "Deferred capture cloning requires an explicit clone method";
    return access(self)!.clone();
}

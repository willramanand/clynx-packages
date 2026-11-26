module platform::application::callback_values <PayloadType>;
import platform::application @public;
alias app=module platform::application;
struct View { app::CallbackScope scope; }
fn PayloadType*? access(View view) @private => app::callback_payload(view.scope,PayloadType)!;
macro PayloadType? View.read(self)
{
    $assert !$defined(PayloadType.dispose) : "Owned callback captures need clone_owned or typed operations";
    return *access(self)!;
}
macro PayloadType? View.clone_owned(self)
{
    $assert $defined(PayloadType.clone) : "Owned callback capture cloning requires explicit clone";
    return access(self)!.clone();
}

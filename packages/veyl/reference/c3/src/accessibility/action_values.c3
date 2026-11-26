module accessibility::action_values <PayloadType>;
import accessibility @public;
struct View { accessibility::ActionScope scope; }
fn PayloadType*? access(View view) @private => accessibility::action_payload(view.scope,PayloadType)!;
macro PayloadType? View.read(self)
{
    $assert !$defined(PayloadType.dispose) : "Owned accessibility captures need explicit clone_owned or typed operations";
    return *access(self)!;
}
macro PayloadType? View.clone_owned(self)
{
    $assert $defined(PayloadType.clone) : "Owned accessibility capture cloning requires explicit clone";
    return access(self)!.clone();
}

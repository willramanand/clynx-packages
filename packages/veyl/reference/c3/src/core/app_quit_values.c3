module gpui::app_quit_values <PayloadType>;
import gpui @public;
struct View { gpui::QuitContext context; }
fn PayloadType*? access(View self) @private => gpui::quit_payload(self.context,PayloadType);
macro PayloadType? View.read(self)
{
    $assert !$defined(PayloadType.dispose):"Disposable quit capture requires explicit clone_owned";
    return *access(self)!;
}
macro PayloadType? View.clone_owned(self)
{
    $assert $defined(PayloadType.clone):"Quit capture cloning requires an explicit clone";
    return access(self)!.clone();
}
fn PayloadType? View.take(&self)
{ PayloadType* payload=access(*self)!;PayloadType result=*payload;*payload={};return result; }

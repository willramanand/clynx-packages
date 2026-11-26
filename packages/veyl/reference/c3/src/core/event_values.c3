module gpui::event_values <EventType>;
import gpui @public;
struct View { gpui::EventToken token; }
fn EventType*? access(View view) @private => gpui::event_scope(view.token, EventType)!.payload;
macro EventType? View.read(self)
{
    $assert !$defined(EventType.dispose) : "Disposable events require explicit clone_owned or typed event operations";
    return *access(self)!;
}
macro EventType? View.clone_owned(self)
{
    $assert $defined(EventType.clone) : "Event resource cloning requires an explicit clone method";
    return access(self)!.clone();
}

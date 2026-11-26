module accessibility::action_handlers <PayloadType>;
import accessibility @public, accessibility::action_values, gpui;
alias View=action_values::View{PayloadType};
alias Callback=fn void?(View capture,accessibility::Store* store,accessibility::ActionRequest request);
struct Capture @private { PayloadType value; Callback callback; }
fn void dispose(void* state) @private
{
    Capture* capture=state;
    $if $defined(PayloadType.dispose): capture.value.dispose(); $endif
    mem::free(capture);
}
fn void? deliver(void* state,accessibility::Store* store,accessibility::ActionScope scope,accessibility::ActionRequest request) @private
{ Capture* capture=state; capture.callback({scope},store,request)!; }
fn void? adopt(accessibility::Frame frame,accessibility::NodeId id,accessibility::Action action,PayloadType* source,Callback callback)
{
    if (!callback) { accessibility::Draft* draft=accessibility::frame_state(frame)!; return accessibility::poison(draft,gpui::INVALID_CALLBACK)~; }
    (void)accessibility::admit_action(frame,id,action,source)!;
    Capture* capture=mem::new(Capture); defer catch mem::free(capture);
    capture.value=*source; capture.callback=callback;
    accessibility::publish_action(frame,id,action,capture,&capture.value,PayloadType,&deliver,&dispose)!;
    *source={};
}
macro void? listen(accessibility::Frame frame,accessibility::NodeId id,accessibility::Action action,PayloadType value,Callback callback)
{
    $assert !$defined(PayloadType.dispose) : "Disposable accessibility captures require explicit adopt";
    adopt(frame,id,action,&value,callback)!;
}

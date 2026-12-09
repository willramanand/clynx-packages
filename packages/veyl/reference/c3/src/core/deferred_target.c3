module gpui::deferred <TargetType, PayloadType>;
import gpui @public, gpui::entity @public, gpui::deferred_values, ownership;
alias Target = entity::Entity{TargetType};
alias WeakTarget = entity::WeakEntity{TargetType};
alias Context = entity::Context{TargetType};
alias View = deferred_values::View{PayloadType};
alias Callback = fn void?(View capture, Context context);
struct Capture { PayloadType value; WeakTarget target; Callback callback; }
fn void dispose(void* state) @private
{
    Capture* capture = state;
    $if $defined(PayloadType.dispose): capture.value.dispose(); $endif
    mem::free(capture);
}
fn bool? deliver(void* state, gpui::App* app, gpui::Deferred token) @private
{
    Capture* capture = state;
    Target target;
    Target? upgraded = capture.target.upgrade();
    if (catch err = upgraded)
    {
        if (err == ownership::STALE_HANDLE || err == gpui::ENTITY_CANCELLED)
        {
            gpui::cancel_deferred(app, token.slot - 1); return false;
        }
        return err~;
    }
    else { target = upgraded; }
    defer target.release()!!;
    Context context = entity::begin{TargetType}(target, app, true)!;
    defer entity::finish{TargetType}(&context)!!;
    capture.callback({token}, context)!; return true;
}
fn gpui::Deferred? adopt(gpui::App* app, Target target, PayloadType* source, Callback callback)
{
    if (!callback) return gpui::INVALID_CALLBACK~;
    gpui::EntityId id = target.id(app)!;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    uint index = gpui::deferred_room(app, source)!;
    WeakTarget weak = target.downgrade()!;
    Capture* capture = mem::new(Capture); capture.value = *source; capture.target = weak; capture.callback = callback; *source = {};
    return gpui::publish_deferred(app, index, id, PayloadType, capture, &capture.value, &deliver, &dispose);
}
macro gpui::Deferred? schedule(gpui::App* app, Target target, PayloadType value, Callback callback)
{
    $assert !$defined(PayloadType.dispose) : "Disposable deferred captures require explicit adopt or typed operations";
    return adopt(app, target, &value, callback);
}
fn gpui::Deferred? adopt_timed(gpui::App* app, Target target, ulong value, bool relative, PayloadType* source, Callback callback) @private
{
    if (!callback) return gpui::INVALID_CALLBACK~;
    gpui::EntityId id = target.id(app)!;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    gpui::TimerAdmission admission = gpui::admit_timer(app, source, value, relative)!;
    WeakTarget weak = target.downgrade()!;
    Capture* capture = mem::new(Capture); capture.value = *source; capture.target = weak; capture.callback = callback; *source = {};
    return gpui::publish_deferred(app, admission.index, id, PayloadType, capture, &capture.value, &deliver, &dispose,
        true, admission.time.deadline, admission.time.now);
}
fn gpui::Deferred? adopt_at(gpui::App* app, Target target, ulong deadline_ms, PayloadType* source, Callback callback) => adopt_timed(app, target, deadline_ms, false, source, callback);
fn gpui::Deferred? adopt_after(gpui::App* app, Target target, ulong delay_ms, PayloadType* source, Callback callback) => adopt_timed(app, target, delay_ms, true, source, callback);
macro gpui::Deferred? at(gpui::App* app, Target target, ulong deadline_ms, PayloadType value, Callback callback)
{
    $assert !$defined(PayloadType.dispose) : "Disposable deferred captures require explicit adopt or typed operations";
    return adopt_at(app, target, deadline_ms, &value, callback);
}
macro gpui::Deferred? after(gpui::App* app, Target target, ulong delay_ms, PayloadType value, Callback callback)
{
    $assert !$defined(PayloadType.dispose) : "Disposable deferred captures require explicit adopt or typed operations";
    return adopt_after(app, target, delay_ms, &value, callback);
}

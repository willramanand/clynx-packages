// Typed weak target delivery for coalesced global type changes.
module gpui::global_observation <GlobalType, TargetType>;
import gpui @public, gpui::entity @public;
alias Target = entity::Entity{TargetType};
alias WeakTarget = entity::WeakEntity{TargetType};
alias Context = entity::Context{TargetType};
alias Callback = fn void?(Context context);
struct Capture { WeakTarget target; Callback callback; }
fn void dispose(void* state) @private { mem::free(state); }
fn void? deliver(void* state, gpui::App* app) @private
{
    Capture* capture = state;
    Target target = capture.target.upgrade()!; defer target.release()!!;
    Context context = entity::begin{TargetType}(target, app, true)!;
    defer entity::finish{TargetType}(&context)!!;
    capture.callback(context)!;
}
fn gpui::Subscription? observe(gpui::App* app, Target target, Callback callback)
{
    if (!callback) return gpui::INVALID_CALLBACK~;
    gpui::EntityId id = target.id(app)!;
    Capture* capture = mem::new(Capture); defer catch mem::free(capture);
    capture.target = target.downgrade()!; capture.callback = callback;
    gpui::Subscription result = gpui::subscribe(app, {}, id, capture, &deliver, &dispose)!;
    gpui::ObserverSlot* slot = &app.observers[result.slot - 1];
    slot.kind = gpui::EffectKind.GLOBAL; slot.global_type = GlobalType;
    return result;
}

// Original typed weak subscription adaptation; pinned GPUI context/app sources.
module gpui::event_subscription <SourceType, EventType, TargetType>;
import gpui @public, gpui::entity @public, gpui::event_values;
alias Source = entity::Entity{SourceType};
alias Target = entity::Entity{TargetType};
alias WeakSource = entity::WeakEntity{SourceType};
alias WeakTarget = entity::WeakEntity{TargetType};
alias Context = entity::Context{TargetType};
alias View = event_values::View{EventType};
alias Callback = fn void?(WeakSource source, View event, Context context);
struct Capture { WeakSource source; WeakTarget target; Callback callback; }
fn void drop_capture(void* payload) @private { mem::free(payload); }
fn void? deliver(void* payload, gpui::App* app, gpui::EventToken token) @private
{
    Capture* capture = payload;
    Source source = capture.source.upgrade()!; defer source.release()!!;
    Target target = capture.target.upgrade()!; defer target.release()!!;
    Context context = entity::begin{TargetType}(target, app, true)!;
    defer entity::finish{TargetType}(&context)!!;
    capture.callback(capture.source, {token}, context)!;
}
fn gpui::Subscription? subscribe(gpui::App* app, Source source, Target target, Callback callback)
{
    if (!callback) return gpui::INVALID_CALLBACK~;
    gpui::EntityId subject_id = source.id(app)!;
    gpui::EntityId target_id = target.id(app)!;
    if (app.global_mutating) return gpui::GLOBAL_BUSY~;
    Capture* capture = mem::new(Capture); defer catch mem::free(capture);
    capture.source = source.downgrade()!; capture.target = target.downgrade()!; capture.callback = callback;
    gpui::Subscription result = gpui::subscribe(app, subject_id, target_id, capture, null, &drop_capture)!;
    gpui::ObserverSlot* slot = &app.observers[result.slot - 1];
    slot.kind = gpui::EffectKind.EVENT; slot.event_type = EventType;
    slot.event_deliver = &deliver; slot.after_event = app.event_serial;
    return result;
}

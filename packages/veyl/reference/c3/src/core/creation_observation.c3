// Typed observe_new callback over the shared bounded Subscription registry.
module gpui::creation_observation <Type>;
import gpui @public, gpui::entity @public, gpui::creation @public;
alias Callback = fn void?(entity::Context{Type} model, creation::Context created);
struct Capture @private { Callback callback; }
fn void drop_capture(void* payload) @private { mem::free(payload); }
fn void? deliver(void* payload, gpui::App* app, void* owner_payload, void* window_scope) @private
{
    Capture* capture = payload;
    entity::CreatedOwner{Type}* owner = owner_payload;
    owner.entity.@update(app; entity::Context{Type} model)
    {
        creation::Context created = {{model.scope, window_scope}};
        capture.callback(model, created)!;
    }!;
}
fn gpui::Subscription? observe_new(gpui::App* app, Callback callback)
{
    gpui::validate_app(app)!;
    if (app.global_mutating) return gpui::GLOBAL_BUSY~;
    if (!callback) return gpui::INVALID_CALLBACK~;
    Capture* capture = mem::new(Capture); defer catch mem::free(capture);
    capture.callback = callback;
    gpui::Subscription result = gpui::subscribe(app, {}, {}, capture, null, &drop_capture,false)!;
    gpui::ObserverSlot* slot = &app.observers[result.slot - 1];
    slot.kind = gpui::EffectKind.CREATED; slot.creation_type = Type; slot.creation_deliver = &deliver;
    return result;
}

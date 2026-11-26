// Context::emit behavior with explicit C3 value/adopt ownership.
module gpui::emission <SourceType, EventType>;
import gpui @public, gpui::entity @public;
alias Context = entity::Context{SourceType};
fn void drop_payload(void* payload) @private
{
    EventType* value = payload;
    $if $defined(EventType.dispose): value.dispose(); $endif
    mem::free(payload);
}
macro void? emit(Context context, EventType value)
{
    $assert !$defined(EventType.dispose) : "Disposable events require explicit adopt or typed event operations";
    gpui::EntityId id = entity::scoped_data{SourceType}(context, true)!.id;
    gpui::event_room(context.scope.app)!;
    EventType* payload = mem::new(EventType); *payload = value;
    gpui::queue_event(context.scope.app, id, EventType, payload, &drop_payload);
}
fn void? adopt(Context context, EventType* source)
{
    gpui::EntityId id = entity::scoped_data{SourceType}(context, true)!.id;
    if (!source) return gpui::INVALID_EFFECT~;
    gpui::event_room(context.scope.app, source)!;
    EventType* payload = mem::new(EventType); *payload = *source; *source = {};
    gpui::queue_event(context.scope.app, id, EventType, payload, &drop_payload);
}

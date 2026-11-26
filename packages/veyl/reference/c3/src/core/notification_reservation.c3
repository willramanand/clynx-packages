// Original bounded notification admission for the C3 scoped GpuiBorrow adaptation.
// A held slot is charged to both queues, but preserves notification exit order.
module gpui;

fn bool? borrow_notification_room(App* app, EntityId entity) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    if (app.pending_count > LIMIT) return CAPACITY~;
    foreach (queued : app.pending[:app.pending_count]) if (queued.equals(entity)) return false;
    if (app.reserved_notifications >= LIMIT - app.pending_count) return CAPACITY~;
    effect_room(app)!;
    return true;
}

fn void hold_borrow_notification(ScopeToken token, bool fresh) @private
{
    ScopeRecord* scope = validate_scope(token, true)!!;
    scope.notifying_borrow = true;
    scope.notification_reserved = fresh;
    if (fresh) token.app.reserved_notifications++;
}

// All admission has already succeeded, and the active scope prevents draining
// either queue. Other producers cannot spend a held slot. No allocation or body
// callback occurs between releasing this hold and publishing its notification.
fn void publish_borrow_notification(ScopeToken token) @private
{
    ScopeRecord* scope = validate_scope(token, true)!!;
    if (scope.notification_reserved)
    {
        token.app.reserved_notifications--;
        scope.notification_reserved = false;
    }
    App* app = token.app;
    bool queued = false;
    foreach (entity : app.pending[:app.pending_count])
    {
        if (entity.equals(scope.entity)) { queued = true; break; }
    }
    if (!queued)
    {
        uint index = app.pending_count++;
        app.pending[index] = scope.entity;
        // The reservation, rather than a second fallible admission, owns both
        // array slots. Every competing producer counts the remaining holds.
        app.effects[app.effect_count++] = {EffectKind.ENTITY, index};
    }
    app.dirty = true;
    invalidate_dependencies(app, ChangeKind.ENTITY, scope.entity);
    scope.notifying_borrow = false;
}

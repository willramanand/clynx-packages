// Explicit value registration for final entity disposal. No retained entity,
// callback or destructor hook in public values. App must outlive its tokens.
module gpui;
struct ReleaseSlot { EntityId owner; ulong generation, at_ms; bool active, released; }
struct ReleaseWatch { App* app; ulong app_identity, generation; uint slot; }
struct ReleaseStatus { EntityId owner; ulong at_ms; bool released; }
fn ReleaseWatch? watch_release(App* app, EntityId owner) @private
{
    validate_app(app)!;
    if (!owner.store || !owner.registry || !owner.generation || !owner.slot) return STALE_WATCH~;
    foreach (index, &slot : app.release_watches)
    {
        if (slot.active || slot.generation == ulong::max) continue;
        slot.generation++; slot.owner = owner; slot.released = false; slot.at_ms = 0; slot.active = true;
        return {app, app.identity, slot.generation, (uint)index + 1};
    }
    return CAPACITY~;
}
fn ReleaseSlot*? release_slot(ReleaseWatch watch) @private
{
    validate_app(watch.app)!;
    if (watch.app_identity != watch.app.identity || !watch.slot || watch.slot > LIMIT) return STALE_WATCH~;
    ReleaseSlot* slot = &watch.app.release_watches[watch.slot - 1];
    if (!slot.active || slot.generation != watch.generation) return STALE_WATCH~;
    return slot;
}
fn ReleaseStatus? ReleaseWatch.status(self)
{
    ReleaseSlot* slot = release_slot(self)!;
    return {slot.owner, slot.at_ms, slot.released};
}
fn void? ReleaseWatch.cancel(&self)
{
    if (!self.app) return;
    validate_app(self.app)!;
    if (self.app_identity == self.app.identity && self.slot && self.slot <= LIMIT)
    {
        ReleaseSlot* slot = &self.app.release_watches[self.slot - 1];
        if (slot.generation == self.generation) slot.active = false;
    }
    *self = {};
}
fn void record_release(App* app, EntityId owner) @private
{
    bool sampled = false; ulong now = 0;
    foreach (&slot : app.release_watches)
    {
        if (!slot.active || slot.released || !slot.owner.equals(owner)) continue;
        if (!sampled) { now = app.now()!!; sampled = true; }
        slot.at_ms = now; slot.released = true;
    }
}

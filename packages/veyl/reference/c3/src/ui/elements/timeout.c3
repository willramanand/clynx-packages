// Explicit C3 owner-lifetime adaptation of pinned Window pending timeout pause.
// A copied release watch never owns the entity or stores a pointer to its value.
module ui::elements;
import input::bindings, gpui @public;
fn void clear_timeout_owner(State* state) @private
{
    state.pause_watch.cancel()!!; state.pause_owner = {};
}
fn bool? refresh_paused_resolver(State* state, bindings::Resolver* resolver, ulong now) @private
{
    if (!state.pause_watch.app || !resolver.paused) return false;
    gpui::ReleaseStatus released = state.pause_watch.status()!;
    if (!released.owner.equals(state.pause_owner)) return gpui::STALE_WATCH~;
    if (!released.released) return false;
    if (now < released.at_ms) return bindings::INVALID_CLOCK~;
    // Start at actual disposal time, so a late query does not grant more time.
    return resolver.resume_timeout(released.at_ms);
}
fn void? reconcile_timeout_owner(State* state, ulong now) @private
{
    if (!state.pause_watch.app) return;
    bindings::Resolver* stage = mem::new(bindings::Resolver); defer mem::free(stage); *stage = state.chords.resolver;
    if (refresh_paused_resolver(state, stage, now)!)
    {
        gpui::PendingInputPlan plan=gpui::prepare_pending_change(state.pending_input_source,&state.chords.resolver,stage,now)!;
        defer gpui::cancel_pending_plan(&plan);
        state.chords.resolver=*stage;gpui::publish_pending_change(&plan);
    }
    if (!state.chords.resolver.paused) clear_timeout_owner(state);
}
fn bool? set_timeout_owner(Tree* tree, gpui::EntityId owner, bool paused, ulong now) @private
{
    State* state = chord_tree(tree, now)!;
    bindings::Resolver* stage = mem::new(bindings::Resolver); defer mem::free(stage); *stage = state.chords.resolver;
    (void)refresh_paused_resolver(state, stage, now)!;
    if (!paused && (!stage.paused || !state.pause_owner.equals(owner))) return false;
    bool changed;
    if (paused) { changed = stage.pause_timeout(now)!; }
    else { changed = stage.resume_timeout(now)!; }
    if (!changed) return false;
    gpui::PendingInputPlan plan=gpui::prepare_pending_change(state.pending_input_source,&state.chords.resolver,stage,now)!;
    defer gpui::cancel_pending_plan(&plan);
    gpui::ReleaseWatch watch;
    if (paused) watch = gpui::watch_release(tree.app, owner)!;
    defer catch if(watch.app)watch.cancel()!!;
    tree.app.invalidate()!;
    state.chords.resolver = *stage;
    if (paused) { clear_timeout_owner(state); state.pause_watch = watch; state.pause_owner = owner; }
    else { clear_timeout_owner(state); }
    gpui::publish_pending_change(&plan);
    return true;
}

module ui::elements::timeout <OwnerType>;
import ui::elements @public;
import gpui::entity;
// App's injected clock and the explicit now values must share a monotonic
// millisecond time base. Entity.id checks the live lease, provenance and thread.
fn bool? set_paused(elements::Tree* tree, entity::Entity{OwnerType} owner, bool paused, ulong now)
{
    (void)elements::validate_tree(tree)!;
    gpui::EntityId id = owner.id(tree.app)!;
    return elements::set_timeout_owner(tree, id, paused, now);
}

// Original C3 adaptation of pinned GPUI app.rs/global.rs typed app globals.
// Private erased storage, explicit checked scopes and service cleanup; no Rust
// implementation text copied. Reference identities: docs/port-map.md.
module gpui;
excuse { MISSING_GLOBAL, STALE_GLOBAL, GLOBAL_BUSY, INVALID_GLOBAL }
struct GlobalSlot
{
    typeid value_type;
    void* payload;
    DropFn drop;
    ulong generation, revision, order;
    uint readers;
    bool writing;
}
struct GlobalScope { uint global_slot; ulong generation, global_generation; bool active, writing; }
struct GlobalToken { App* app; ulong app_identity, generation; uint slot; }
fn uint? global_index(App* app, typeid value_type) @private
{
    validate_app(app)!;
    foreach (index, slot : app.globals) { if (slot.payload && slot.value_type == value_type) return (uint)index; }
    return MISSING_GLOBAL~;
}
fn void? global_queue_room(App* app, typeid value_type) @private
{
    if (app.pending_globals_count > LIMIT) return CAPACITY~;
    foreach (queued : app.pending_globals[:app.pending_globals_count]) { if (queued == value_type) return; }
    if (app.pending_globals_count == LIMIT) return CAPACITY~;
    effect_room(app)!;
}
fn void enqueue_global(App* app, typeid value_type) @private
{
    global_queue_room(app, value_type)!!;
    foreach (queued : app.pending_globals[:app.pending_globals_count])
    {
        if (queued == value_type) { app.dirty = true; invalidate_dependencies(app,ChangeKind.GLOBAL,{},value_type); return; }
    }
    uint index = app.pending_globals_count++; app.pending_globals[index] = value_type;
    append_effect(app, EffectKind.GLOBAL, index);
    invalidate_dependencies(app,ChangeKind.GLOBAL,{},value_type);
}
fn uint? prepare_global(App* app, typeid value_type, void* source = null) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    uint index = LIMIT;
    if (try found = global_index(app, value_type))
    {
        index = found; GlobalSlot* slot = &app.globals[index];
        if (slot.readers || slot.writing) return BORROW_CONFLICT~;
        if (source && source == slot.payload) return INVALID_GLOBAL~;
        if (slot.revision == ulong::max || slot.generation == ulong::max) return GENERATION_EXHAUSTED~;
    }
    else
    {
        bool exhausted = false;
        for (uint i = 0; i < LIMIT; i++)
        {
            if (app.globals[i].payload) continue;
            if (app.globals[i].generation == ulong::max) { exhausted = true; continue; }
            index = i; break;
        }
        if (index == LIMIT) return exhausted ? GENERATION_EXHAUSTED~ : CAPACITY~;
    }
    if (app.global_order == ulong::max) return GENERATION_EXHAUSTED~;
    global_queue_room(app, value_type)!;
    return index;
}
fn void publish_global(App* app, uint index, typeid value_type, void* payload, DropFn drop) @private
{
    GlobalSlot* slot = &app.globals[index]; void* old = slot.payload; DropFn old_drop = slot.drop;
    ulong revision = old ? slot.revision + 1 : 1;
    slot.generation++; slot.revision = revision; slot.order = ++app.global_order;
    slot.value_type = value_type; slot.payload = payload; slot.drop = drop;
    enqueue_global(app, value_type);
    bool previous = app.global_mutating; app.global_mutating = true; defer app.global_mutating = previous;
    if (old) old_drop(old);
}
fn void*? take_global(App* app, typeid value_type) @private
{
    uint index = global_index(app, value_type)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    GlobalSlot* slot = &app.globals[index];
    if (slot.readers || slot.writing) return BORROW_CONFLICT~;
    global_queue_room(app, value_type)!;
    void* result = slot.payload;
    slot.payload = null; slot.drop = null; slot.revision = 0; slot.order = 0;
    enqueue_global(app, value_type); return result;
}
fn bool? erase_global(App* app, typeid value_type) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    if (catch missing = global_index(app, value_type)) return false;
    uint index = global_index(app, value_type)!!;
    DropFn drop = app.globals[index].drop;
    void* payload = take_global(app, value_type)!;
    bool previous = app.global_mutating; app.global_mutating = true; defer app.global_mutating = previous;
    drop(payload); return true;
}
fn void? App.clear_globals(&self, bool notify = true)
{
    validate_app(self)!;
    if (self.global_mutating) return GLOBAL_BUSY~;
    typeid[LIMIT] pending = self.pending_globals; uint count = self.pending_globals_count;
    if (count > LIMIT) return CAPACITY~;
    foreach (slot : self.globals)
    {
        if (!slot.payload) continue;
        if (slot.readers || slot.writing) return BORROW_CONFLICT~;
        if (!notify) continue;
        bool present = false;
        foreach (queued : pending[:count]) { if (queued == slot.value_type) present = true; }
        if (present) continue;
        if (count == LIMIT) return CAPACITY~;
        pending[count++] = slot.value_type;
    }
    if (notify)
    {
        effect_room(self, count - self.pending_globals_count)!;
        for (uint i = self.pending_globals_count; i < count; i++) append_effect(self, EffectKind.GLOBAL, i);
        self.pending_globals = pending; self.pending_globals_count = count;
    }
    bool previous = self.global_mutating; self.global_mutating = true; defer self.global_mutating = previous;
    for (uint n = 0; n < LIMIT; n++)
    {
        uint latest = LIMIT; ulong order = 0;
        foreach (index, slot : self.globals)
        {
            if (slot.payload && slot.order > order) { latest = (uint)index; order = slot.order; }
        }
        if (latest == LIMIT) break;
        GlobalSlot* slot = &self.globals[latest]; void* payload = slot.payload; DropFn drop = slot.drop;
        slot.payload = null; slot.drop = null; slot.order = 0; slot.revision = 0;
        invalidate_dependencies(self,ChangeKind.GLOBAL,{},slot.value_type);
        drop(payload);
    }
    self.dirty = true;
}
fn GlobalToken? begin_global(App* app, typeid value_type, bool writing) @private
{
    validate_app(app)!;
    record_dependency(app,{},value_type)!;
    uint index = global_index(app, value_type)!;
    if (writing && app.global_mutating) return GLOBAL_BUSY~;
    GlobalSlot* global = &app.globals[index];
    if (global.writing || (writing && global.readers)) return BORROW_CONFLICT~;
    foreach (scope_index, &scope : app.global_scopes)
    {
        if (scope.active || scope.generation == ulong::max) continue;
        scope.generation++; scope.global_slot = index; scope.global_generation = global.generation;
        scope.active = true; scope.writing = writing; app.active_scopes++;
        if (writing) { global.writing = true; }
        else { global.readers++; }
        return {app, app.identity, scope.generation, (uint)scope_index + 1};
    }
    return CAPACITY~;
}
fn GlobalSlot*? global_scope(GlobalToken token, typeid value_type, bool writing = false) @private
{
    validate_app(token.app)!;
    if (token.app_identity != token.app.identity || !token.slot || token.slot > LIMIT) return STALE_GLOBAL~;
    GlobalScope* scope = &token.app.global_scopes[token.slot - 1];
    if (!scope.active || scope.generation != token.generation || scope.global_slot >= LIMIT) return STALE_GLOBAL~;
    GlobalSlot* global = &token.app.globals[scope.global_slot];
    if (!global.payload || global.generation != scope.global_generation || global.value_type != value_type) return STALE_GLOBAL~;
    if (writing && (!scope.writing || token.app.global_mutating)) return READ_ONLY~;
    return global;
}
fn void end_global(GlobalToken token, typeid value_type) @private
{
    GlobalSlot* global = global_scope(token, value_type)!!;
    GlobalScope* scope = &token.app.global_scopes[token.slot - 1];
    if (scope.writing) { global.writing = false; }
    else { global.readers--; }
    scope.active = false; token.app.active_scopes--;
}

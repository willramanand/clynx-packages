// Selected current_window_by_entity/window_update_stack behavior follows pinned
// GPUI app.rs (Zed Industries, Apache-2.0). Bounded checked C3 routing is original.
module gpui;
const CURRENT_WINDOW_LIMIT=256;
struct WindowRoute @private { void* owner; ulong app,registry,generation; uint slot; }
struct WindowRouteFrame @private { WindowRoute route; ulong serial; }
struct WindowRouteScope @private { App* app; ulong identity,serial; uint depth; }
struct CurrentWindowEntry @private { EntityId entity; WindowRoute route; ulong serial; bool live,held; }
struct CurrentWindowState @private
{
    CurrentWindowEntry[CURRENT_WINDOW_LIMIT] entries;
    WindowRouteFrame[LIMIT] stack; uint depth;
    ulong scope_serial,entry_serial;
}
struct WindowSeed @private { uint slot; ulong serial; WindowRoute route; }
struct WindowRouteBatchEntry @private { EntityId entity; uint slot,capture_index; ulong serial; }
struct WindowRouteBatch @private { WindowRoute route; WindowRouteBatchEntry[LIMIT] entries; uint count; }
fn bool same_window_route(WindowRoute a,WindowRoute b) @private
{ return a.owner==b.owner && a.app==b.app && a.registry==b.registry && a.generation==b.generation && a.slot==b.slot; }
fn void? require_window_route(bool valid) @private { if (!valid) return STALE_CONTEXT~; }
fn CurrentWindowState* current_window_state(App* app) @private
{ if (!app.current_windows) app.current_windows=mem::new(CurrentWindowState); return app.current_windows; }
fn uint current_window_index(CurrentWindowState* state,EntityId entity) @private
{
    foreach (i,entry : state.entries) if ((entry.live || entry.held) && entry.entity.equals(entity)) return (uint)i;
    return CURRENT_WINDOW_LIMIT;
}
fn uint empty_window_index(CurrentWindowState* state) @private
{
    foreach (i,entry : state.entries) if (!entry.live && !entry.held) return (uint)i;
    return CURRENT_WINDOW_LIMIT;
}
fn WindowRouteScope? push_window_route(App* app,WindowRoute route) @private
{
    validate_app(app)!;
    if (!route.owner || route.app!=app.identity || !route.registry || !route.generation || !route.slot) return WRONG_APP~;
    CurrentWindowState* state=current_window_state(app);
    if (state.depth>=LIMIT) return CAPACITY~;
    if (state.scope_serial==ulong::max) return GENERATION_EXHAUSTED~;
    state.stack[state.depth++]={route,++state.scope_serial};
    return {app,app.identity,state.scope_serial,state.depth};
}
fn void pop_window_route(WindowRouteScope scope) @private
{
    validate_app(scope.app)!!;
    CurrentWindowState* state=scope.app.current_windows;
    require_window_route(scope.identity==scope.app.identity && state && scope.depth && scope.depth<=LIMIT && state.depth==scope.depth && state.stack[scope.depth-1].serial==scope.serial)!!;
    state.stack[--state.depth]={};
}
fn WindowRoute active_window_route(App* app) @private
{
    CurrentWindowState* state=app.current_windows;
    if (!state || !state.depth) return {};
    require_window_route(state.depth<=LIMIT)!!;
    return state.stack[state.depth-1].route;
}
fn WindowRoute? lookup_current_window(App* app,EntityId entity) @private
{
    validate_app(app)!;
    if (!app.current_windows || !entity.store || !entity.registry || !entity.generation || !entity.slot) return {};
    uint index=current_window_index(app.current_windows,entity);
    if (index==CURRENT_WINDOW_LIMIT || !app.current_windows.entries[index].live) return {};
    return app.current_windows.entries[index].route;
}
// Admission reserves capacity before any caller-owned state or lease transfers.
fn WindowSeed? prepare_window_seed(App* app,EntityId entity={}) @private
{
    validate_app(app)!; WindowRoute route=active_window_route(app);
    if (!route.owner) return {};
    CurrentWindowState* state=app.current_windows;
    if (entity.store && current_window_index(state,entity)!=CURRENT_WINDOW_LIMIT) return {};
    uint index=empty_window_index(state);
    if (index==CURRENT_WINDOW_LIMIT) return CAPACITY~;
    if (state.entry_serial==ulong::max) return GENERATION_EXHAUSTED~;
    state.entries[index]={.entity=entity,.serial=++state.entry_serial,.held=true};
    return {index+1,state.entry_serial,route};
}
fn CurrentWindowEntry* checked_window_hold(App* app,uint slot,ulong serial) @private
{
    CurrentWindowState* state=app.current_windows;
    require_window_route(state && slot && slot<=CURRENT_WINDOW_LIMIT && state.entries[slot-1].held && state.entries[slot-1].serial==serial)!!;
    return &state.entries[slot-1];
}
fn void cancel_window_seed(App* app,WindowSeed* seed) @private
{
    if (!seed.slot) return;
    CurrentWindowEntry* entry=checked_window_hold(app,seed.slot,seed.serial); entry.held=false;
    if (!entry.live) *entry={}; *seed={};
}
fn void commit_window_seed(App* app,WindowSeed* seed,EntityId entity) @private
{
    // Synchronous READY/insertion seeding is a selected C3 timing adaptation;
    // it does not reproduce Rust's deferred EntityCreated effect processing.
    if (!seed.slot) return;
    CurrentWindowEntry* entry=checked_window_hold(app,seed.slot,seed.serial);
    entry.entity=entity; entry.route=seed.route; entry.live=true; entry.held=false; *seed={};
}
fn void retire_current_window_entity(App* app,EntityId entity) @private
{
    if (app.current_windows)
    {
        uint index=current_window_index(app.current_windows,entity);
        if (index<CURRENT_WINDOW_LIMIT)
        {
            CurrentWindowEntry* entry=&app.current_windows.entries[index]; entry.live=false; entry.route={};
            if (!entry.held) *entry={};
        }
    }
    if (app.capture.active) foreach (i,id : app.capture.reads.entities[:app.capture.reads.entity_count])
    { if (id.equals(entity)) app.capture.route_retired[i]=true; }
}
fn void retire_current_window_route(App* app,WindowRoute route) @private
{
    retire_creation_route(app,route);
    if (!app.current_windows) return;
    foreach (&entry : app.current_windows.entries) if (entry.live && same_window_route(entry.route,route))
    { entry.live=false; entry.route={}; if (!entry.held) *entry={}; }
}
fn WindowRouteBatch*? prepare_render_window_routes(App* app,WindowRoute route) @private
{
    validate_app(app)!;
    CurrentWindowState* state=current_window_state(app); uint needed,free;
    if (app.capture.reads.entity_count>LIMIT) return CAPACITY~;
    foreach (i,id : app.capture.reads.entities[:app.capture.reads.entity_count])
    { if (!app.capture.route_retired[i] && current_window_index(state,id)==CURRENT_WINDOW_LIMIT) needed++; }
    foreach (entry : state.entries) if (!entry.live && !entry.held) free++;
    if (needed>free) return CAPACITY~;
    if ((ulong)needed>ulong::max-state.entry_serial) return GENERATION_EXHAUSTED~;
    WindowRouteBatch* batch=mem::new(WindowRouteBatch); batch.route=route;
    foreach (i,id : app.capture.reads.entities[:app.capture.reads.entity_count])
    {
        if (app.capture.route_retired[i]) continue;
        uint index=current_window_index(state,id);
        if (index==CURRENT_WINDOW_LIMIT)
        { index=empty_window_index(state); state.entries[index]={.entity=id,.serial=++state.entry_serial}; }
        state.entries[index].held=true;
        batch.entries[batch.count++]={id,index+1,(uint)i,state.entries[index].serial};
    }
    return batch;
}
fn void discard_render_window_routes(App* app,WindowRouteBatch* batch) @private
{
    if (!batch) return;
    foreach (value : batch.entries[:batch.count])
    {
        CurrentWindowEntry* entry=checked_window_hold(app,value.slot,value.serial); entry.held=false;
        if (!entry.live) *entry={};
    }
    mem::free(batch);
}
fn void publish_render_window_routes(App* app,WindowRouteBatch* batch) @private
{
    foreach (value : batch.entries[:batch.count])
    {
        CurrentWindowEntry* entry=checked_window_hold(app,value.slot,value.serial);
        if (!app.capture.route_retired[value.capture_index])
        { entry.entity=value.entity; entry.route=batch.route; entry.live=true; }
    }
}

// ensure_window / with_window selected behavior, pinned GPUI app.rs:2328-2350.
// Zed Industries, Apache-2.0. Checked C3 registration scopes are original.
module gpui;
fn WindowSeed? prepare_observer_window_seed(App* app,EntityId entity,WindowRoute route) @private
{
    validate_app(app)!;
    if(!route.owner || route.app!=app.identity || !route.registry || !route.generation || !route.slot)return WRONG_APP~;
    CurrentWindowState* state=current_window_state(app);
    if(current_window_index(state,entity)!=CURRENT_WINDOW_LIMIT)return {};
    uint index=empty_window_index(state);if(index==CURRENT_WINDOW_LIMIT)return CAPACITY~;
    if(state.entry_serial==ulong::max)return GENERATION_EXHAUSTED~;
    state.entries[index]={.entity=entity,.serial=++state.entry_serial,.held=true};
    return {index+1,state.entry_serial,route};
}

module accessibility;
import gpui @public, ownership, platform;
ulong next_store_identity=1;
fn State*? store_state(Store* store) @private
{
    if (!store || !store.anchor || store.closed || !store.state) return CLOSED~;
    if (store.anchor!=store) return MOVED~;
    gpui::validate_app(store.app)!;
    if (store.app_identity!=store.app.identity) return gpui::WRONG_APP~;
    if (store.state.dropping) return BUSY~;
    return store.state;
}
fn void? Store.init(&self,gpui::App* app,bool force_disabled=false)
{
    if (self.anchor) return gpui::ALREADY_INITIALIZED~;
    gpui::validate_app(app)!;
    if (next_store_identity==ulong::max || app.live_resources==uint::max) return GENERATION_EXHAUSTED~;
    State* state=mem::new(State); state.forced_disabled=force_disabled; state.incarnation=1;
    *self={self,app,app.identity,next_store_identity++,state,false}; app.live_resources++;
}
fn bool active(State* state) @private => !state.forced_disabled && state.requested;
fn StoreStatus? Store.status(&self)
{
    State* state=store_state(self)!;
    return {!state.forced_disabled,state.requested,active(state),state.draft!=null,state.needs_initial,state.revision};
}
fn bool? Store.request_active(&self,bool requested)
{
    State* state=store_state(self)!; state.requested=requested;
    if (requested) state.needs_initial=true;
    // Pinned Window::new handles both activation/deactivation by refreshing
    // the window, even without input. Consecutive activation needs a full tree.
    if (!state.forced_disabled) self.app.invalidate()!;
    return active(state);
}
fn void drop_listeners(Listeners* listeners) @private
{
    if (!listeners) return;
    for (uint i=listeners.count;i>0;i--)
    {
        Listener old=listeners.items[i-1]; listeners.items[i-1]={};
        if (old.capture) old.drop(old.capture);
    }
    mem::free(listeners);
}
fn void dispose_draft(State* state) @private
{
    Draft* draft=state.draft; if (!draft) return;
    state.draft=null; state.dropping=true;
    drop_listeners(draft.listeners); if (draft.snapshot) mem::free(draft.snapshot);
    mem::free(draft); state.dropping=false;
}
fn void? Store.close(&self)
{
    State* state=store_state(self)!;
    if (state.delivering || state.draft) return BUSY~;
    state.dropping=true; drop_listeners(state.listeners);
    if (state.current) mem::free(state.current);
    self.app.live_resources--; mem::free(state); self.state=null; self.closed=true;
}
fn void Store.dispose(&self) { if (self.anchor && !self.closed) self.close()!!; }
fn Draft*? frame_state(Frame frame,bool allow_failed=false,bool allow_prepared=false) @private
{
    State* state=store_state(frame.store)!;
    if (frame.identity!=frame.store.identity || !frame.serial || !state.draft || state.draft.serial!=frame.serial) return STALE_FRAME~;
    if (!allow_failed && state.draft.error) return state.draft.error~;
    if(state.draft.prepared && !allow_prepared)return BUSY~;
    return state.draft;
}
fn fault poison(Draft* draft,fault error) @private
{ if (!draft.error) draft.error=error; return error; }
fn void? Frame.abort(&self)
{ (void)frame_state(*self,true,true)!; dispose_draft(self.store.state); *self={}; }
fn void Frame.dispose(&self) { if (self.store) self.abort()!!; }
fn bool? Frame.active(self) => frame_state(self)!.active;
fn bool NodeStamp.same_node(self,NodeStamp other) => self.tree && self.incarnation && self.tree==other.tree && self.id==other.id && self.incarnation==other.incarnation;
// Deterministic C3 key composition. These are not Rust DefaultHasher outputs.
// Collisions are rejected as duplicate IDs at frame admission, never merged.
fn NodeId derive_id(NodeId parent,ulong key,ulong domain) @private
{
    ulong hash=14695981039346656037;
    ulong[3] words={(ulong)parent,key,domain};
    foreach (word : words) for (uint i=0;i<8;i++) { hash^=(word>>(i*8))&255; hash=hash*1099511628211; }
    return (NodeId)(hash ? hash : 1);
}
fn NodeId child_id(NodeId parent,ulong key) => derive_id(parent,key,0x5245414c);
fn NodeId synthetic_id(NodeId parent,ulong key) => derive_id(parent,key,0x53594e54);

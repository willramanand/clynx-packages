module gpui;
import ownership, ownership::lease @public;
fn void? focus_app(App* app,ulong identity) @private
{ validate_app(app)!; if (app.identity!=identity) return WRONG_APP~; }
fn FocusResource*? focus_resource(FocusHandle handle) @private
{
    if (!handle.app) return ownership::STALE_HANDLE~;
    focus_app(handle.app,handle.app_identity)!;
    if (!handle.app.focus_state || handle.token.registry!=&handle.app.focus_state.leases) return ownership::STALE_HANDLE~;
    return lease::access{FocusResource}(handle.token)!;
}
// Non-acquiring check for UI reconciliation; never consumes a lease slot.
fn bool focus_weak_alive(WeakFocusHandle weak) @private
{
    if (!weak.app || !weak.app.anchor || weak.app.anchor!=weak.app || weak.app.closed || weak.app.identity!=weak.app_identity || !weak.app.focus_state) return false;
    FocusWeak token=weak.token; FocusLeases* registry=&weak.app.focus_state.leases;
    if (token.registry!=registry || registry.anchor!=registry || token.registry_identity!=registry.identity || !token.slot || token.slot>64) return false;
    return registry.slots[token.slot-1].alive && registry.slots[token.slot-1].generation==token.generation;
}
fn bool same_focus_weak(WeakFocusHandle a,WeakFocusHandle b) @private => a.app==b.app && a.app_identity==b.app_identity && a.token.registry==b.token.registry && a.token.registry_identity==b.token.registry_identity && a.token.slot==b.token.slot && a.token.generation==b.token.generation;
fn FocusHandle? App.focus_handle(&self)
{
    validate_app(self)!;
    if (self.focus_state)
    {
        bool object_room=false; bool lease_room=false;
        foreach (slot : self.focus_state.leases.slots)
        {
            if (slot.alive) continue;
            if (slot.generation==ulong::max) return ownership::GENERATION_EXHAUSTED~;
            object_room=true; break;
        }
        if (!object_room) return ownership::CAPACITY~;
        foreach (entry : self.focus_state.leases.leases)
        { if (!entry.alive && entry.generation!=ulong::max) { lease_room=true; break; } }
        if (!lease_room) return ownership::CAPACITY~;
    }
    attach_resource(self)!;
    defer catch detach_resource(self);
    bool fresh=!self.focus_state;
    if (fresh) self.focus_state=mem::new(FocusState);
    defer catch { if (fresh) { mem::free(self.focus_state); self.focus_state=null; } }
    FocusResource resource={self,{}};
    FocusOwner owner=self.focus_state.leases.new(resource)!;
    return {self,self.identity,owner};
}
fn FocusHandle? FocusHandle.clone(self)
{ (void)focus_resource(self)!; return {self.app,self.app_identity,self.token.clone()!}; }
fn FocusHandle FocusHandle.take(&self) { FocusHandle value=*self; *self={}; return value; }
fn void? FocusHandle.release(&self) { (void)focus_resource(*self)!; self.token.release()!; *self={}; }
fn void FocusHandle.dispose(&self) { if (self.app) self.release()!!; }
fn WeakFocusHandle? FocusHandle.downgrade(self)
{ (void)focus_resource(self)!; return {self.app,self.app_identity,self.token.downgrade()!}; }
fn FocusHandle? WeakFocusHandle.upgrade(self)
{
    if (!self.app) return ownership::STALE_HANDLE~;
    focus_app(self.app,self.app_identity)!;
    if (!self.app.focus_state || self.token.registry!=&self.app.focus_state.leases) return ownership::STALE_HANDLE~;
    return {self.app,self.app_identity,self.token.upgrade()!};
}
// Zed f0d896f2c18a543335eb155f729d36b624695591 window.rs, Apache-2.0:
// WeakFocusHandle equality compares identity without upgrade.
// C3 also checks the address-stable parent/registry header and token shape. An
// issued retired generation remains an identity while that header lives; it
// grants no resource access. Distinct live Apps have distinct copied identities.
fn FocusId? WeakFocusHandle.id(self)
{
    if (!self.app) return ownership::STALE_HANDLE~;
    focus_app(self.app,self.app_identity)!;
    if (!self.app.focus_state) return ownership::STALE_HANDLE~;
    FocusLeases* registry=&self.app.focus_state.leases;
    FocusWeak token=self.token;
    if (token.registry!=registry || registry.anchor!=registry || !registry.identity ||
        token.registry_identity!=registry.identity || !token.slot || token.slot>64 ||
        !token.generation || token.generation>registry.slots[token.slot-1].generation) return ownership::STALE_HANDLE~;
    return {self.app_identity,token.registry_identity,token.generation,token.slot};
}
fn bool? WeakFocusHandle.equals(self,WeakFocusHandle other)
{ FocusId a=self.id()!; FocusId b=other.id()!; return a.equals(b); }
fn FocusId? FocusHandle.id(self)
{ WeakFocusHandle weak=self.downgrade()!; return {weak.app_identity,weak.token.registry_identity,weak.token.generation,weak.token.slot}; }
fn FocusInfo? FocusHandle.info(self) => focus_resource(self)!.info;
fn void? FocusHandle.set_tab_index(self,int index)
{ FocusResource* data=focus_resource(self)!; data.info.tab_index=index; self.app.invalidate()!; }
fn void? FocusHandle.set_tab_stop(self,bool enabled)
{ FocusResource* data=focus_resource(self)!; data.info.tab_stop=enabled; self.app.invalidate()!; }

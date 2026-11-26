// Selected GPUI FocusHandle/WeakFocusHandle contracts: Zed Industries,
// Apache-2.0. Original main-thread C3 leases; no implicit retain or Arc claim.
module gpui;
import ownership::lease @public;
struct FocusId { ulong app,registry,generation; uint slot; }
fn bool FocusId.equals(self,FocusId other) => self.app==other.app && self.registry==other.registry && self.generation==other.generation && self.slot==other.slot;
struct FocusInfo { int tab_index; bool tab_stop; }
struct FocusResource @private { App* app; FocusInfo info; }
fn void FocusResource.dispose(&self) { if (self.app) { self.app.invalidate()!!; detach_resource(self.app); } *self={}; }
alias FocusLeases=lease::Registry{FocusResource};
alias FocusOwner=lease::Owner{FocusResource};
alias FocusWeak=lease::Weak{FocusResource};
struct FocusState @private { FocusLeases leases; }
struct FocusHandle { App* app; ulong app_identity; FocusOwner token; }
struct WeakFocusHandle { App* app; ulong app_identity; FocusWeak token; }

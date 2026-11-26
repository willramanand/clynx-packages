// GPUI ListState scroll/readiness callbacks, Zed Industries Apache-2.0,
// f0d896f2c18a543335eb155f729d36b624695591, elements/list.rs542/650/907.
// Explicit C3 leases, scoped capture adoption and checked weak targets.
module ui::list::callbacks;
import gpui,ownership::lease @public,ui::elements @public;
excuse { REGISTRY_CLOSED, HANDLER_BUSY, INVALID_HANDLER, STALE_CALLBACK_SCOPE }
enum Kind @private { SCROLL, READINESS }
// The pinned implementation reports the captured PRE-scroll visible range and
// TOTAL item count, despite its public field comments. Preserve that behavior.
struct ScrollEvent {uint first,end,count;bool is_scrolled,is_following_tail;}
struct Scope @private {Registry* registry;ulong serial;}
alias DeliverFn @private=fn bool?(void* capture,gpui::App* app,Scope scope,ScrollEvent event,uint index);
alias DropFn @private=fn void(void* capture);
struct Data @private {Registry* registry;void* capture;void* payload;typeid value_type;DeliverFn deliver;DropFn drop;Kind kind;}
struct Resource @private {Data* data;}
alias Leases=lease::Registry{Resource};alias Owner=lease::Owner{Resource};alias WeakOwner=lease::Weak{Resource};
struct Registry {Registry* anchor;gpui::App* app;ulong app_identity,serial;Leases leases;Data* running;uint cleanup;bool closed;}
struct Handler @private {Registry* registry;Owner token;}
struct WeakHandler @private {Registry* registry;WeakOwner token;}
struct ScrollHandler {Handler value;}
struct ReadinessHandler {Handler value;}
struct WeakScrollHandler {WeakHandler value;}
struct WeakReadinessHandler {WeakHandler value;}

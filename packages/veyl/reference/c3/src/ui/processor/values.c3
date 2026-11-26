// Context::processor, Zed Industries Apache-2.0,
// f0d896f2c18a543335eb155f729d36b624695591 app/context.rs:254-263.
// Explicit C3 strong target/capture ownership; ordinary Event/Result value
// passing does not synthesize retains, ownership transfers or copy hooks.
module ui::processor <TargetType,PayloadType,EventType,ResultType>;
import gpui @public,gpui::entity @public,ui::windows @public,ownership::lease @public;
alias entity=module gpui::entity;alias windows=module ui::windows;
excuse { REGISTRY_CLOSED, PROCESSOR_BUSY, STALE_PROCESSOR_SCOPE }
struct Scope @private {Registry* registry;ulong serial;}
struct View {Scope scope;}
alias Callback=fn ResultType?(View capture,entity::Context{TargetType} target,EventType event,windows::Context window);
struct Data @private {Registry* registry;entity::Entity{TargetType} target;PayloadType value;Callback callback;}
struct Resource @private {Data* data;}
alias Leases=lease::Registry{Resource};alias Owner=lease::Owner{Resource};alias WeakOwner=lease::Weak{Resource};
// Address-stable, main-thread registry. Nested invocation/adoption is BUSY
// across this entire registry, including distinct processors. This bounded C3
// limitation is stricter than the pinned callable; independent registries can
// be used for independent callbacks. Existing entity/window guards still apply.
struct Registry {Registry* anchor;gpui::App* app;ulong app_identity,serial;Leases leases;Data* running;uint cleanup;bool closed;}
struct Processor {Registry* registry;Owner token;}
struct WeakProcessor {Registry* registry;WeakOwner token;}

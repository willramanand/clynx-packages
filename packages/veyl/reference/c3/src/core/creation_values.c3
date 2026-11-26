// Queued EntityCreated behavior adapted from pinned GPUI app.rs/subscription.rs.
// Zed Industries, Apache-2.0, f0d896f2c18a543335eb155f729d36b624695591.
// The bounded queue, checked C3 scopes and explicit flush/discard are original.
module gpui;
enum CreationPhase @private { EMPTY, HELD, QUEUED }
alias CreationCheck @private = fn bool?(void* owner, App* app, EntityId entity);
alias CreationDeliver @private = fn void?(void* observer, App* app, void* owner, void* window_scope);
alias CreationInvoke @private = fn void?(void* delivery, void* window_scope);
alias CreationBridge @private = fn void?(App* app, WindowRoute route, void* delivery, CreationInvoke invoke);
struct CreatedPacket @private
{
    EntityId entity;
    void* owner;
    DropFn drop;
    CreationCheck check;
    WindowRoute route;
}
struct CreationSlot @private { CreatedPacket packet; ulong generation; CreationPhase phase; }
struct CreationState @private
{
    CreationSlot[LIMIT] slots;
    uint queued;
    CreatedPacket* inflight;
}
struct CreationAdmission @private { App* app; ulong identity, generation; uint slot; }
struct CreatedInvocation @private { ScopeToken model; void* window_scope; }

module gpui::creation;
import gpui @public;
// Copied expiring callback view. It owns neither the entity nor a window.
struct Context { gpui::CreatedInvocation invocation; }
fn gpui::App*? Context.app(self)
{
    (void)gpui::validate_scope(self.invocation.model, true)!;
    if (!self.invocation.model.app.flushing) return gpui::STALE_CONTEXT~;
    return self.invocation.model.app;
}
fn bool? Context.has_window(self)
{ (void)self.app()!; return self.invocation.window_scope != null; }

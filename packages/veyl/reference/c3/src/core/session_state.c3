// Job/poll-scoped access to worker-owned dedicated-session resources.
module gpui::session_state <LocalType>;
import gpui @public;
struct Context { gpui::BackgroundToken token; }
fn gpui::DedicatedState*? access(Context context, bool present = true) @private => gpui::session_local_scope(context.token, LocalType, present);
fn Context? current(gpui::BackgroundToken token)
{
    Context context = {token}; (void)access(context, false)!; return context;
}
macro LocalType? Context.read(self)
{
    $assert !$defined(LocalType.dispose) : "Disposable session local requires explicit clone_owned or typed operations";
    return *((LocalType*)access(self)!.setup.local);
}
macro void? Context.set(self, LocalType value)
{
    $assert !$defined(LocalType.dispose) : "Disposable session local requires explicit adopt or typed operations";
    self.adopt(&value)!;
}
macro LocalType? Context.clone_owned(self)
{
    $assert $defined(LocalType.clone) : "Session local cloning requires an explicit clone method";
    gpui::DedicatedState* session = access(self)!;
    gpui::background_mutation(gpui::background_scope(self.token)!)!;
    session.local_busy = true; defer session.local_busy = false;
    return ((LocalType*)session.setup.local).clone();
}
fn LocalType? Context.take(self) @nodiscard
{
    gpui::DedicatedState* session = access(self)!;
    gpui::background_mutation(gpui::background_scope(self.token)!)!;
    LocalType* state = session.setup.local; LocalType result = *state; *state = {}; session.local_present = false; return result;
}
fn void? Context.adopt(self, LocalType* source)
{
    gpui::DedicatedState* session = access(self, false)!;
    gpui::BackgroundJob* job = gpui::background_scope(self.token)!; gpui::background_mutation(job)!;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    if (source == session.setup.local || source == job.input || source == job.output) return gpui::TASK_ALIAS~;
    LocalType old = *((LocalType*)session.setup.local); bool present = session.local_present;
    *((LocalType*)session.setup.local) = *source; *source = {}; session.local_present = true;
    $if $defined(LocalType.dispose):
        if (present) { session.local_busy = true; defer session.local_busy = false; old.dispose(); }
    $endif
}

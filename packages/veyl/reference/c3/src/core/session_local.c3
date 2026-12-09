// Managed worker initialization. CPU seed ownership stays explicit and separate
// from resources constructed/disposed on the dedicated thread.
module gpui::session_local <SeedType, LocalType>;
import gpui @public;
struct Initializer { gpui::SessionInitToken token; }
alias InitFn = fn void?(Initializer context);
struct Capture @private { SeedType seed; LocalType local; InitFn initialize; }
fn gpui::DedicatedState*? access(Initializer context) @private => gpui::session_init_scope(context.token, SeedType, LocalType);
fn void drop_local(void* value) @private
{
    Capture* capture = value;
    $if $defined(LocalType.dispose): capture.local.dispose(); $endif
    capture.local = {};
}
fn void drop_capture(void* value) @private
{
    Capture* capture = value;
    $if $defined(SeedType.dispose): capture.seed.dispose(); $endif
    mem::free(capture);
}
fn void? initialize(void* value, gpui::SessionInitToken token) @private
{
    Capture* capture = value; capture.initialize({token})!;
}
fn gpui::Dedicated? adopt(gpui::App* app, SeedType* source, InitFn init)
{
    gpui::validate_app(app)!;
    if (app.global_mutating) return gpui::GLOBAL_BUSY~;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    if (!init) return gpui::INVALID_CALLBACK~;
    Capture* capture = mem::new(Capture); defer catch mem::free(capture);
    capture.seed = *source; capture.initialize = init;
    gpui::SessionSetup setup = {capture, &capture.local, SeedType, LocalType, &initialize, &drop_local, &drop_capture};
    gpui::Dedicated owner = gpui::open_dedicated_with(app, setup)!;
    *source = {}; return owner;
}
macro gpui::Dedicated? open(gpui::App* app, SeedType seed, InitFn init)
{
    $assert !$defined(SeedType.dispose) : "Disposable session seed requires explicit adopt";
    return adopt(app, &seed, init);
}
macro SeedType? Initializer.seed(self)
{
    $assert !$defined(SeedType.dispose) : "Disposable session seed requires explicit clone_seed or typed operations";
    Capture* capture = access(self)!.setup.capture; return capture.seed;
}
macro SeedType? Initializer.clone_seed(self)
{
    $assert $defined(SeedType.clone) : "Session seed cloning requires an explicit clone method";
    gpui::DedicatedState* session = access(self)!;
    if (session.local_busy) return gpui::BORROW_CONFLICT~;
    session.local_busy = true; defer session.local_busy = false;
    Capture* capture = session.setup.capture; return capture.seed.clone();
}
macro LocalType? Initializer.read(self)
{
    $assert !$defined(LocalType.dispose) : "Disposable session local requires explicit clone_owned or typed operations";
    gpui::DedicatedState* session = access(self)!;
    if (!session.local_present) return gpui::SESSION_LOCAL_UNINITIALIZED~;
    return *((LocalType*)session.setup.local);
}
macro void? Initializer.set(self, LocalType value)
{
    $assert !$defined(LocalType.dispose) : "Disposable session local requires explicit adopt or typed operations";
    self.adopt(&value)!;
}
fn void? Initializer.adopt(self, LocalType* source)
{
    gpui::DedicatedState* session = access(self)!;
    if (session.local_busy) return gpui::BORROW_CONFLICT~;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    Capture* capture = session.setup.capture;
    if (source == session.setup.local || source == (void*)&capture.seed) return gpui::TASK_ALIAS~;
    LocalType old = capture.local; bool present = session.local_present;
    capture.local = *source; *source = {}; session.local_present = true;
    $if $defined(LocalType.dispose):
        if (present) { session.local_busy = true; defer session.local_busy = false; old.dispose(); }
    $endif
}

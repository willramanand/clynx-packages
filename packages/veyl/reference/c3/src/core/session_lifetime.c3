// Worker-only managed session scopes, independent from app-owned task input.
module gpui;
import platform;
excuse { STALE_SESSION_INIT, SESSION_LOCAL_UNAVAILABLE, SESSION_LOCAL_TYPE, SESSION_LOCAL_UNINITIALIZED }
struct SessionInitToken { ulong app, engine, generation; uint slot, thread; }
alias SessionInitFn = fn void?(void* capture, SessionInitToken context);
struct SessionSetup @private
{
    void* capture;
    void* local;
    typeid seed_type, local_type;
    SessionInitFn initialize;
    DropFn drop_local, drop_capture;
}
tlocal DedicatedState* initializing_session @private;
fn DedicatedState*? session_init_scope(SessionInitToken token, typeid seed_type, typeid local_type) @private
{
    if (token.thread != platform::thread_id()) return WRONG_THREAD~;
    DedicatedState* session = initializing_session;
    if (!session || !session.initializing || token.app != session.engine.app_identity || token.engine != session.engine.identity ||
        token.generation != session.generation || token.slot != session.slot) return STALE_SESSION_INIT~;
    if (session.setup.seed_type != seed_type || session.setup.local_type != local_type) return SESSION_LOCAL_TYPE~;
    return session;
}
fn void? initialize_session_local(DedicatedState* session) @private
{
    if (!session.setup.initialize) return;
    session.initializing = true; initializing_session = session;
    defer { initializing_session = null; session.initializing = false; }
    SessionInitToken token = {session.engine.app_identity, session.engine.identity, session.generation, session.slot, session.worker};
    session.setup.initialize(session.setup.capture, token)!;
    if (!session.local_present) return SESSION_LOCAL_UNINITIALIZED~;
}
fn void dispose_session_local(DedicatedState* session) @private
{
    if (!session.local_present || !session.setup.drop_local) return;
    session.local_present = false; session.local_busy = true;
    session.setup.drop_local(session.setup.capture);
    session.local_busy = false;
}
fn DedicatedState*? session_local_scope(BackgroundToken token, typeid local_type, bool present = true) @private
{
    BackgroundJob* job = background_scope(token)!;
    DedicatedState* session = job.session;
    if (!session || !session.setup.local) return SESSION_LOCAL_UNAVAILABLE~;
    if (session.setup.local_type != local_type) return SESSION_LOCAL_TYPE~;
    if (present && !session.local_present) return SESSION_LOCAL_UNINITIALIZED~;
    return session;
}
fn void? background_mutation(BackgroundJob* job) @private
{
    if (job.input_busy || (job.session && job.session.local_busy)) return BORROW_CONFLICT~;
}

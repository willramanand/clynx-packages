module release_checks;
import gpui, gpui::entity, ownership, std::io, libc;
struct Value { uint number; }
alias Store = entity::Store{Value};
alias Item = entity::Entity{Value};
alias Context = entity::Context{Value};
ulong now;
fn ulong ticks() => now;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("RELEASE WATCH CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void run()
{
    gpui::App app; app.init(&ticks)!!; Store store; store.init(&app)!!;
    Item owner = store.new({7})!!;
    gpui::EntityId id = owner.id(&app)!!;
    gpui::ReleaseWatch watch = owner.watch_release(&app)!!;
    Item clone = owner.clone()!!;
    Item copied = owner;
    copied.release()!!;
    check(!watch.status()!!.released, "Independent cloned lease delays final release signal");
    now = 25; clone.release()!!;
    check(watch.status()!!.released && watch.status()!!.at_ms == 25 && watch.status()!!.owner.equals(id) && app.needs_work()!!,
        "Final disposal records exact owner/timestamp and invalidates app without retaining entity");
    Item replacement = store.new({9})!!;
    check(!replacement.id(&app)!!.equals(id) && watch.status()!!.owner.equals(id), "Object slot reuse cannot redirect release signal");
    watch.cancel()!!;
    owner = replacement;
    watch = owner.watch_release(&app)!!;
    owner.@read(&app; Context context)
    {
        owner.release()!!;
        check(!watch.status()!!.released && context.read()!!.number == 9, "Read scope pin retains value after visible owner release");
        now = 30;
    }!!;
    check(watch.status()!!.released && watch.status()!!.at_ms == 30, "Scope completion records the actual final pin disposal time");
    watch.cancel()!!;
    owner = store.new({10})!!;
    gpui::ReleaseWatch[gpui::LIMIT] watches;
    for (uint i = 0; i < gpui::LIMIT; i++) watches[i] = owner.watch_release(&app)!!;
    check(@fault_is(owner.watch_release(&app), gpui::CAPACITY), "Bounded release registration reports capacity atomically");
    gpui::ReleaseWatch old = watches[0]; watches[0].cancel()!!;
    gpui::ReleaseWatch fresh = owner.watch_release(&app)!!;
    check(@fault_is(old.status(), gpui::STALE_WATCH), "Copied canceled registration cannot observe a reused slot");
    old.cancel()!!;
    check(!fresh.status()!!.released, "Stale cancellation cannot retire reused registration");
    uint thread = app.thread; app.thread++;
    check(@fault_is(fresh.status(), gpui::WRONG_THREAD), "Watch access checks app thread in ordinary runtime branch");
    app.thread = thread;
    gpui::App other; other.init(&ticks)!!;
    check(@fault_is(owner.watch_release(&other), gpui::WRONG_APP), "Typed watch admission rejects foreign app before registration");
    other.close()!!;
    now = 99; owner.release()!!;
    check(fresh.status()!!.released && fresh.status()!!.at_ms == 99, "Fresh registration receives its own final-release event");
    for (uint i = 0; i < gpui::LIMIT; i++) watches[i].cancel()!!;
    store.close()!!; app.close()!!;
    check(@fault_is(fresh.status(), gpui::APP_CLOSED), "App close invalidates remaining inline weak registrations");
    gpui::App invalid;
    check(@fault_is(invalid.init(null), gpui::INVALID_CALLBACK) && !invalid.anchor, "Null clock rejects before app initialization");
    io::printn("Release watch checks passed: final clone/scope-pin disposal, copied timestamp/identity, object/registration reuse, capacity/cancel, foreign/thread/closed app and clock admission");
}

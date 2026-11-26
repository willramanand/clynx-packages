module global_mutating_checks;
import gpui @public, gpui::globals, std::io, libc;
struct Setting { uint number; }
gpui::App* tracked;
uint drops;
bool observed_busy;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("GLOBAL MUTATING CHECK FAILED: %s", message); libc::exit(1); }
}
fn void drop_setting(void* payload)
{
    drops++;
    observed_busy = tracked.global_mutating;
    mem::free(payload);
}
fn void nested_publish_restores_outer_scope()
{
    gpui::App app; app.init()!!; tracked = &app;
    uint index = gpui::prepare_global(&app, Setting)!!;
    Setting* first = mem::new(Setting); first.number = 1;
    gpui::publish_global(&app, index, Setting, first, &drop_setting);
    check(!app.global_mutating, "Unnested publication leaves the App idle");
    // An enclosing mutating scope (owned drop, cleanup callback) stays busy
    // after a nested publication replaces and drops the previous payload.
    index = gpui::prepare_global(&app, Setting)!!;
    app.global_mutating = true;
    Setting* second = mem::new(Setting); second.number = 2;
    gpui::publish_global(&app, index, Setting, second, &drop_setting);
    check(drops == 1 && observed_busy, "Nested publication drops the replaced payload while busy");
    check(app.global_mutating, "Nested publication restores the enclosing mutating scope");
    check(@catch(globals::set{Setting}(&app, {3})) == gpui::GLOBAL_BUSY, "Enclosing scope still rejects new publication");
    app.global_mutating = false;
    check(globals::erase{Setting}(&app)!! && drops == 2 && !app.global_mutating, "Erase restores the idle state");
    globals::set{Setting}(&app, {4})!!;
    app.clear_globals(false)!!;
    check(!globals::has{Setting}(&app)!! && !app.global_mutating, "Clear restores the idle state");
    (void)app.flush()!!;
    app.close()!!;
}
fn void run()
{
    nested_publish_restores_outer_scope();
    io::printn("Global mutating scope checks passed.");
}

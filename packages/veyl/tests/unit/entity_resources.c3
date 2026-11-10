module entity_resource_checks;
import gpui @public, gpui::entity @public, gpui::globals, ownership, std::io, libc;
struct Resource { uint id; bool owned; }
struct Value { uint number; }
struct Settings { uint number; }
alias Resources = entity::Store{Resource};
alias Item = entity::Entity{Resource};
alias Weak = entity::WeakEntity{Resource};
alias Context = entity::Context{Resource};
alias Values = entity::Store{Value};
alias ValueItem = entity::Entity{Value};
alias ValueContext = entity::Context{Value};
uint[8] strong;
uint drops, clones;
gpui::App* cleanup_app;
Values* creation_store;
Weak retiring;
bool final_drop;
excuse { INVALID_RESOURCE, EXPECTED_EXIT }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("ENTITY RESOURCE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn Resource make(uint id) { strong[id]++; return {id, true}; }
fn void Resource.dispose(&self)
{
    if (!self.owned) return;
    check(strong[self.id] > 0, "State owns exactly one explicit resource lease"); strong[self.id]--; self.owned = false; drops++;
    if (cleanup_app)
    {
        check(globals::get{Settings}(cleanup_app)!!.number == 42, "State cleanup can read surviving app dependency");
        check(@fault_is(cleanup_app.flush(), gpui::GLOBAL_BUSY) && @fault_is(cleanup_app.close(), gpui::GLOBAL_BUSY), "Owned state cleanup guards recursive app operations");
        Values fresh;
        check(@fault_is(fresh.init(cleanup_app), gpui::GLOBAL_BUSY) && @fault_is(creation_store.new({}), gpui::GLOBAL_BUSY),
            "Cleanup cannot create new stores or entity lifetimes");
        if (final_drop) check(@fault_is(retiring.upgrade(), ownership::STALE_HANDLE), "Weak identity retires before state disposal");
    }
}
fn Resource? Resource.clone(&self)
{
    if (!self.owned) return INVALID_RESOURCE~;
    clones++; return make(self.id);
}
fn uint id(Item item, gpui::App* app)
{
    Resource independent;
    item.@read(app; Context context) { independent = context.clone_owned()!!; }!!;
    uint result = independent.id; independent.dispose(); return result;
}
fn void? replace_then_fail(Item item, gpui::App* app, Resource* source)
{
    item.@update(app; Context context) { context.adopt(source)!; return EXPECTED_EXIT~; }!;
}
fn void lifecycle()
{
    strong = {}; drops = clones = 0;
    gpui::App app; app.init()!!; globals::set{Settings}(&app, {42})!!;
    Resources store; store.init(&app)!!; Values values; values.init(&app)!!;
    check(@fault_is(store.adopt(null), gpui::INVALID_ENTITY_STATE), "Null ownership source rejects before access");
    Resource source = make(1); Item item = store.adopt(&source)!!;
    check(!source.owned && strong[1] == 1 && !clones && !drops, "Store adoption clears source without implicit clone or disposal");
    Item copied = item; Item independent = item.clone()!!;
    check(!clones && strong[1] == 1, "Entity clone retains the entity lease rather than cloning its state");
    Weak weak = item.downgrade()!!; Context saved;
    item.@read(&app; Context context)
    {
        saved = context; Resource copy = context.clone_owned()!!;
        check(strong[1] == 2 && clones == 1, "Explicit scoped state clone owns an independent resource"); copy.dispose();
        Resource blocked = make(2);
        check(@fault_is(context.adopt(&blocked), gpui::READ_ONLY) && blocked.owned, "Read context preserves rejected replacement source"); blocked.dispose();
        check(@fault_is(context.take_state(), gpui::READ_ONLY), "Read context cannot transfer state");
    }!!;
    check(@fault_is(saved.clone_owned(), gpui::STALE_CONTEXT), "Copied resource context retires after scope");
    source = make(2); cleanup_app = &app; creation_store = &values;
    item.@update(&app; Context context) { context.adopt(&source)!!; }!!;
    cleanup_app = null;
    check(!source.owned && !strong[1] && strong[2] == 1 && id(item, &app) == 2, "Replacement publishes new ownership and disposes previous resource");
    source = make(3);
    check(@fault_is(replace_then_fail(item, &app, &source), EXPECTED_EXIT) && !source.owned && !strong[2] && id(item, &app) == 3 && !app.active_scopes,
        "Fault exit retains committed resource replacement and releases access guard");
    item.release()!!;
    check(@fault_is(copied.clone(), ownership::STALE_HANDLE) && strong[3] == 1, "Assignment aliases entity lease; independent clone keeps state alive");
    Resource transferred;
    independent.@update(&app; Context context) { transferred = context.take_state()!!; }!!;
    check(transferred.owned && strong[3] == 1, "Taking state transfers ownership without disposal");
    independent.@read(&app; Context context) { check(@fault_is(context.clone_owned(), INVALID_RESOURCE), "Explicitly emptied state follows resource's empty convention"); }!!;
    transferred.dispose(); source = make(4);
    independent.@update(&app; Context context)
    {
        ulong revision = context.revision()!!;
        check(@fault_is(context.adopt(null), gpui::INVALID_ENTITY_STATE) && context.revision()!! == revision,
            "Invalid replacement source cannot enqueue or advance revision");
        context.adopt(&source)!!;
        Resource* installed = &entity::scoped_data{Resource}(context)!!.value;
        check(@fault_is(context.adopt(installed), gpui::BORROW_CONFLICT) && installed.owned && installed.id == 4,
            "Adopting the installed payload itself rejects before notification or clear");
        check(@fault_is(store.adopt(installed), gpui::BORROW_CONFLICT), "Store cannot alias-adopt installed state into another entity");
    }!!;
    retiring = weak; cleanup_app = &app; final_drop = true;
    Resource scope_clone;
    independent.@read(&app; Context context)
    {
        independent.release()!!;
        check(strong[4] == 1, "Live scope pin prevents final state disposal");
        scope_clone = context.clone_owned()!!;
    }!!;
    cleanup_app = null; final_drop = false;
    check(strong[4] == 1 && scope_clone.owned, "Explicit clone outlives final entity scope independently");
    scope_clone.dispose();
    check(!app.live_entities && !app.active_scopes, "Final scope-pin release retires entity and access scopes");
    values.close()!!; store.close()!!; app.close()!!;
}
struct Node { Item child; }
fn void Node.dispose(&self) { if (self.child.store) self.child.release()!!; }
fn void nested_dependencies()
{
    strong = {}; drops = clones = 0;
    gpui::App app; app.init()!!; Resources store; store.init(&app)!!;
    entity::Store{Node} nodes; nodes.init(&app)!!;
    Resource source = make(1); Item child = store.adopt(&source)!!; Weak weak = child.downgrade()!!;
    Node state = {child.take()}; entity::Entity{Node} parent = nodes.adopt(&state)!!;
    parent.release()!!;
    check(!strong[1] && !app.live_entities && !app.global_mutating && @fault_is(weak.upgrade(), ownership::STALE_HANDLE),
        "Nested owned state release disposes dependencies and restores cleanup guard");
    nodes.close()!!; store.close()!!; app.close()!!;
}
fn void capacity()
{
    strong = {}; drops = clones = 0;
    gpui::App app; app.init()!!; Resources store; store.init(&app)!!;
    Item[gpui::LIMIT] items;
    foreach (&item : items) { Resource source = make(1); *item = store.adopt(&source)!!; }
    Resource blocked = make(2);
    uint live = app.live_entities;
    check(@fault_is(store.adopt(&blocked), ownership::CAPACITY) && blocked.owned && app.live_entities == live && strong[2] == 1,
        "Full entity storage preserves unadmitted source and live count");
    foreach (&item : items) item.release()!!;
    check(!strong[1], "Every adopted state disposes once after full-table release");
    blocked.dispose(); store.close()!!; app.close()!!;
}
fn void lease_admission()
{
    strong = {}; drops = clones = 0;
    gpui::App app; app.init()!!; Resources store; store.init(&app)!!;
    Resource source = make(1); Item first = store.adopt(&source)!!;
    Item[255] retained;
    foreach (&item : retained) *item = first.clone()!!;
    source = make(2); uint live = app.live_entities;
    check(@fault_is(store.adopt(&source), ownership::CAPACITY) && source.owned && app.live_entities == live && strong[2] == 1,
        "Lease-table failure rolls back a new storage slot without disposing caller-owned state");
    foreach (&item : retained) item.release()!!;
    Item second = store.adopt(&source)!!;
    check(!source.owned && app.live_entities == live + 1, "Rolled-back slot can be adopted after lease capacity returns");
    first.release()!!; second.release()!!;
    check(!strong[1] && !strong[2], "Lease-capacity recovery leaves no duplicate state ownership");
    store.close()!!; app.close()!!;
}
fn void notification_failures()
{
    strong = {}; drops = clones = 0;
    gpui::App app; app.init()!!; Resources store; store.init(&app)!!; Values values; values.init(&app)!!;
    Resource source = make(1); Item item = store.adopt(&source)!!;
    ValueItem[gpui::LIMIT] queued;
    foreach (&entry : queued)
    {
        *entry = values.new({})!!;
        entry.@update(&app; ValueContext context) { context.notify()!!; }!!;
    }
    source = make(2);
    item.@update(&app; Context context)
    {
        check(@fault_is(context.adopt(&source), gpui::CAPACITY) && source.owned && strong[1] == 1 && !context.revision()!!,
            "Notification capacity rejects replacement before state/source/revision publication");
        check(@fault_is(context.take_state(), gpui::CAPACITY) && strong[1] == 1, "Rejected take cannot detach owned state");
    }!!;
    (void)app.flush()!!;
    item.@update(&app; Context context)
    {
        entity::scoped_data{Resource}(context)!!.revision = ulong::max;
        check(@fault_is(context.adopt(&source), gpui::GENERATION_EXHAUSTED) && source.owned && !app.effect_count,
            "Revision exhaustion preserves source and effect queue");
        entity::scoped_data{Resource}(context)!!.revision = 0;
        context.adopt(&source)!!;
    }!!;
    check(!strong[1] && !source.owned && strong[2] == 1, "Replacement succeeds when notification room is available");
    item.release()!!; foreach (&entry : queued) entry.release()!!;
    values.close()!!; store.close()!!; app.close()!!;
}
fn void run()
{
    lifecycle(); nested_dependencies(); capacity(); lease_admission(); notification_failures();
    io::printn("Entity resource checks passed: explicit adopt/clone/replace/take, lease/scope-pin final disposal, alias and cleanup guards, fault persistence, full storage/notification and revision rollback");
}

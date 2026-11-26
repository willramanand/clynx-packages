// V172: shared facade delegates to the existing checked C3 engines.
module context_facade_checks;
import gpui @public, gpui::app_context @public, gpui::entity @public, gpui::globals @public;
import ui, ui::elements, ui::view, ui::views, ui::windows @public, ui::window @public, ownership, std::io, libc;
alias facade=module gpui::app_context;
alias entity=module gpui::entity;
alias globals=module gpui::globals;
alias windows=module ui::windows;
alias window=module ui::window;
alias view=module ui::view;
alias views=module ui::views;
alias el=module ui::elements;
struct Value { uint number; }
struct Setting { uint number; }
struct Owned { uint number; bool live; }
alias Store=entity::Store{Value};
alias Entity=entity::Entity{Value};
alias Context=entity::Context{Value};
alias Construction=entity::Construction{Value};
alias Reservation=entity::Reservation{Value};
alias GlobalContext=globals::Context{Setting};
alias OwnedStore=entity::Store{Owned};
alias OwnedEntity=entity::Entity{Owned};
alias OwnedConstruction=entity::Construction{Owned};
excuse { EXPECTED_FAULT }
uint evaluations, bodies, owned, drops;
uint target_evaluations;
fn void check(bool value,String message)
{
    if (!value) { io::eprintfn("APP CONTEXT V172 CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression,fault expected)
{
    if (catch err=#expression) return err==expected;
    return false;
}
fn gpui::App* counted(gpui::App* app) { evaluations++; return app; }
fn Context counted_context(Context context) { evaluations++; return context; }
fn GlobalContext counted_global(GlobalContext context) { evaluations++; return context; }
fn Construction counted_construction(Construction context) { evaluations++; return context; }
fn windows::Context counted_window(windows::Context context) { evaluations++; return context; }
fn windows::AnyWindowHandle counted_target(windows::AnyWindowHandle target) { target_evaluations++; return target; }
fn window::WindowHandle{Value} counted_typed_target(window::WindowHandle{Value} target) { target_evaluations++; return target; }
fn Owned make_owned(uint number) { owned++; return {number,true}; }
fn void Owned.dispose(&self)
{
    if (self.live) { check(owned>0,"Owned state has exactly one explicit owner"); owned--; drops++; }
    *self={};
}
fn void forwarding()
{
    gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    evaluations=0;
    Entity first=facade::new{Value}(counted(&app),&store,{1})!!;
    check(evaluations==1 && first.read(&app)!!.number==1,"App origin evaluates once and delegates value creation");
    Reservation reserved=facade::reserve_entity{Value}(&app,&store)!!;
    gpui::EntityId identity=reserved.id()!!;
    Entity second=facade::insert_entity{Value}(&app,&store,&reserved,{2})!!;
    check(!reserved.store && second.id(&app)!!.equals(identity),"Forwarded insertion consumes reservation and preserves identity");
    Context saved; GlobalContext saved_global;
    globals::set{Setting}(&app,{8})!!;
    facade::@read_entity{Value}(&app,first; Context origin)
    {
        saved=origin;
        Entity third=facade::new{Value}(counted_context(origin),&store,{3})!!;
        check(evaluations==2,"Checked model origin expression evaluates once");
        facade::@update_entity{Value}(origin,second; Context target)
        { target.set({target.read()!!.number+third.read(&app)!!.number})!!; }!!;
        facade::@read_entity{Value}(origin,second; Context target)
        {
            check(target.read()!!.number==5,"Shared read/update scopes use the original authoritative state");
            check(@fault_is(target.set({0}),gpui::READ_ONLY),"Forwarded reader cannot mutate target");
        }!!;
        check(@fault_is(facade::@update_entity{Value}(origin,first; Context nested) { bodies++; },gpui::BORROW_CONFLICT),
            "An origin reader cannot create a conflicting writer to itself");
        facade::@read_global{Setting}(origin; GlobalContext settings)
        { saved_global=settings; check(settings.read()!!.number==8,"Entity origin reads an unrelated typed global"); }!!;
        facade::@update_global{Setting}(origin; GlobalContext settings) { settings.set({9})!!; }!!;
        third.release()!!;
    }!!;
    check(second.read(&app)!!.number==5 && globals::get{Setting}(&app)!!.number==9 && !app.active_scopes,
        "Forwarding keeps state, notifications and scope cleanup");
    app.capture={.active=true,.recording=true};
    facade::@read_entity{Value}(&app,second; Context context) { (void)context.read()!!; }!!;
    facade::@read_global{Setting}(&app; GlobalContext context) { (void)context.read()!!; }!!;
    check(app.capture.reads.entity_count==1 && app.capture.reads.global_count==1 &&
        app.capture.reads.entities[0].equals(second.id(&app)!!),"Forwarded scopes preserve retained render dependency capture");
    app.capture={};
    uint live=app.live_entities; uint queued=app.effect_count; bodies=0;
    check(@fault_is(facade::new{Value}(saved,&store,{4}),gpui::STALE_CONTEXT) && app.live_entities==live && app.effect_count==queued,
        "Expired entity origin fails before creation");
    check(@fault_is(facade::@read_entity{Value}(saved_global,first; Context target) { bodies++; },gpui::STALE_GLOBAL) && !bodies,
        "Expired global origin fails before target callback");
    facade::@read_global{Setting}(&app; GlobalContext settings)
    {
        Entity third=facade::new{Value}(settings,&store,{6})!!;
        check(third.read(&app)!!.number==6,"A live global origin uses the same construction facade"); third.release()!!;
    }!!;
    uint thread=app.thread; app.thread++;
    check(@fault_is(facade::new{Value}(&app,&store,{4}),gpui::WRONG_THREAD),"App origins retain ordinary thread guards"); app.thread=thread;
    first.release()!!; second.release()!!; app.discard_created()!!; store.close()!!; app.close()!!;
    check(@fault_is(facade::reserve_entity{Value}(&app,&store),gpui::APP_CLOSED),"Closed App rejects before closed target Store");
}
fn void provenance()
{
    gpui::App first,second; first.init()!!; second.init()!!;
    Store a,b; a.init(&first)!!; b.init(&second)!!;
    Entity foreign=b.new({1})!!;
    Reservation reservation=b.reserve()!!; gpui::EntityId identity=reservation.id()!!;
    Value source={7}; uint effects=first.effect_count; bodies=0;
    check(@fault_is(facade::new{Value}(&first,&b,{2}),gpui::WRONG_APP) &&
        @fault_is(facade::reserve_entity{Value}(&first,&b),gpui::WRONG_APP),"Foreign Store construction/reservation rejects");
    check(@fault_is(facade::insert_entity{Value}(&first,&b,&reservation,{3}),gpui::WRONG_APP) &&
        @fault_is(facade::insert_adopt{Value}(&first,&b,&reservation,&source),gpui::WRONG_APP) && source.number==7 && reservation.id()!!.equals(identity),
        "Foreign insertion preserves source and reservation");
    check(@fault_is(facade::@read_entity{Value}(&first,foreign; Context context) { bodies++; },gpui::WRONG_APP) &&
        @fault_is(facade::@update_entity{Value}(&first,foreign; Context context) { bodies++; },gpui::WRONG_APP) && !bodies,
        "Foreign Entity cannot admit read/update callbacks");
    check(@fault_is(facade::@new{Value}(&first,&b,&source; Construction context) { bodies++; },gpui::WRONG_APP) &&
        source.number==7 && !bodies && first.effect_count==effects,"Foreign @new rejects before source/body/effect work");
    check(@fault_is(facade::@new{Value}(&first,&a,null; Construction context) { bodies++; },gpui::INVALID_ENTITY_STATE) && !first.live_entities && !bodies,
        "Null construction candidate rejects before reserving identity");
    reservation.cancel()!!; foreign.release()!!; a.close()!!; b.close()!!; first.close()!!; second.close()!!;
}
fn OwnedEntity? failed_new(gpui::App* app,OwnedStore* store,Owned* source,OwnedEntity* escaped,OwnedConstruction* saved)
{
    return facade::@new{Owned}(app,store,source; OwnedConstruction context)
    {
        *saved=context; *escaped=context.entity()!;
        source.number=9;
        return EXPECTED_FAULT~;
    };
}
fn void? early_new(gpui::App* app,OwnedStore* store,Owned* source)
{
    (void)facade::@new{Owned}(app,store,source; OwnedConstruction context)
    { source.number=6; return; }!;
}
fn void construction()
{
    gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    Value source={4}; Construction saved; entity::WeakEntity{Value} weak;
    gpui::EntityId identity;
    Entity made=facade::@new{Value}(&app,&store,&source; Construction context)
    {
        saved=context; identity=context.id()!!; weak=context.weak_entity()!!;
        Entity self=context.entity()!!;
        check(@fault_is(self.read(&app),gpui::ENTITY_UNINITIALIZED),"Construction exposes identity without exposing unfinished state"); self.release()!!;
        Entity nested=facade::new{Value}(context,&store,{7})!!; source.number+=nested.read(&app)!!.number; nested.release()!!;
    }!!;
    check(!source.number && made.read(&app)!!.number==11 && made.id(&app)!!.equals(identity) && !app.active_scopes,
        "One-shot builder publishes with stable identity and explicitly clears candidate");
    check(@fault_is(facade::reserve_entity{Value}(saved,&store),gpui::STALE_CONTEXT),"Saved construction origin expires after publication");
    Entity upgraded=weak.upgrade()!!; upgraded.release()!!; made.release()!!; app.discard_created()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Constructed weak identity expires after final explicit release");
    store.close()!!;
    OwnedStore resources; resources.init(&app)!!; owned=drops=0;
    Owned candidate=make_owned(1); OwnedEntity escaped; OwnedConstruction failed;
    early_new(&app,&resources,&candidate)!!;
    check(candidate.live && candidate.number==6 && !app.live_entities && !app.active_scopes && !drops,
        "Ordinary early callback return cancels unpublished private reservation without consuming caller state");
    check(@fault_is(failed_new(&app,&resources,&candidate,&escaped,&failed),EXPECTED_FAULT) && candidate.live && candidate.number==9 && !drops && !app.active_scopes,
        "Faulted one-shot builder preserves mutated caller-owned resource and closes guards");
    check(@fault_is(escaped.clone(),gpui::ENTITY_CANCELLED) &&
        @fault_is(facade::adopt{Owned}(failed,&resources,&candidate),gpui::STALE_CONTEXT) && candidate.live,
        "Fault cancels private reservation and rejects expired construction origin before adoption");
    escaped.release()!!; check(!app.live_entities && owned==1,"Cancelled unfinished identity drops no caller payload");
    OwnedEntity adopted=facade::adopt{Owned}(&app,&resources,&candidate)!!;
    check(!candidate.live,"Explicit adopt transfers source only after successful admission"); adopted.release()!!; app.discard_created()!!;
    candidate=make_owned(2);
    entity::Reservation{Owned} pending=facade::reserve_entity{Owned}(&app,&resources)!!;
    OwnedEntity inserted=facade::insert_adopt{Owned}(&app,&resources,&pending,&candidate)!!;
    check(!candidate.live && !pending.store,"Explicit owned insertion transfers candidate and reservation"); inserted.release()!!;
    candidate=make_owned(3);
    OwnedEntity built=facade::@new{Owned}(&app,&resources,&candidate; OwnedConstruction context) { candidate.number=5; }!!;
    check(!candidate.live && owned==1,"One-shot owned success transfers caller payload once"); built.release()!!; app.discard_created()!!;
    check(!owned && drops==3 && !app.live_entities,"Owned facade paths dispose exactly once");
    resources.close()!!; app.close()!!;
}
fn void? fail_update(gpui::App* app,Entity target)
{
    facade::@update_entity{Value}(app,target; Context context) { context.set({8})!; return EXPECTED_FAULT~; }!;
}
fn void scoped_failure_and_capacity()
{
    gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    Entity target=store.new({1})!!;
    check(@fault_is(fail_update(&app,target),EXPECTED_FAULT) && !app.active_scopes && target.read(&app)!!.number==8,
        "Fault exits release guards while preserving already admitted writes/effects");
    // Existing scope capacity remains authoritative and failure runs no body.
    gpui::ScopeToken[gpui::LIMIT] tokens;
    for (uint i=0;i<gpui::LIMIT;i++) tokens[i]=gpui::begin_scope(&app,{},false)!!;
    bodies=0; Value source={4}; uint live=app.live_entities;
    check(@fault_is(facade::@read_entity{Value}(&app,target; Context context) { bodies++; },gpui::CAPACITY) &&
        @fault_is(facade::@new{Value}(&app,&store,&source; Construction context) { bodies++; },gpui::CAPACITY) &&
        !bodies && source.number==4 && app.live_entities==live,"Scope exhaustion preserves candidate and cancels private reservation");
    for (uint i=0;i<gpui::LIMIT;i++) gpui::end_scope(tokens[i]);
    Reservation retry=facade::reserve_entity{Value}(&app,&store)!!; retry.cancel()!!;
    target.release()!!; store.close()!!; app.close()!!;
}
fn void? render_value(Context context,el::ComposeContext builder) { }
fn void window_origin()
{
    gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    Entity model=store.new({1})!!;
    view::View{Value} root=view::clone_entity{Value}(&app,model,&render_value)!!;
    views::Registry erased; erased.init(&app)!!; windows::Registry registry; registry.init(&app)!!;
    views::AnyView prepared=view::erase_clone{Value}(&erased,root)!!;
    windows::AnyWindowHandle handle=registry.create(&prepared)!!; windows::Context saved;
    handle.@update(&app; windows::Context origin)
    {
        saved=origin;
        Entity another=facade::new{Value}(origin,&store,{3})!!;
        facade::@update_entity{Value}(origin,model; Context context) { context.set({another.read(&app)!!.number})!!; }!!;
        another.release()!!;
    }!!;
    bodies=0;
    check(model.read(&app)!!.number==3 && @fault_is(facade::@read_entity{Value}(saved,model; Context context) { bodies++; },windows::STALE_WINDOW_SCOPE) && !bodies,
        "Shared facade supports live window origin and rejects it after window scope exit");
    handle.remove()!!; registry.close()!!; root.release()!!; erased.close()!!; model.release()!!;
    app.discard_created()!!; store.close()!!; app.close()!!;
}
// V177: common origin validation delegates to authoritative window/root scopes.
struct WindowFixture
{
    gpui::App app; Store store; views::Registry erased; windows::Registry registry;
    Entity first,second; view::View{Value} first_view,second_view;
    windows::AnyWindowHandle a,b; window::WindowHandle{Value} typed_a,typed_b;
}
fn void? render_window_value(Context context,el::ComposeContext builder)
{
    (void)context.read()!;
    (void)globals::get{Setting}(builder.app()!)!;
}
fn void? render_window_setting(entity::Context{Setting} context,el::ComposeContext builder) { }
fn void WindowFixture.init(&self)
{
    self.app.init()!!; self.store.init(&self.app)!!; self.erased.init(&self.app)!!; self.registry.init(&self.app)!!;
    globals::set{Setting}(&self.app,{7})!!;
    self.first=self.store.new({1})!!; self.second=self.store.new({2})!!;
    self.first_view=view::clone_entity{Value}(&self.app,self.first,&render_window_value)!!;
    self.second_view=view::clone_entity{Value}(&self.app,self.second,&render_window_value)!!;
    views::AnyView prepared=view::erase_clone{Value}(&self.erased,self.first_view)!!;
    self.a=self.registry.create(&prepared)!!;
    prepared=view::erase_clone{Value}(&self.erased,self.second_view)!!;
    self.b=self.registry.create(&prepared)!!;
    self.typed_a=window::downcast{Value}(self.a)!!; self.typed_b=window::downcast{Value}(self.b)!!;
}
fn void WindowFixture.close(&self)
{
    self.registry.remove_all()!!; self.registry.close()!!;
    self.app.discard_created()!!;
    self.first_view.release()!!; self.second_view.release()!!; self.erased.close()!!;
    self.first.release()!!; self.second.release()!!; self.store.close()!!; self.app.close()!!;
}
fn uint entity_owners(Entity value)
{ return value.pin.registry.slots[value.pin.registry.leases[value.pin.lease-1].slot].strong; }
macro void @window_pair(#origin,WindowFixture* fixture)
{
    facade::@update_window{Value}(#origin,counted_target(fixture.b); windows::Context current)
    { check(current.app()!!==&fixture.app && current.info()!!.id.equals(fixture.b.id),"Window target update preserves original app and exact target identity"); bodies++; }!!;
    facade::@read_window{Value}(#origin,counted_typed_target(fixture.typed_b); Context model)
    { check(model.read()!!.number==2,"Typed target facade reads its current checked root"); bodies++; }!!;
}
fn void window_targets_origins()
{
    WindowFixture* fixture=mem::new(WindowFixture); fixture.init();
    uint owners=entity_owners(fixture.second);
    evaluations=target_evaluations=bodies=0;
    @window_pair(counted(&fixture.app),fixture);
    check(evaluations==2 && target_evaluations==2 && bodies==2,"App origin and both target expressions evaluate once per facade operation");
    Context saved_entity; GlobalContext saved_global; Construction saved_construction; windows::Context saved_window;
    fixture.first.@read(&fixture.app; Context origin)
    { saved_entity=origin; @window_pair(counted_context(origin),fixture); }!!;
    globals::@read{Setting}(&fixture.app; GlobalContext origin)
    { saved_global=origin; @window_pair(counted_global(origin),fixture); }!!;
    Value source={3};
    Entity constructed=facade::@new{Value}(&fixture.app,&fixture.store,&source; Construction origin)
    { saved_construction=origin; @window_pair(counted_construction(origin),fixture); }!!;
    constructed.release()!!;
    facade::@update_window{Value}(&fixture.app,fixture.a; windows::Context origin)
    {
        saved_window=origin; @window_pair(counted_window(origin),fixture);
        uint count=bodies;
        check(@fault_is(facade::@update_window{Value}(origin,fixture.a; windows::Context nested) { bodies++; },windows::WINDOW_BUSY) &&
            @fault_is(facade::@read_window{Value}(origin,fixture.typed_a; Context nested) { bodies++; },windows::WINDOW_BUSY) && bodies==count,
            "Same-window nested update/read reject before callback while cross-window nesting succeeds");
    }!!;
    check(evaluations==10 && target_evaluations==10 && bodies==10 && !fixture.app.active_scopes && entity_owners(fixture.second)==owners,
        "All five origin kinds preserve expression counts and release every temporary root/scope owner");
    bodies=0; ulong serial=windows::access(fixture.b)!!.serial;
    check(@fault_is(facade::@update_window{Value}(saved_entity,fixture.b; windows::Context target) { bodies++; },gpui::STALE_CONTEXT) &&
        @fault_is(facade::@read_window{Value}(saved_global,fixture.typed_b; Context target) { bodies++; },gpui::STALE_GLOBAL) &&
        @fault_is(facade::@update_window{Value}(saved_construction,fixture.b; windows::Context target) { bodies++; },gpui::STALE_CONTEXT) &&
        @fault_is(facade::@read_window{Value}(saved_window,fixture.typed_b; Context target) { bodies++; },windows::STALE_WINDOW_SCOPE) &&
        !bodies && windows::access(fixture.b)!!.serial==serial && entity_owners(fixture.second)==owners,
        "Every expired scoped origin rejects before target scope admission/body or temporary owner changes");
    fixture.close(); mem::free(fixture);
}
fn void? window_update_exit(gpui::App* app,windows::AnyWindowHandle target,windows::Context* saved,bool fail)
{
    facade::@update_window{Value}(app,target; windows::Context current)
    { *saved=current; current.refresh()!; if (fail) return EXPECTED_FAULT~; return; }!;
    bodies++;
}
fn void? window_read_exit(gpui::App* app,window::WindowHandle{Value} target,Context* saved,bool fail)
{
    facade::@read_window{Value}(app,target; Context current)
    { *saved=current; (void)current.read()!; if (fail) return EXPECTED_FAULT~; return; }!;
    bodies++;
}
fn void window_targets_cleanup()
{
    WindowFixture* fixture=mem::new(WindowFixture); fixture.init();
    uint owners=entity_owners(fixture.second); windows::Context saved_window; Context saved_model; bodies=0;
    window_update_exit(&fixture.app,fixture.b,&saved_window,false)!!;
    check(@fault_is(saved_window.info(),windows::STALE_WINDOW_SCOPE) && !bodies,"Ordinary return from forwarded update expires its window guard");
    check(@fault_is(window_update_exit(&fixture.app,fixture.b,&saved_window,true),EXPECTED_FAULT) &&
        @fault_is(saved_window.info(),windows::STALE_WINDOW_SCOPE),"Fault return from forwarded update expires its window guard");
    window_read_exit(&fixture.app,fixture.typed_b,&saved_model,false)!!;
    check(@fault_is(saved_model.read(),gpui::STALE_CONTEXT) && !bodies,"Ordinary return from forwarded reader expires its root scope");
    check(@fault_is(window_read_exit(&fixture.app,fixture.typed_b,&saved_model,true),EXPECTED_FAULT) &&
        @fault_is(saved_model.read(),gpui::STALE_CONTEXT) && entity_owners(fixture.second)==owners && !fixture.app.active_scopes,
        "Fault/normal reader exits release the typed root clone and scope pin exactly once");
    facade::@read_window{Value}(&fixture.app,fixture.typed_b; Context model)
    {
        check(entity_owners(fixture.second)==owners+2 && model.read()!!.number==2,"Typed reader owns exactly its temporary root clone and scope pin");
        check(@fault_is(model.set({0}),gpui::READ_ONLY),"Common window reader retains authoritative read-only model scope");
    }!!;
    gpui::ScopeToken[gpui::LIMIT] scopes;
    for (uint i=0;i<gpui::LIMIT;i++) scopes[i]=gpui::begin_scope(&fixture.app,{},false)!!;
    check(@fault_is(facade::@read_window{Value}(&fixture.app,fixture.typed_b; Context model) { bodies++; },gpui::CAPACITY) && !bodies &&
        entity_owners(fixture.second)==owners,"Root scope capacity failure rolls back admitted window guard and typed clone");
    for (uint i=0;i<gpui::LIMIT;i++) gpui::end_scope(scopes[i]);
    @window_pair(&fixture.app,fixture);
    check(bodies==2 && !fixture.app.active_scopes && entity_owners(fixture.second)==owners,"Window scopes remain retryable after normal/fault/capacity exits");
    fixture.close(); mem::free(fixture);
}
fn void window_targets_identity()
{
    WindowFixture* fixture=mem::new(WindowFixture); fixture.init();
    WindowFixture* foreign=mem::new(WindowFixture); foreign.init();
    uint owners=entity_owners(fixture.second); bodies=0;
    check(@fault_is(facade::@update_window{Value}(&foreign.app,fixture.b; windows::Context current) { bodies++; },gpui::WRONG_APP) &&
        @fault_is(facade::@read_window{Value}(&foreign.app,fixture.typed_b; Context current) { bodies++; },gpui::WRONG_APP) && !bodies && entity_owners(fixture.second)==owners,
        "Foreign App origins reject both window target operations before callbacks or root ownership changes");
    gpui::App moved=fixture.app;
    check(@fault_is(facade::@update_window{Value}(&moved,fixture.b; windows::Context current) { bodies++; },gpui::APP_MOVED) && !bodies,
        "Copied address-stable App lacks common window facade authority");
    windows::Registry moved_registry=fixture.registry; windows::AnyWindowHandle redirected=fixture.b; redirected.registry=&moved_registry;
    check(@fault_is(facade::@update_window{Value}(&fixture.app,redirected; windows::Context current) { bodies++; },windows::REGISTRY_MOVED) && !bodies,
        "Moved window registry rejects target admission");
    uint thread=fixture.app.thread; fixture.app.thread++;
    check(@fault_is(facade::@update_window{Value}(&fixture.app,fixture.b; windows::Context current) { bodies++; },gpui::WRONG_THREAD) &&
        @fault_is(facade::@read_window{Value}(&fixture.app,fixture.typed_b; Context current) { bodies++; },gpui::WRONG_THREAD) && !bodies,
        "Both common window target operations preserve optimized-build thread guards"); fixture.app.thread=thread;
    views::AnyView replacement=view::erase_clone{Value}(&fixture.erased,fixture.second_view)!!;
    fixture.a=fixture.a.replace_root(&replacement)!!;
    facade::@read_window{Value}(&fixture.app,fixture.typed_a; Context current)
    { check(current.read()!!.number==2,"Typed facade reads the current replacement root instead of an old entity"); }!!;
    entity::Store{Setting} settings; settings.init(&fixture.app)!!; entity::Entity{Setting} other=settings.new({9})!!;
    view::View{Setting} other_view=view::clone_entity{Setting}(&fixture.app,other,&render_window_setting)!!;
    replacement=view::erase_clone{Setting}(&fixture.erased,other_view)!!;
    fixture.a=fixture.a.replace_root(&replacement)!!;
    owners=entity_owners(fixture.first);
    check(@fault_is(facade::@read_window{Value}(&fixture.app,fixture.typed_a; Context current) { bodies++; },windows::TYPE_MISMATCH) && !bodies &&
        entity_owners(fixture.first)==owners,"Changed root type rejects old typed target without retaining previous model");
    facade::@update_window{Value}(&fixture.app,fixture.a; windows::Context current)
    { check(current.info()!!.root_type==Setting,"Erased update remains valid after root type replacement"); }!!;
    replacement=view::erase_clone{Value}(&fixture.erased,fixture.first_view)!!;
    fixture.a=fixture.a.replace_root(&replacement)!!;
    other_view.release()!!; other.release()!!; settings.close()!!;
    windows::AnyWindowHandle stale=fixture.b; window::WindowHandle{Value} stale_typed=fixture.typed_b;
    fixture.b.remove()!!;
    check(@fault_is(facade::@update_window{Value}(&fixture.app,stale; windows::Context current) { bodies++; },windows::STALE_WINDOW) &&
        @fault_is(facade::@read_window{Value}(&fixture.app,stale_typed; Context current) { bodies++; },windows::STALE_WINDOW) && !bodies,
        "Removed target identity rejects both facade callbacks");
    replacement=view::erase_clone{Value}(&fixture.erased,fixture.second_view)!!; fixture.b=fixture.registry.create(&replacement)!!;
    check(fixture.b.id.slot==stale.id.slot && fixture.b.id.generation!=stale.id.generation &&
        @fault_is(facade::@update_window{Value}(&fixture.app,stale; windows::Context current) { bodies++; },windows::STALE_WINDOW),
        "Reused window slot cannot revive old target generation");
    foreign.close(); mem::free(foreign); fixture.close();
    check(@fault_is(facade::@read_window{Value}(&fixture.app,stale_typed; Context current) { bodies++; },gpui::APP_CLOSED) && !bodies,
        "Closed App origin rejects before closed target registry lookup"); mem::free(fixture);
}
fn void window_targets_dependencies()
{
    WindowFixture* fixture=mem::new(WindowFixture); fixture.init();
    check(fixture.a.render()!! && fixture.b.render()!! && !fixture.a.info()!!.dirty && !fixture.b.info()!!.dirty,
        "Common window fixture commits two independent retained CPU windows");
    check(fixture.a.info()!!.entity_dependencies==1 && fixture.a.info()!!.global_dependencies==1,"Existing render captures root/global dependencies");
    fixture.app.capture={.active=true,.recording=true};
    facade::@read_window{Value}(&fixture.app,fixture.typed_a; Context model)
    { (void)model.read()!!; (void)globals::get{Setting}(&fixture.app)!!; }!!;
    check(fixture.app.capture.reads.entity_count==1 && fixture.app.capture.reads.global_count==1 &&
        fixture.app.capture.reads.entities[0].equals(fixture.first.id(&fixture.app)!!),"Forwarded typed root read preserves existing entity/global capture semantics"); fixture.app.capture={};
    facade::@update_window{Value}(&fixture.app,fixture.a; windows::Context origin)
    { facade::@update_entity{Value}(origin,fixture.first; Context model) { model.set({8})!!; }!!; }!!;
    check(fixture.a.info()!!.dirty && !fixture.b.info()!!.dirty && fixture.a.render()!!,"Window-origin model update invalidates only its retained dependent window");
    facade::@update_window{Value}(&fixture.app,fixture.b; windows::Context origin)
    { facade::@update_global{Setting}(origin; GlobalContext settings) { settings.set({9})!!; }!!; }!!;
    check(fixture.a.info()!!.dirty && fixture.b.info()!!.dirty && !fixture.app.active_scopes,"Window-origin global update retains both-window dependency invalidation");
    fixture.close(); mem::free(fixture);
}
// V184: unlike @new, insertion never owns cancellation of the reservation.
fn OwnedEntity? failed_insert(gpui::App* app,OwnedStore* store,entity::Reservation{Owned}* reservation,Owned* source,OwnedConstruction* saved)
{
    return facade::@insert_entity{Owned}(app,store,reservation,source; OwnedConstruction context)
    { *saved=context; source.number=17; return EXPECTED_FAULT~; };
}
fn void? early_insert(gpui::App* app,OwnedStore* store,entity::Reservation{Owned}* reservation,Owned* source)
{
    (void)facade::@insert_entity{Owned}(app,store,reservation,source; OwnedConstruction context)
    { source.number=19; return; }!;
}
macro void @reserved_roundtrip(#origin,WindowFixture* fixture)
{
    Reservation pending=fixture.store.reserve()!!;
    gpui::EntityId id=pending.id()!!; Value candidate={21};
    Entity inserted=facade::@insert_entity{Value}(#origin,&fixture.store,&pending,&candidate; Construction context)
    {
        check(context.id()!!.equals(id),"Common reserved builder exposes the original identity");
        Entity self=context.entity()!!;
        check(@fault_is(self.read(&fixture.app),gpui::ENTITY_UNINITIALIZED),"Reserved builder cannot read unfinished state");
        self.release()!!; candidate.number++; bodies++;
    }!!;
    check(!pending.store && !candidate.number && inserted.id(&fixture.app)!!.equals(id) && inserted.read(&fixture.app)!!.number==22,
        "Common reserved builder consumes reservation and candidate exactly at successful publication");
    inserted.release()!!;
}
fn void reserved_origins()
{
    WindowFixture* fixture=mem::new(WindowFixture); fixture.init();
    evaluations=bodies=0; Context saved; GlobalContext global; Construction construction; windows::Context window;
    @reserved_roundtrip(counted(&fixture.app),fixture);
    fixture.first.@read(&fixture.app; Context origin)
    { saved=origin; @reserved_roundtrip(counted_context(origin),fixture); }!!;
    globals::@read{Setting}(&fixture.app; GlobalContext origin)
    { global=origin; @reserved_roundtrip(counted_global(origin),fixture); }!!;
    Reservation outer=fixture.store.reserve()!!; Value value={1};
    Entity made=outer.@construct(&value; Construction origin)
    { construction=origin; @reserved_roundtrip(counted_construction(origin),fixture); }!!;
    made.release()!!;
    fixture.a.@update(&fixture.app; windows::Context origin)
    { window=origin; @reserved_roundtrip(counted_window(origin),fixture); }!!;
    check(evaluations==5 && bodies==5 && !fixture.app.active_scopes,"All five insertion origins evaluate once and release construction guards");
    Reservation pending=fixture.store.reserve()!!; gpui::EntityId id=pending.id()!!; Value source={3}; bodies=0;
    check(@fault_is(facade::@insert_entity{Value}(saved,&fixture.store,&pending,&source; Construction c) { bodies++; },gpui::STALE_CONTEXT) &&
        @fault_is(facade::@insert_entity{Value}(global,&fixture.store,&pending,&source; Construction c) { bodies++; },gpui::STALE_GLOBAL) &&
        @fault_is(facade::@insert_entity{Value}(construction,&fixture.store,&pending,&source; Construction c) { bodies++; },gpui::STALE_CONTEXT) &&
        @fault_is(facade::@insert_entity{Value}(window,&fixture.store,&pending,&source; Construction c) { bodies++; },windows::STALE_WINDOW_SCOPE) &&
        !bodies && source.number==3 && pending.id()!!.equals(id),"Expired insertion origins reject before caller reservation or candidate changes");
    uint thread=fixture.app.thread; fixture.app.thread++;
    check(@fault_is(facade::@insert_entity{Value}(&fixture.app,&fixture.store,&pending,&source; Construction c) { bodies++; },gpui::WRONG_THREAD) && !bodies,
        "Common insertion retains optimized thread guards"); fixture.app.thread=thread;
    check(@fault_is(facade::@insert_entity{Value}(&fixture.app,&fixture.store,null,&source; Construction c) { bodies++; },gpui::INVALID_ENTITY_STATE) &&
        @fault_is(facade::@insert_entity{Value}(&fixture.app,&fixture.store,&pending,null; Construction c) { bodies++; },gpui::INVALID_ENTITY_STATE) && !bodies,
        "Null reservation and source reject before dereference and body");
    gpui::App foreign; foreign.init()!!; Store other; other.init(&foreign)!!; Reservation foreign_pending=other.reserve()!!;
    check(@fault_is(facade::@insert_entity{Value}(&foreign,&fixture.store,&pending,&source; Construction c) { bodies++; },gpui::WRONG_APP) &&
        @fault_is(facade::@insert_entity{Value}(&fixture.app,&fixture.store,&foreign_pending,&source; Construction c) { bodies++; },gpui::WRONG_APP) &&
        !bodies && source.number==3 && pending.id()!!.equals(id),"Foreign Store and reservation reject without consuming caller state");
    foreign_pending.cancel()!!; other.close()!!; foreign.close()!!;
    gpui::ScopeToken[gpui::LIMIT] scopes;
    for (uint i=0;i<gpui::LIMIT;i++) scopes[i]=gpui::begin_scope(&fixture.app,{},false)!!;
    check(@fault_is(facade::@insert_entity{Value}(&fixture.app,&fixture.store,&pending,&source; Construction c) { bodies++; },gpui::CAPACITY) &&
        !bodies && pending.id()!!.equals(id) && source.number==3,"Construction scope capacity rejects before builder and leaves caller reservation retryable");
    for (uint i=gpui::LIMIT;i>0;i--) gpui::end_scope(scopes[i-1]);
    pending.cancel()!!;
    check(@fault_is(facade::@insert_entity{Value}(&fixture.app,&fixture.store,&pending,&source; Construction c) { bodies++; },gpui::WRONG_APP) && !bodies,
        "Cleared reservation is rejected before construction");
    fixture.close(); mem::free(fixture);
}
fn void reserved_ownership()
{
    gpui::App app; app.init()!!; OwnedStore store; store.init(&app)!!; owned=drops=0;
    entity::Reservation{Owned} pending=store.reserve()!!; gpui::EntityId id=pending.id()!!;
    Owned candidate=make_owned(1); OwnedConstruction saved;
    check(@fault_is(failed_insert(&app,&store,&pending,&candidate,&saved),EXPECTED_FAULT) && candidate.live && candidate.number==17 &&
        pending.id()!!.equals(id) && !app.active_scopes && !drops,"Builder fault preserves caller reservation and edited owned candidate");
    early_insert(&app,&store,&pending,&candidate)!!;
    check(candidate.live && candidate.number==19 && pending.id()!!.equals(id) && !app.active_scopes && !drops,
        "Ordinary callback return restores caller reservation without cancelling it or disposing candidate");
    check(@fault_is(saved.app(),gpui::STALE_CONTEXT),"Failed insertion construction authority expires");
    OwnedEntity result=facade::@insert_entity{Owned}(&app,&store,&pending,&candidate; OwnedConstruction context) { candidate.number++; }!!;
    check(!candidate.live && !pending.store && result.id(&app)!!.equals(id) && owned==1 && !drops,"Retry publishes same reservation and transfers owned input once");
    result.release()!!; check(!owned && drops==1 && !app.live_entities,"Successful insertion retires exactly one owned payload");
    store.close()!!; app.close()!!;
}
fn void reserved_publication_capacity()
{
    WindowFixture* fixture=mem::new(WindowFixture); fixture.init();
    Store[] stores=mem::new_array(Store,4); Entity[] owners=mem::new_array(Entity,256);
    foreach (&store : stores) store.init(&fixture.app)!!;
    fixture.a.@update(&fixture.app; windows::Context window)
    { for (uint i=0;i<256;i++) owners[i]=stores[i/64].new({i})!!; }!!;
    Reservation pending=fixture.store.reserve()!!; gpui::EntityId id=pending.id()!!; Value source={1}; bodies=0;
    fixture.b.@update(&fixture.app; windows::Context origin)
    {
        check(@fault_is(facade::@insert_entity{Value}(origin,&fixture.store,&pending,&source; Construction context) { bodies++; source.number=9; },gpui::CAPACITY) &&
            bodies==1 && source.number==9 && pending.id()!!.equals(id),"Route publication capacity may fail after builder while preserving edited candidate and caller reservation");
    }!!;
    check(!fixture.app.active_scopes && !fixture.app.current_windows.depth,"Late publication fault releases construction and active window route guards");
    owners[0].release()!!;
    fixture.b.@update(&fixture.app; windows::Context origin)
    {
        Entity made=facade::@insert_entity{Value}(origin,&fixture.store,&pending,&source; Construction context) { bodies++; }!!;
        check(made.id(&fixture.app)!!.equals(id) && made.read(&fixture.app)!!.number==9 && !source.number,"Free route capacity permits caller reservation retry"); made.release()!!;
    }!!;
    for (uint i=1;i<256;i++) owners[i].release()!!;
    foreach (&store : stores) store.close()!!;
    mem::free(owners); mem::free(stores); fixture.close(); mem::free(fixture);
}
fn void run()
{
    forwarding(); provenance(); construction(); scoped_failure_and_capacity(); window_origin();
    window_targets_origins(); window_targets_cleanup(); window_targets_identity(); window_targets_dependencies();
    reserved_origins(); reserved_ownership(); reserved_publication_capacity();
    io::printn("AppContext V172 checks passed: checked shared origins, one-shot construction, explicit ownership, provenance, scope/fault/capacity cleanup");
    io::printn("Common window target facade V177 passed: five origins, expression/provenance/type/nesting guards, dependency capture and explicit cleanup");
    io::printn("Common reserved insertion V184 passed: five origins, identity, retry, ownership and fault/return/scope/publication cleanup");
}

// V172: shared facade delegates to the existing checked C3 engines.
module context_facade_checks;
import gpui @public, gpui::app_context @public, gpui::entity @public, gpui::globals @public;
import ui, ui::elements, ui::view, ui::views, ui::windows @public, ownership, std::io, libc;
alias facade=module gpui::app_context;
alias entity=module gpui::entity;
alias globals=module gpui::globals;
alias windows=module ui::windows;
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
    first.release()!!; second.release()!!; store.close()!!; app.close()!!;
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
    Entity upgraded=weak.upgrade()!!; upgraded.release()!!; made.release()!!;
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
    check(!candidate.live,"Explicit adopt transfers source only after successful admission"); adopted.release()!!;
    candidate=make_owned(2);
    entity::Reservation{Owned} pending=facade::reserve_entity{Owned}(&app,&resources)!!;
    OwnedEntity inserted=facade::insert_adopt{Owned}(&app,&resources,&pending,&candidate)!!;
    check(!candidate.live && !pending.store,"Explicit owned insertion transfers candidate and reservation"); inserted.release()!!;
    candidate=make_owned(3);
    OwnedEntity built=facade::@new{Owned}(&app,&resources,&candidate; OwnedConstruction context) { candidate.number=5; }!!;
    check(!candidate.live && owned==1,"One-shot owned success transfers caller payload once"); built.release()!!;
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
    store.close()!!; app.close()!!;
}
fn void run()
{
    forwarding(); provenance(); construction(); scoped_failure_and_capacity(); window_origin();
    io::printn("AppContext V172 checks passed: checked shared origins, one-shot construction, explicit ownership, provenance, scope/fault/capacity cleanup");
}

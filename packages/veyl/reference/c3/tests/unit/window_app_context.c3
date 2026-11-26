// V187: associated App construction policy, CPU retained windows only.
module window_app_context_checks;
import gpui @public, gpui::entity @public, gpui::app_context @public, gpui::creation @public, gpui::creation_observation;
import ui, ui::window_app_context @public, ui::windows @public, ui::view @public, ui::views @public, ui::elements;
import ownership, std::io, libc;
alias associated=module ui::window_app_context;
alias common=module gpui::app_context;
alias entity=module gpui::entity;
alias windows=module ui::windows;
alias el=module ui::elements;
struct Value { uint number; }
struct Owned { uint number; bool live; }
alias Store=entity::Store{Value};
alias Entity=entity::Entity{Value};
alias Context=entity::Context{Value};
alias Construction=entity::Construction{Value};
alias Reservation=entity::Reservation{Value};
alias OwnedStore=entity::Store{Owned};
alias OwnedEntity=entity::Entity{Owned};
alias OwnedConstruction=entity::Construction{Owned};
alias OwnedReservation=entity::Reservation{Owned};
struct Fixture
{
    gpui::App app; Store store; views::Registry erased; windows::Registry* a_registry; windows::Registry* b_registry;
    Entity a_model,b_model; view::View{Value} a_view,b_view; windows::AnyWindowHandle a,b; windows::VisualOrigin origin;
    gpui::Subscription observer;
}
uint evaluations,bodies,calls,drops;
windows::WindowId expected;
bool has_expected;
excuse { EXPECTED_FAULT }
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("WINDOW APP CONTEXT V187 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault fault_value)
{ if (catch error=#expression) return error==fault_value; return false; }
fn windows::VisualOrigin counted(windows::VisualOrigin origin) { evaluations++; return origin; }
fn void Owned.dispose(&self) { if (self.live) drops++; *self={}; }
fn uint queued(gpui::App* app) => app.creations ? app.creations.queued : 0;
fn uint depth(gpui::App* app) => app.current_windows ? app.current_windows.depth : 0;
fn bool route_is(gpui::App* app,Entity model,windows::AnyWindowHandle target)
{
    gpui::WindowRoute route=gpui::lookup_current_window(app,model.id(app)!!)!!;
    if (!target.registry) return !route.owner;
    return gpui::same_window_route(route,windows::window_route(target));
}
fn void? seen(Context model,gpui::creation::Context event)
{
    (void)model.read()!; calls++;
    check(event.has_window()! == has_expected,"Created observer receives the actual construction-entry or ambient fallback route");
    if (has_expected) check(event.window()!.info()!.id.equals(expected),"Created route is the expected associated or ambient window");
}
fn void? render_value(Context model,el::ComposeContext builder) { }
fn void Fixture.init(&self)
{
    self.app.init()!!; self.store.init(&self.app)!!; self.erased.init(&self.app)!!;
    self.a_registry=mem::new(windows::Registry); self.b_registry=mem::new(windows::Registry);
    self.a_registry.init(&self.app)!!; self.b_registry.init(&self.app)!!;
    self.a_model=self.store.new({1})!!; self.b_model=self.store.new({2})!!;
    self.a_view=view::clone_entity{Value}(&self.app,self.a_model,&render_value)!!;
    self.b_view=view::clone_entity{Value}(&self.app,self.b_model,&render_value)!!;
    views::AnyView prepared=view::erase_clone{Value}(&self.erased,self.a_view)!!; self.a=self.a_registry.create(&prepared)!!;
    prepared=view::erase_clone{Value}(&self.erased,self.b_view)!!; self.b=self.b_registry.create(&prepared)!!;
    self.origin=windows::visual_origin(&self.app,self.a)!!;
    self.observer=creation_observation::observe_new{Value}(&self.app,&seen)!!;
}
fn void Fixture.close(&self)
{
    self.app.discard_created()!!; self.observer.cancel()!!;
    if (self.a_registry) { self.a_registry.remove_all()!!; self.a_registry.close()!!; mem::free(self.a_registry); }
    self.b_registry.remove_all()!!; self.b_registry.close()!!; mem::free(self.b_registry);
    self.a_view.release()!!; self.b_view.release()!!; self.erased.close()!!;
    self.a_model.release()!!; self.b_model.release()!!; self.store.close()!!; self.app.close()!!;
}
fn void drain(Fixture* fixture,Entity* model,windows::AnyWindowHandle target)
{
    expected=target.id; has_expected=target.registry!=null; uint before=calls;
    check(queued(&fixture.app)==1 && !fixture.app.active_scopes && !depth(&fixture.app),
        "Successful high-level constructor queues one strong effect and restores associated scopes");
    check(fixture.app.flush()!!==1 && calls==before+1 && !queued(&fixture.app),"Explicit flush delivers exactly one Created callback");
    model.release()!!;
}
fn void routing()
{
    Fixture* f=mem::new(Fixture); f.init(); calls=evaluations=bodies=0;
    Entity made=associated::new{Value}(counted(f.origin),&f.store,{3})!!;
    check(evaluations==1 && route_is(&f.app,made,f.a) && !calls,"Copied origin evaluates once and fresh entry associates creation with A"); drain(f,&made,f.a);
    f.b.@update(&f.app; windows::Context outer)
    {
        made=associated::new{Value}(f.origin,&f.store,{4})!!;
        check(route_is(&f.app,made,f.a) && depth(&f.app)==1 &&
            gpui::same_window_route(gpui::active_window_route(&f.app),windows::window_route(f.b)),"Fresh associated A construction restores ambient B after success");
        Entity other=f.store.new({5})!!; check(route_is(&f.app,other,f.b),"Following raw construction still sees ambient B"); other.release()!!;
    }!!; drain(f,&made,f.a);
    Value candidate={6};
    f.a.@update(&f.app; windows::Context outer)
    {
        made=associated::@new{Value}(f.origin,&f.store,&candidate; Construction model)
        { bodies++; check(depth(&f.app)==1 && model.app()!!==&f.app,"Busy associated A falls back without borrowing/reusing its existing scope"); }!!;
        check(route_is(&f.app,made,f.a),"App-only fallback retains ambient associated A");
    }!!; check(bodies==1,"Busy-associated builder runs exactly once"); drain(f,&made,f.a);
    windows::access(f.a)!!.desktop_busy=true; candidate={7};
    f.b.@update(&f.app; windows::Context outer)
    {
        made=associated::@new{Value}(f.origin,&f.store,&candidate; Construction model)
        { bodies++; check(depth(&f.app)==1,"Busy A fallback does not add a scope over ambient B"); }!!;
        check(route_is(&f.app,made,f.b),"Busy A fallback uses actual ambient B instead of suppressing its route");
    }!!; windows::access(f.a)!!.desktop_busy=false; check(bodies==2,"Busy foreign-window builder is not retried"); drain(f,&made,f.b);
    f.a_registry.mutating=true;
    made=associated::new{Value}(f.origin,&f.store,{8})!!; f.a_registry.mutating=false;
    check(route_is(&f.app,made,{}),"Unavailable registry with no ambient scope falls back without a creation route"); drain(f,&made,{});
    f.close(); mem::free(f);
}
fn void closed_registration()
{
    Fixture* f=mem::new(Fixture); f.init(); windows::WindowId old=f.a.id;
    f.a.remove()!!; f.a_registry.close()!!; mem::free(f.a_registry); f.a_registry=null;
    Entity made=associated::new{Value}(f.origin,&f.store,{11})!!;
    check(route_is(&f.app,made,{}),"Saved origin safely falls back after associated registry storage is freed"); drain(f,&made,{});
    f.a_registry=mem::new(windows::Registry); f.a_registry.init(&f.app)!!;
    views::AnyView prepared=view::erase_clone{Value}(&f.erased,f.a_view)!!; f.a=f.a_registry.create(&prepared)!!;
    check(f.a_registry.sink==f.origin.registration && !f.a.id.equals(old),"Fixture reuses the old registration with a new registry identity");
    f.b.@update(&f.app; windows::Context outer)
    {
        made=associated::new{Value}(f.origin,&f.store,{12})!!;
        check(route_is(&f.app,made,f.b),"Old registration identity cannot redirect creation to replacement A");
    }!!; drain(f,&made,f.b);
    windows::VisualOrigin absent={&f.app,f.app.identity,64,{}};
    made=associated::new{Value}(absent,&f.store,{13})!!; drain(f,&made,{});
    f.close(); mem::free(f);
}
fn Entity? failed_new(Fixture* f,Value* source)
{
    return associated::@new{Value}(f.origin,&f.store,source; Construction model)
    { bodies++; source.number=31; return EXPECTED_FAULT~; };
}
fn void? early_new(Fixture* f,Value* source)
{
    (void)associated::@new{Value}(f.origin,&f.store,source; Construction model)
    { bodies++; source.number=32; return; }!;
}
fn void faults_and_entry_admission()
{
    Fixture* f=mem::new(Fixture); f.init(); Value source={20}; bodies=0; uint live=f.app.live_entities;
    check(@fault_is(failed_new(f,&source),EXPECTED_FAULT) && bodies==1 && source.number==31 && !queued(&f.app) && !f.app.reserved_creations &&
        f.app.live_entities==live && !f.app.active_scopes && !depth(&f.app),"Entered builder fault propagates once and cancels private reservation/creation hold while preserving edits");
    early_new(f,&source)!!;
    check(bodies==2 && source.number==32 && !queued(&f.app) && f.app.live_entities==live && !f.app.active_scopes && !depth(&f.app),
        "Ordinary builder return closes fresh associated scope and cancels private unpublished reservation");
    f.b.@update(&f.app; windows::Context outer)
    {
        check(@fault_is(failed_new(f,&source),EXPECTED_FAULT) && bodies==3 && depth(&f.app)==1 &&
            gpui::same_window_route(gpui::active_window_route(&f.app),windows::window_route(f.b)),"Fault after entering A restores ambient B and never falls back/retries");
    }!!;
    ulong serial=windows::access(f.a)!!.serial; windows::access(f.a)!!.serial=ulong::max;
    Reservation only_reserved=associated::reserve_entity{Value}(f.origin,&f.store)!!;
    check(!depth(&f.app) && windows::access(f.a)!!.serial==ulong::max,"Reservation forwarding is App-only and does not attempt associated entry"); only_reserved.cancel()!!;
    check(@fault_is(associated::@new{Value}(f.origin,&f.store,&source; Construction model) { bodies++; },gpui::GENERATION_EXHAUSTED) && bodies==3,
        "Associated scope generation exhaustion propagates instead of falling back"); windows::access(f.a)!!.serial=serial;
    windows::Registry* anchor=f.a_registry.anchor; f.a_registry.anchor=f.b_registry;
    check(@fault_is(associated::@new{Value}(f.origin,&f.store,&source; Construction model) { bodies++; },windows::REGISTRY_MOVED) && bodies==3,
        "Moved associated registry is a provenance failure rather than availability fallback"); f.a_registry.anchor=anchor;
    gpui::WindowRouteScope[gpui::LIMIT] scopes;
    for (uint i=0;i<gpui::LIMIT;i++) scopes[i]=gpui::push_window_route(&f.app,windows::window_route(f.b))!!;
    check(@fault_is(associated::@new{Value}(f.origin,&f.store,&source; Construction model) { bodies++; },gpui::CAPACITY) && bodies==3,
        "Associated route-stack capacity failure propagates before constructor body");
    for (uint i=gpui::LIMIT;i>0;i--) gpui::pop_window_route(scopes[i-1]);
    check(@fault_is(associated::@new{Value}(f.origin,&f.store,null; Construction model) { bodies++; },gpui::INVALID_ENTITY_STATE) && bodies==3 && !queued(&f.app),
        "Invalid source after successful entry propagates without fallback or callback");
    gpui::App other; other.init()!!; Store foreign; foreign.init(&other)!!;
    check(@fault_is(associated::@new{Value}(f.origin,&foreign,&source; Construction model) { bodies++; },gpui::WRONG_APP) && bodies==3 && source.number==31,
        "Foreign Store after successful entry rejects before body and preserves source"); foreign.close()!!; other.close()!!;
    windows::VisualOrigin forged=f.origin; forged.app_identity++;
    check(@fault_is(associated::@new{Value}(forged,null,null; Construction model) { bodies++; },gpui::WRONG_APP) && bodies==3,"Origin App identity validates before target/source access");
    uint thread=f.app.thread; f.app.thread++;
    check(@fault_is(associated::@new{Value}(f.origin,null,null; Construction model) { bodies++; },gpui::WRONG_THREAD) && bodies==3,"Origin thread failure precedes target/source access"); f.app.thread=thread;
    f.close();
    check(@fault_is(associated::@new{Value}(f.origin,null,null; Construction model) { bodies++; },gpui::APP_CLOSED) && bodies==3,
        "Closed parent App validates before associated registration or caller target/source access"); mem::free(f);
}
fn OwnedEntity? fail_owned_new(Fixture* f,OwnedStore* store,Owned* source)
{
    return associated::@new{Owned}(f.origin,store,source; OwnedConstruction model)
    { bodies++; source.number=61; return EXPECTED_FAULT~; };
}
fn void? early_owned_new(Fixture* f,OwnedStore* store,Owned* source)
{
    (void)associated::@new{Owned}(f.origin,store,source; OwnedConstruction model)
    { bodies++; source.number=62; return; }!;
}
fn OwnedEntity? fail_insert(Fixture* f,OwnedStore* store,OwnedReservation* reservation,Owned* source)
{
    return associated::@insert_entity{Owned}(f.origin,store,reservation,source; OwnedConstruction model)
    { bodies++; source.number=41; return EXPECTED_FAULT~; };
}
fn void? early_insert(Fixture* f,OwnedStore* store,OwnedReservation* reservation,Owned* source)
{
    (void)associated::@insert_entity{Owned}(f.origin,store,reservation,source; OwnedConstruction model)
    { bodies++; source.number=42; return; }!;
}
fn void owned_and_reserved()
{
    Fixture* f=mem::new(Fixture); f.init(); drops=bodies=0; OwnedStore store; store.init(&f.app)!!;
    Owned candidate={40,true}; OwnedEntity made=associated::adopt{Owned}(f.origin,&store,&candidate)!!;
    check(!candidate.live && queued(&f.app)==1 && !drops,"Associated adopt delegates high-level strong Created ownership");
    made.release()!!; check(!drops,"Creation queue retains adopted payload after caller release"); f.app.discard_created()!!; check(drops==1,"Explicit discard releases queued adopted payload once");
    OwnedReservation pending=associated::reserve_entity{Owned}(f.origin,&store)!!; gpui::EntityId id=pending.id()!!;
    candidate={41,true};
    check(@fault_is(fail_insert(f,&store,&pending,&candidate),EXPECTED_FAULT) && bodies==1 && candidate.live && candidate.number==41 && pending.id()!!.equals(id) &&
        !queued(&f.app) && !f.app.active_scopes && !depth(&f.app),"Inserted builder fault keeps caller reservation/candidate and emits no Created");
    early_insert(f,&store,&pending,&candidate)!!;
    check(bodies==2 && candidate.number==42 && pending.id()!!.equals(id) && !queued(&f.app),"Ordinary insertion return keeps caller reservation and edits");
    made=associated::@insert_entity{Owned}(f.origin,&store,&pending,&candidate; OwnedConstruction model) { bodies++; }!!;
    check(!candidate.live && !pending.store && made.id(&f.app)!!.equals(id) && !queued(&f.app) && bodies==3,"Successful builder insertion consumes same reservation without Created"); made.release()!!;
    pending=associated::reserve_entity{Owned}(f.origin,&store)!!; candidate={50,true};
    made=associated::insert_adopt{Owned}(f.origin,&store,&pending,&candidate)!!;
    check(!candidate.live && !pending.store && !queued(&f.app),"Prebuilt reserved adoption stays outside Created queue"); made.release()!!;
    Reservation copied=associated::reserve_entity{Value}(f.origin,&f.store)!!;
    Entity value=associated::insert_entity{Value}(f.origin,&f.store,&copied,{51})!!;
    check(!copied.store && !queued(&f.app) && route_is(&f.app,value,f.a),"Copy-safe reserved insertion uses associated A with no Created effect"); value.release()!!;
    candidate={60,true}; uint live=f.app.live_entities;
    check(@fault_is(fail_owned_new(f,&store,&candidate),EXPECTED_FAULT) && candidate.live && candidate.number==61 && drops==3 &&
        !queued(&f.app) && !f.app.reserved_creations && f.app.live_entities==live,"Private owned builder failure preserves caller payload and cancels only temporary queue/reservation owners");
    early_owned_new(f,&store,&candidate)!!;
    check(candidate.live && candidate.number==62 && drops==3 && !queued(&f.app) && f.app.live_entities==live,"Private owned builder ordinary return preserves edited candidate");
    made=associated::@new{Owned}(f.origin,&store,&candidate; OwnedConstruction model) { bodies++; candidate.number++; }!!;
    check(!candidate.live && queued(&f.app)==1,"Owned builder uses common high-level creation staging"); made.release()!!; f.app.discard_created()!!;
    check(drops==4 && !f.app.reserved_creations && !f.app.active_scopes && !depth(&f.app),"Owned adapters balance queue/reservation/scope and payload ownership");
    store.close()!!; f.close(); mem::free(f);
}
fn void queue_admission()
{
    Fixture* f=mem::new(Fixture); f.init(); Store filler; filler.init(&f.app)!!;
    for (uint i=0;i<gpui::LIMIT;i++)
    { Entity value=common::new{Value}(&f.app,&filler,{i})!!; value.release()!!; }
    Value candidate={70}; bodies=0; uint live=f.app.live_entities;
    check(@fault_is(associated::@new{Value}(f.origin,&f.store,&candidate; Construction model) { bodies++; },gpui::CAPACITY) && !bodies && candidate.number==70 &&
        queued(&f.app)==gpui::LIMIT && !f.app.reserved_creations && f.app.live_entities==live && !f.app.active_scopes && !depth(&f.app),
        "Full creation queue rejects before body/transfer and cancels private construction admission");
    Reservation pending=associated::reserve_entity{Value}(f.origin,&f.store)!!;
    Entity inserted=associated::@insert_entity{Value}(f.origin,&f.store,&pending,&candidate; Construction model) { bodies++; }!!;
    check(bodies==1 && !pending.store && !candidate.number && queued(&f.app)==gpui::LIMIT,"Reserved insertion does not need creation queue capacity"); inserted.release()!!;
    uint before=calls; f.app.discard_created()!!; check(!queued(&f.app) && calls==before,"Explicit discard drops full queue without observer delivery");
    filler.close()!!; f.close(); mem::free(f);
}
fn void publication_failure()
{
    Fixture* f=mem::new(Fixture); f.init(); Store[] stores=mem::new_array(Store,4); Entity[] owners=mem::new_array(Entity,256);
    foreach (&store : stores) store.init(&f.app)!!;
    f.b.@update(&f.app; windows::Context outer)
    { for (uint i=0;i<256;i++) owners[i]=stores[i/64].new({i})!!; }!!;
    Value candidate={80}; uint live=f.app.live_entities; bodies=0;
    check(@fault_is(associated::@new{Value}(f.origin,&f.store,&candidate; Construction model) { bodies++; candidate.number=81; },gpui::CAPACITY) &&
        bodies==1 && candidate.number==81 && !queued(&f.app) && !f.app.reserved_creations && f.app.live_entities==live && !f.app.active_scopes && !depth(&f.app),
        "Entered publication failure propagates once without App-only retry, transfer or queued creation");
    owners[0].release()!!;
    Entity made=associated::@new{Value}(f.origin,&f.store,&candidate; Construction model) { bodies++; }!!;
    check(bodies==2 && !candidate.number && made.read(&f.app)!!.number==81 && route_is(&f.app,made,f.a),"Explicit caller retry uses freed route capacity and preserved candidate"); drain(f,&made,f.a);
    for (uint i=1;i<256;i++) owners[i].release()!!;
    foreach (&store : stores) store.close()!!;
    mem::free(owners); mem::free(stores); f.close(); mem::free(f);
}
fn void run()
{
    routing(); closed_registration(); faults_and_entry_admission(); owned_and_reserved(); queue_admission(); publication_failure();
    io::printn("Window AppContext V187 passed: fresh associated entry, ambient fallback, closed/reused registration, one-shot faults, Created/insert ownership and queue admission");
}

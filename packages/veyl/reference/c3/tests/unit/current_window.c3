// V180: current-window identities, synchronous publication and commit ordering.
// Synthetic CPU retained windows only; no native window/input qualification.
module current_window_checks;
import gpui @public, gpui::entity @public, gpui::app_context @public, gpui::globals;
import ui, ui::elements, ui::view, ui::views, ui::windows @public, ownership, std::io, libc;
alias entity=module gpui::entity;
alias facade=module gpui::app_context;
alias windows=module ui::windows;
alias view=module ui::view;
alias views=module ui::views;
alias el=module ui::elements;
struct Item { uint number; }
struct Payload { bool live; }
struct Setting { uint number; }
alias Store=entity::Store{Item};
alias Entity=entity::Entity{Item};
alias Reservation=entity::Reservation{Item};
alias Context=entity::Context{Item};
struct Trace { Store* store; Entity created; Entity* retire; bool make,fail; uint renders; }
struct Root { Trace* trace; entity::WeakEntity{Item} watched; bool read; }
struct Fixture
{
    gpui::App app; Store items; entity::Store{Root} roots;
    Entity watched; entity::Entity{Root} ra,rb;
    view::View{Root} va,vb; views::Registry erased; windows::Registry windows;
    Trace a_trace,b_trace; windows::AnyWindowHandle a,b;
}
excuse { EXPECTED_FAULT }
uint bodies,origin_evaluations,id_evaluations,drops;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("CURRENT WINDOW V180 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn gpui::App* counted(gpui::App* app) { origin_evaluations++; return app; }
fn gpui::EntityId counted_id(gpui::EntityId id) { id_evaluations++; return id; }
fn void Payload.dispose(&self) { if (self.live) drops++; *self={}; }
fn void? render_root(entity::Context{Root} context,el::ComposeContext builder)
{
    Root value=context.read()!; value.trace.renders++;
    if (value.read) (void)value.watched.read(builder.app()!)!;
    if (value.trace.retire)
    { Entity* target=value.trace.retire; value.trace.retire=null; target.release()!; }
    if (value.trace.make)
    {
        value.trace.make=false;
        value.trace.created=value.trace.store.new({99})!;
    }
    if (value.trace.fail) return EXPECTED_FAULT~;
}
fn void Fixture.init(&self)
{
    self.app.init()!!; self.items.init(&self.app)!!; self.roots.init(&self.app)!!;
    self.erased.init(&self.app)!!; self.windows.init(&self.app)!!;
    self.watched=self.items.new({1})!!;
    self.a_trace.store=&self.items; self.b_trace.store=&self.items;
    entity::WeakEntity{Item} weak=self.watched.downgrade()!!;
    self.ra=self.roots.new({&self.a_trace,weak,true})!!; self.rb=self.roots.new({&self.b_trace,weak,true})!!;
    self.va=view::clone_entity{Root}(&self.app,self.ra,&render_root)!!; self.vb=view::clone_entity{Root}(&self.app,self.rb,&render_root)!!;
    views::AnyView prepared=view::erase_clone{Root}(&self.erased,self.va)!!; self.a=self.windows.create(&prepared)!!;
    prepared=view::erase_clone{Root}(&self.erased,self.vb)!!; self.b=self.windows.create(&prepared)!!;
}
fn void Fixture.close(&self)
{
    self.windows.remove_all()!!; self.windows.close()!!;
    self.va.release()!!; self.vb.release()!!; self.erased.close()!!; self.ra.release()!!; self.rb.release()!!;
    if (self.a_trace.created.store) self.a_trace.created.release()!!;
    if (self.b_trace.created.store) self.b_trace.created.release()!!;
    if (self.watched.store) self.watched.release()!!;
    self.items.close()!!; self.roots.close()!!; self.app.close()!!;
}
fn uint route_count(gpui::App* app)
{
    if (!app.current_windows) return 0;
    uint count; foreach (entry : app.current_windows.entries) if (entry.live) count++;
    return count;
}
fn uint held_count(gpui::App* app)
{
    if (!app.current_windows) return 0;
    uint count; foreach (entry : app.current_windows.entries) if (entry.held) count++;
    return count;
}
fn bool routed(gpui::App* app,gpui::EntityId id,windows::AnyWindowHandle expected)
{
    return facade::@with_window{Item}(app,id; windows::Context window)
    { bodies++; check(window.info()!!.id.equals(expected.id),"Direct route resolves exact expected retained window"); }!!;
}
fn void render_order_and_retirement()
{
    Fixture* f=mem::new(Fixture); f.init(); gpui::EntityId id=f.watched.id(&f.app)!!; bodies=0;
    check(!routed(&f.app,id,{}) && !routed(&f.app,{},{}),"Unrendered entity without creation window and zero identity are absent");
    windows::access(f.a)!!.dependencies={.entity_count=1}; windows::access(f.a)!!.dependencies.entities[0]=id;
    check(!routed(&f.app,id,{}),"Retained dependency-list contents are never a substitute for the direct current map"); windows::access(f.a)!!.dependencies={};
    check(f.a.render()!! && routed(&f.app,id,f.a),"First successful captured reference publishes the first current window");
    check(f.b.render()!! && routed(&f.app,id,f.b),"Later successful captured reference replaces current window directly");
    check(!f.a.render()!! && routed(&f.app,id,f.b),"Skipped clean frame never changes current render order");
    f.a_trace.fail=true; f.a.refresh()!!;
    check(@fault_is(f.a.render(),EXPECTED_FAULT) && routed(&f.app,id,f.b) && !held_count(&f.app) && !f.app.current_windows.depth,
        "Failed render preserves earlier current route and releases all active/prepared routing state");
    f.a_trace.fail=false; check(f.a.render()!! && routed(&f.app,id,f.a),"Successful retry becomes the most recent render");
    f.b.refresh()!!; check(f.b.render()!! && routed(&f.app,id,f.b),"Reverse explicit render order is independent of registry slot order");
    views::AnyView changed=view::erase_clone{Root}(&f.erased,f.va)!!; f.b=f.b.replace_root(&changed)!!;
    check(facade::@with_window{Item}(&f.app,id; windows::Context target)
        { check(target.info()!!.root.equals(f.ra.id(&f.app)!!),"Direct lookup sees current replacement root instead of cached view metadata"); }!!,
        "Replacing a root preserves the checked current window identity");
    changed=view::erase_clone{Root}(&f.erased,f.vb)!!; f.b=f.b.replace_root(&changed)!!;
    windows::WindowId old=f.b.id; f.b.remove()!!;
    check(!routed(&f.app,id,{}),"Closing newest association never falls back to older retained dependency lists");
    views::AnyView prepared=view::erase_clone{Root}(&f.erased,f.vb)!!; f.b=f.windows.create(&prepared)!!;
    check(f.b.id.slot==old.slot && f.b.id.generation!=old.generation && !routed(&f.app,id,{}),"Reused window slot cannot revive retired current identity");
    check(f.b.render()!! && routed(&f.app,id,f.b),"Fresh successful reference admits the replacement window generation");
    f.watched.release()!!;
    check(!routed(&f.app,id,{}),"Entity retirement removes the current route without retaining an entity lease");
    Entity replacement=f.items.new({3})!!; gpui::EntityId fresh=replacement.id(&f.app)!!;
    check(fresh.slot==id.slot && fresh.generation!=id.generation && !routed(&f.app,fresh,{}) && !routed(&f.app,id,{}),
        "Entity slot reuse cannot inherit either old entity or current-window generation"); replacement.release()!!;
    f.close(); mem::free(f);
}
fn void? lookup_exit(gpui::App* app,gpui::EntityId id,windows::Context* saved,bool fail)
{
    (void)facade::@with_window{Item}(app,id; windows::Context window)
    { *saved=window; if (fail) return EXPECTED_FAULT~; return; }!;
    bodies++;
}
fn void publication_and_nesting()
{
    Fixture* f=mem::new(Fixture); f.init(); Entity seeded,nested,after; Reservation pending; gpui::EntityId reserved_id;
    facade::@update_window{Item}(&f.app,f.a; windows::Context a)
    {
        seeded=f.items.new({2})!!;
        pending=f.items.reserve()!!; reserved_id=pending.id()!!;
        check(!gpui::lookup_current_window(&f.app,reserved_id)!!.owner,"Unfinished reservations are never creation-associated");
        check(gpui::same_window_route(gpui::lookup_current_window(&f.app,seeded.id(&f.app)!!)!!,windows::window_route(f.a)),
            "Successful creation seeds synchronously before first render");
        facade::@update_window{Item}(a,f.b; windows::Context b) { nested=f.items.new({3})!!; }!!;
        after=f.items.new({4})!!;
        uint previous=bodies;
        check(!facade::@with_window{Item}(a,seeded.id(&f.app)!!; windows::Context busy) { bodies++; }!! && bodies==previous,
            "Current associated window already borrowed returns false without a callback");
    }!!;
    check(routed(&f.app,seeded.id(&f.app)!!,f.a) && routed(&f.app,nested.id(&f.app)!!,f.b) && routed(&f.app,after.id(&f.app)!!,f.a),
        "Nested active routes restore the outer creation window");
    facade::@update_window{Item}(&f.app,f.b; windows::Context window)
    { Entity inserted=f.items.insert(&pending,{5})!!; check(inserted.id(&f.app)!!.equals(reserved_id),"Reserved publication keeps entity identity"); seeded.release()!!; seeded=inserted; }!!;
    check(routed(&f.app,reserved_id,f.b),"Reservation seeds at successful insertion window rather than reservation time");
    seeded.@read(&f.app; Context origin)
    { check(facade::@with_window{Item}(origin,reserved_id; windows::Context target) { (void)target.info()!!; }!!,"Entity context is a checked common lookup origin"); }!!;
    gpui::globals::set{Setting}(&f.app,{1})!!;
    gpui::globals::@read{Setting}(&f.app; gpui::globals::Context{Setting} origin)
    { check(facade::@with_window{Item}(origin,reserved_id; windows::Context target) { (void)target.info()!!; }!!,"Global context is a checked common lookup origin"); }!!;
    Reservation construction=f.items.reserve()!!; Item candidate={7};
    Entity made=construction.@construct(&candidate; entity::Construction{Item} origin)
    { check(facade::@with_window{Item}(origin,reserved_id; windows::Context target) { (void)target.info()!!; }!!,"Construction context is a checked common lookup origin"); }!!;
    check(!routed(&f.app,made.id(&f.app)!!,{}),"Temporary lookup inside constructor never leaks a publication window into its caller"); made.release()!!;
    origin_evaluations=id_evaluations=0;
    check(facade::@with_window{Item}(counted(&f.app),counted_id(nested.id(&f.app)!!); windows::Context window)
        { check(window.info()!!.id.equals(f.b.id),"Counted lookup uses its original source identities"); }!! && origin_evaluations==1 && id_evaluations==1,
        "Common lookup evaluates origin and entity expressions once");
    windows::Context saved; bodies=0;
    lookup_exit(&f.app,nested.id(&f.app)!!,&saved,false)!!;
    check(!bodies && @fault_is(saved.info(),windows::STALE_WINDOW_SCOPE) && !f.app.current_windows.depth,"Ordinary callback return restores active route and expires scope");
    check(@fault_is(lookup_exit(&f.app,nested.id(&f.app)!!,&saved,true),EXPECTED_FAULT) && !f.app.current_windows.depth &&
        @fault_is(saved.info(),windows::STALE_WINDOW_SCOPE),"Callback fault propagates and restores active route/scope");
    f.a_trace.make=true; f.a_trace.fail=true;
    check(@fault_is(f.a.render(),EXPECTED_FAULT) && f.a_trace.created.store && routed(&f.app,f.a_trace.created.id(&f.app)!!,f.a),
        "Separately successful synchronous creation survives a failed surrounding render");
    Entity outside=f.items.new({6})!!;
    check(!routed(&f.app,outside.id(&f.app)!!,{}),"Failed render leaves no active creation window behind"); outside.release()!!;
    f.a_trace.fail=false;
    // A model created while A is active is later explicitly captured by B.
    f.rb.@update(&f.app; entity::Context{Root} model)
    { Root value=model.read()!!; value.watched=after.downgrade()!!; model.set(value)!!; }!!;
    check(f.b.render()!! && routed(&f.app,after.id(&f.app)!!,f.b),"A successful render can update an existing creation seed from another window");
    seeded.release()!!; nested.release()!!; after.release()!!;
    f.close(); mem::free(f);
}
fn void capture_retirement()
{
    Fixture* f=mem::new(Fixture); f.init(); gpui::EntityId retired=f.watched.id(&f.app)!!;
    f.a_trace.retire=&f.watched;
    check(f.a.render()!! && !routed(&f.app,retired,{}) && route_count(&f.app)==1,
        "Referenced entity retired during rendering is not resurrected when captured routes publish");
    Entity late;
    facade::@update_window{Item}(&f.app,f.b; windows::Context window) { late=f.items.new({4})!!; }!!;
    gpui::EntityId id=late.id(&f.app)!!;
    facade::@update_window{Item}(&f.app,f.a; windows::Context window)
    {
        f.app.capture={.active=true,.recording=true};
        late.@read(&f.app; Context model) { (void)model.read()!!; }!!;
        gpui::WindowRouteBatch* batch=gpui::prepare_render_window_routes(&f.app,windows::window_route(f.a))!!;
        check(held_count(&f.app)==1 && gpui::same_window_route(gpui::lookup_current_window(&f.app,id)!!,windows::window_route(f.b)),
            "Prepared render holds preserve old live association until commit");
        late.release()!!;
        gpui::publish_render_window_routes(&f.app,batch); gpui::discard_render_window_routes(&f.app,batch); f.app.capture={};
    }!!;
    check(!routed(&f.app,id,{}) && !held_count(&f.app),"Entity retired during commit cleanup cannot be republished by a prepared route batch");
    f.close(); mem::free(f);
}
fn void capacity_and_transfer()
{
    Fixture* f=mem::new(Fixture); f.init();
    Store[] stores=mem::new_array(Store,4); Entity[] owners=mem::new_array(Entity,256);
    foreach (&store : stores) store.init(&f.app)!!;
    facade::@update_window{Item}(&f.app,f.a; windows::Context window)
    { for (uint i=0;i<256;i++) owners[i]=stores[i/64].new({i})!!; }!!;
    check(route_count(&f.app)==256 && !held_count(&f.app),"Inclusive256 current associations use bounded heap state");
    drops=0; entity::Store{Payload} payloads; payloads.init(&f.app)!!; Payload payload={true};
    Reservation pending=f.items.reserve()!!; gpui::EntityId id=pending.id()!!;
    entity::Reservation{Payload} owned_pending=payloads.reserve()!!; gpui::EntityId owned_id=owned_pending.id()!!;
    uint live=f.app.live_entities;
    facade::@update_window{Item}(&f.app,f.b; windows::Context window)
    {
        check(@fault_is(f.items.new({2}),gpui::CAPACITY) && f.app.live_entities==live,"Map capacity preflight rejects copied entity creation before admission");
        check(@fault_is(payloads.adopt(&payload),gpui::CAPACITY) && payload.live && !drops,"Map capacity rejects resource adoption before source transfer");
        check(@fault_is(payloads.insert_adopt(&owned_pending,&payload),gpui::CAPACITY) && payload.live && !drops && owned_pending.id()!!.equals(owned_id),
            "Map capacity rejects reserved owned insertion before consuming caller resource or reservation");
        check(@fault_is(f.items.insert(&pending,{3}),gpui::CAPACITY) && pending.id()!!.equals(id),"Failed reserved publication preserves caller reservation");
        Item candidate={4};
        check(@fault_is(pending.@construct(&candidate; entity::Construction{Item} construction) { candidate.number=5; },gpui::CAPACITY) &&
            candidate.number==5 && pending.id()!!.equals(id) && !held_count(&f.app),"Construction capacity failure leaves candidate and reservation explicit and unpublished");
    }!!;
    f.a.refresh()!!;
    check(@fault_is(f.a.render(),gpui::CAPACITY) && route_count(&f.app)==256 && !held_count(&f.app) && !f.app.current_windows.depth,
        "Render route staging overflow happens before frame commit and preserves admitted routes");
    owners[0].release()!!;
    facade::@update_window{Item}(&f.app,f.b; windows::Context window)
    { Entity published=f.items.insert(&pending,{6})!!; check(published.id(&f.app)!!.equals(id),"Freed association capacity permits reservation retry"); published.release()!!; }!!;
    owned_pending.cancel()!!; payload.dispose(); payloads.close()!!;
    for (uint i=1;i<owners.len;i++) owners[i].release()!!;
    foreach (&store : stores) store.close()!!;
    mem::free(owners); mem::free(stores);
    check(!route_count(&f.app) && f.a.render()!!,"Retired capacity frees all entries and original frame remains retryable");
    // A full entity object table fails after route preflight; its hold rolls back.
    Store full; full.init(&f.app)!!; Entity[64] objects;
    foreach (&value : objects) *value=full.new({0})!!;
    uint before=route_count(&f.app);
    facade::@update_window{Item}(&f.app,f.a; windows::Context window)
    { check(@fault_is(full.new({0}),ownership::CAPACITY) && route_count(&f.app)==before && !held_count(&f.app),"Entity registry failure cancels preflight route hold"); }!!;
    foreach (&value : objects) value.release()!!; full.close()!!;
    f.close(); mem::free(f);
}
fn void guards_and_route_stack()
{
    Fixture* f=mem::new(Fixture); f.init(); Fixture* other=mem::new(Fixture); other.init();
    check(f.a.render()!!,"Guard fixture captures a current window"); gpui::EntityId id=f.watched.id(&f.app)!!; bodies=0;
    check(!routed(&other.app,id,{}),"Copied cross-App entity identity has no current association");
    gpui::App moved=f.app;
    check(@fault_is(facade::@with_window{Item}(&moved,id; windows::Context window) { bodies++; },gpui::APP_MOVED) && !bodies,"Moved App rejects before direct map lookup");
    uint thread=f.app.thread; f.app.thread++;
    check(@fault_is(facade::@with_window{Item}(&f.app,id; windows::Context window) { bodies++; },gpui::WRONG_THREAD) && !bodies,"Current window lookup keeps optimized thread guard"); f.app.thread=thread;
    Context stale;
    f.watched.@read(&f.app; Context scope) { stale=scope; }!!;
    check(@fault_is(facade::@with_window{Item}(stale,id; windows::Context window) { bodies++; },gpui::STALE_CONTEXT) && !bodies,"Stale origin rejects before route target callback");
    windows::access(f.a)!!.desktop_busy=true;
    check(!routed(&f.app,id,{}) && !bodies,"Temporarily busy desktop window returns false without callback"); windows::access(f.a)!!.desktop_busy=false;
    f.windows.mutating=true;
    check(!routed(&f.app,id,{}) && !bodies,"Registry mutation returns false without admitting a current-window callback"); f.windows.mutating=false;
    gpui::WindowRouteScope[gpui::LIMIT] scopes;
    for (uint i=0;i<gpui::LIMIT;i++) scopes[i]=gpui::push_window_route(&f.app,windows::window_route(f.a))!!;
    ulong serial=windows::access(f.b)!!.serial;
    check(@fault_is(facade::@update_window{Item}(&f.app,f.b; windows::Context window) { bodies++; },gpui::CAPACITY) &&
        !bodies && windows::access(f.b)!!.serial==serial,"Active route capacity rejects target scope before body or serial mutation");
    for (uint i=gpui::LIMIT;i>0;i--) gpui::pop_window_route(scopes[i-1]);
    check(!f.app.current_windows.depth && routed(&f.app,id,f.a),"Active route stack remains usable after bounded overflow");
    facade::@with_window{Item}(&f.app,id; windows::Context window) { window.remove_window()!!; }!!;
    check(!f.app.current_windows.depth && !routed(&f.app,id,{}),"Route stack cleanup precedes requested target removal");
    other.close(); mem::free(other); f.close();
    check(@fault_is(facade::@with_window{Item}(&f.app,id; windows::Context window) { bodies++; },gpui::APP_CLOSED),"Closed App rejects before released route state"); mem::free(f);
}
fn void run()
{
    render_order_and_retirement(); publication_and_nesting(); capture_retirement(); capacity_and_transfer(); guards_and_route_stack();
    io::printn("Current window V180 passed: direct bounded routes, committed order, synchronous publication, retirement, checked scopes and atomic capacity");
}

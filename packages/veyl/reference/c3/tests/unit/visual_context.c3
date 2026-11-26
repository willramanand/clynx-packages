// V181: explicit associated scopes and target-current visual operations.
// CPU retained windows only; no OS window/input/focus injection.
module visual_context_checks;
import gpui @public, gpui::entity @public, gpui::app_context @public, ui::visual_context @public;
import ui, ui::elements, ui::view, ui::views, ui::windows @public, ui::window @public, ownership, std::io, libc;
alias entity=module gpui::entity;
alias visual=module ui::visual_context;
alias common=module gpui::app_context;
alias windows=module ui::windows;
alias view=module ui::view;
alias views=module ui::views;
alias el=module ui::elements;
struct Value { uint number; gpui::WeakFocusHandle focus; }
struct Owned { uint number; gpui::FocusHandle focus; bool live; }
alias Store=entity::Store{Value};
alias Entity=entity::Entity{Value};
alias Context=entity::Context{Value};
alias Construction=entity::Construction{Value};
alias OwnedStore=entity::Store{Owned};
alias OwnedEntity=entity::Entity{Owned};
alias OwnedConstruction=entity::Construction{Owned};
struct Fixture
{
    gpui::App app; Store store; views::Registry erased;
    windows::Registry* a_registry; windows::Registry* b_registry;
    Entity a_model,b_model; view::View{Value} a_view,b_view;
    windows::AnyWindowHandle a,b; windows::VisualOrigin origin;
    gpui::FocusHandle a_focus,b_focus;
}
excuse { EXPECTED_FAULT }
uint bodies,evaluations,target_evaluations,projections,drops;
bool projection_failure;
OwnedEntity* retiring;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("VISUAL CONTEXT V181 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn windows::VisualOrigin counted(windows::VisualOrigin origin) { evaluations++; return origin; }
fn Entity counted_target(Entity target) { target_evaluations++; return target; }
fn gpui::WeakFocusHandle? Value.focus_handle_weak(&self)
{ projections++; if (projection_failure) return EXPECTED_FAULT~; return self.focus; }
fn gpui::WeakFocusHandle? Owned.focus_handle_weak(&self)
{
    projections++; gpui::WeakFocusHandle weak=self.focus.downgrade()!;
    if (retiring) { OwnedEntity* last=retiring; retiring=null; last.release()!; }
    return weak;
}
fn void Owned.dispose(&self)
{ if (self.live) { drops++; self.focus.dispose(); } *self={}; }
fn Owned owned(Fixture* fixture,uint number)
{ return {number,fixture.a_focus.clone()!!,true}; }
fn void? render_value(Context context,el::ComposeContext builder)
{
    Value value=context.read()!;
    el::Node scope=builder.add(el::box((el::Key)3,20).column(0,0).focus_scope())!;
    if (value.focus.app)
    {
        gpui::FocusHandle focus=value.focus.upgrade()!; defer focus.release()!!;
        (void)builder.child(scope,el::box((el::Key)4,10).width(el::px(10)).track_focus(focus))!;
    }
}
fn void? render_owned(entity::Context{Owned} context,el::ComposeContext builder) { }
fn void Fixture.init(&self)
{
    self.app.init()!!; self.store.init(&self.app)!!; self.erased.init(&self.app)!!;
    self.a_registry=mem::new(windows::Registry); self.b_registry=mem::new(windows::Registry);
    self.a_registry.init(&self.app)!!; self.b_registry.init(&self.app)!!;
    self.a_focus=self.app.focus_handle()!!; self.b_focus=self.app.focus_handle()!!;
    self.a_model=self.store.new({1,self.a_focus.downgrade()!!})!!;
    self.b_model=self.store.new({2,self.b_focus.downgrade()!!})!!;
    self.a_view=view::clone_entity{Value}(&self.app,self.a_model,&render_value)!!;
    self.b_view=view::clone_entity{Value}(&self.app,self.b_model,&render_value)!!;
    views::AnyView prepared=view::erase_clone{Value}(&self.erased,self.a_view)!!; self.a=self.a_registry.create(&prepared)!!;
    prepared=view::erase_clone{Value}(&self.erased,self.b_view)!!; self.b=self.b_registry.create(&prepared)!!;
    self.origin=windows::visual_origin(&self.app,self.a)!!;
}
fn void Fixture.close(&self)
{
    if (self.a_registry) { self.a_registry.remove_all()!!; self.a_registry.close()!!; mem::free(self.a_registry); self.a_registry=null; }
    if (self.b_registry) { self.b_registry.remove_all()!!; self.b_registry.close()!!; mem::free(self.b_registry); self.b_registry=null; }
    self.app.discard_created()!!;
    self.a_view.release()!!; self.b_view.release()!!; self.erased.close()!!;
    self.a_model.release()!!; self.b_model.release()!!; self.store.close()!!;
    self.a_focus.release()!!; self.b_focus.release()!!; self.app.close()!!;
}
fn uint owners(Entity value)
{ return value.pin.registry.slots[value.pin.registry.leases[value.pin.lease-1].slot].strong; }
fn bool routed(gpui::App* app,Entity target,windows::AnyWindowHandle expected)
{
    return common::@with_window{Value}(app,target.id(app)!!; windows::Context window)
    { check(window.info()!!.id.equals(expected.id),"Created model has the intended explicit window association"); }!!;
}
fn void origin_and_target_routing()
{
    Fixture* f=mem::new(Fixture); f.init(); Entity target; Entity absent=f.store.new({3,{}})!!;
    f.b.@update(&f.app; windows::Context window) { target=f.store.new({8,{}})!!; }!!;
    check(visual::window_handle{Value}(f.origin)!!.id.equals(f.a.id),"Stable associated getter returns A independently of target route B");
    evaluations=target_evaluations=bodies=0; uint count=owners(target);
    visual::@update_window_entity{Value}(counted(f.origin),counted_target(target); Context model,windows::Context window)
    { bodies++; check(window.info()!!.id.equals(f.b.id),"Arbitrary entity update selects target current B instead of associated A"); model.set({9,{}})!!; }!!;
    check(evaluations==1 && target_evaluations==1 && bodies==1 && owners(target)==count && target.read(&f.app)!!.number==9 && f.b_model.read(&f.app)!!.number==2,
        "Visual update evaluates once, updates arbitrary target rather than root, and releases its temporary owner");
    bodies=0;
    check(@fault_is(visual::@update_window_entity{Value}(f.origin,absent; Context model,windows::Context window) { bodies++; },windows::NO_CURRENT_WINDOW) && !bodies,
        "Unassociated entity faults without associated-window fallback or body");
    check(f.a.render()!!,"Associated root has an explicit committed current route before busy lookup");
    f.a.@update(&f.app; windows::Context a)
    {
        check(visual::window_handle{Value}(a)!!.id.equals(f.a.id),"Scoped associated getter checks current authority");
        visual::@update_window_entity{Value}(a,target; Context model,windows::Context selected)
        { check(selected.info()!!.id.equals(f.b.id),"Scoped associated A can update target current B"); }!!;
        check(@fault_is(visual::@update_window_entity{Value}(a,f.a_model; Context model,windows::Context selected) { bodies++; },windows::NO_CURRENT_WINDOW) && !bodies,
            "Target routing does not reuse an already borrowed associated record");
    }!!;
    windows::VisualOrigin saved=f.origin; windows::AnyWindowHandle old=f.a;
    uint registration=f.a_registry.sink;
    f.a.remove()!!; f.a_registry.close()!!; mem::free(f.a_registry); f.a_registry=null;
    check(saved.app()!!==&f.app && @fault_is(saved.window_handle(),windows::STALE_WINDOW),"Closed/freed associated registry is resolved through registration before any old pointer access");
    visual::@update_window_entity{Value}(saved,target; Context model,windows::Context selected)
    { check(selected.info()!!.id.equals(f.b.id),"Target B update remains valid after associated A registry is freed"); }!!;
    f.a_registry=mem::new(windows::Registry); f.a_registry.init(&f.app)!!;
    views::AnyView prepared=view::erase_clone{Value}(&f.erased,f.a_view)!!; f.a=f.a_registry.create(&prepared)!!;
    check(f.a_registry.sink==registration && f.a.id.registry!=old.id.registry && @fault_is(saved.window_handle(),windows::STALE_WINDOW),
        "Reused registration slot cannot redirect a saved associated origin");
    check(@fault_is(windows::visual_origin(&f.app,old),windows::STALE_WINDOW),"Constructing from an old freed handle uses live registration identity checks");
    f.origin=windows::visual_origin(&f.app,f.a)!!;
    target.release()!!; absent.release()!!; f.close();
    check(@fault_is(saved.app(),gpui::APP_CLOSED),"Parent App closure is checked before registration lookup"); mem::free(f);
}
fn Entity? failed_new(Fixture* f,Value* source)
{
    return visual::@new_window_entity{Value}(f.origin,&f.store,source; Construction model,windows::Context window)
    { source.number=22; return EXPECTED_FAULT~; };
}
fn void? early_new(Fixture* f,Value* source)
{
    (void)visual::@new_window_entity{Value}(f.origin,&f.store,source; Construction model,windows::Context window)
    { source.number=23; return; }!;
}
fn void construction_and_authority()
{
    Fixture* f=mem::new(Fixture); f.init(); Value candidate={4,{}}; Construction stale; windows::Context stale_window;
    Entity made=visual::@new_window_entity{Value}(f.origin,&f.store,&candidate; Construction model,windows::Context window)
    { stale=model; stale_window=window; check(window.info()!!.id.equals(f.a.id),"Fresh visual construction enters associated A"); }!!;
    check(!candidate.number && routed(&f.app,made,f.a) && @fault_is(stale.id(),gpui::STALE_CONTEXT) && @fault_is(stale_window.info(),windows::STALE_WINDOW_SCOPE),
        "Fresh construction publishes explicit owner, seeds A and expires both scope values"); made.release()!!;
    candidate={5,{}}; uint live=f.app.live_entities;
    check(@fault_is(failed_new(f,&candidate),EXPECTED_FAULT) && candidate.number==22 && f.app.live_entities==live && !f.app.current_windows.depth,
        "Failed constructor preserves caller edits and cancels its private reservation and active route");
    early_new(f,&candidate)!!;
    check(candidate.number==23 && f.app.live_entities==live && !f.app.active_scopes,"Ordinary constructor return cancels unpublished private identity");
    Entity a_made,b_made; windows::VisualOrigin derived; windows::Context expired;
    f.a.@update(&f.app; windows::Context a)
    {
        derived=a.visual_origin()!!; expired=a;
        bodies=0; Value refused={7,{}};
        check(@fault_is(visual::@new_window_entity{Value}(f.origin,&f.store,&refused; Construction model,windows::Context window) { bodies++; },windows::WINDOW_BUSY) &&
            !bodies && refused.number==7,"Copied origin cannot silently reuse a matching already active record");
        f.b.@update(&f.app; windows::Context b)
        {
            Value source={8,{}};
            a_made=visual::@new_window_entity{Value}(a,&f.store,&source; Construction model,windows::Context window)
            { check(window.info()!!.id.equals(f.a.id),"Supplied A context reuses only its checked authority inside nested B"); }!!;
            check(gpui::same_window_route(gpui::active_window_route(&f.app),windows::window_route(f.b)),"Associated operation restores the unrelated active B route");
            b_made=f.store.new({9,{}})!!;
        }!!;
        check(a.app()!!==&f.app,"Reused scoped authority remains owned by its enclosing caller");
    }!!;
    check(routed(&f.app,a_made,f.a) && routed(&f.app,b_made,f.b) && !f.app.current_windows.depth,"Associated override seeds A without stealing B or leaking an active route");
    check(derived.window_handle()!!.id.equals(f.a.id) && @fault_is(expired.visual_origin(),windows::STALE_WINDOW_SCOPE),
        "Copied origin outlives its creating scope as checked identity while saved borrowed context expires");
    a_made.release()!!; b_made.release()!!; f.close(); mem::free(f);
}
fn OwnedEntity? failed_replace(Fixture* f,OwnedStore* store,Owned* source)
{
    return visual::@replace_root_view{Owned}(f.origin,store,source,&render_owned; OwnedConstruction model,windows::Context window)
    { source.number=31; return EXPECTED_FAULT~; };
}
fn void? early_replace(Fixture* f,OwnedStore* store,Owned* source)
{
    (void)visual::@replace_root_view{Owned}(f.origin,store,source,&render_owned; OwnedConstruction model,windows::Context window)
    { source.number=32; return; }!;
}
fn void root_staging_and_ownership()
{
    Fixture* f=mem::new(Fixture); f.init(); OwnedStore resources; resources.init(&f.app)!!;
    drops=0; Owned source=owned(f,4); gpui::EntityId old=f.a.info()!!.root; uint live=f.app.live_entities;
    check(@fault_is(failed_replace(f,&resources,&source),EXPECTED_FAULT) && source.live && source.number==31 && !drops && f.a.info()!!.root.equals(old) && f.app.live_entities==live,
        "Failed staged replacement retains old root, private cleanup and caller-owned candidate edits");
    early_replace(f,&resources,&source)!!;
    check(source.live && source.number==32 && !drops && f.a.info()!!.root.equals(old) && f.app.live_entities==live,"Ordinary replacement return cleans staged owners without consuming candidate");
    f.a.@update(&f.app; windows::Context a)
    {
        bodies=0;
        check(@fault_is(visual::@replace_root_view{Owned}(f.origin,&resources,&source,&render_owned; OwnedConstruction model,windows::Context window) { bodies++; },windows::WINDOW_BUSY) &&
            !bodies && source.live && !drops,"Copied origin replacement cannot borrow matching active scope authority");
    }!!;
    bodies=0; views::AnyView[62] full;
    foreach (&entry : full) *entry=view::erase_clone{Value}(&f.erased,f.a_view)!!;
    check(@fault_is(visual::@replace_root_view{Owned}(f.origin,&resources,&source,&render_owned; OwnedConstruction model,windows::Context window) { bodies++; },ownership::CAPACITY) &&
        !bodies && source.live && !drops && f.a.info()!!.root.equals(old) && f.app.live_entities==live,
        "Erasure capacity pre-admission fails before callback/source transfer and releases reserved entity clone");
    foreach (&entry : full) entry.release()!!;
    Owned primary=owned(f,5); OwnedEntity kept=resources.adopt(&primary)!!;
    OwnedEntity[254] leases; foreach (&entry : leases) *entry=kept.clone()!!;
    check(@fault_is(visual::@replace_root_view{Owned}(f.origin,&resources,&source,&render_owned; OwnedConstruction model,windows::Context window) { bodies++; },ownership::CAPACITY) &&
        !bodies && source.live && !drops && f.a.info()!!.root.equals(old),"Extra entity owner failure rolls back pre-staged replacement before consuming source");
    foreach (&entry : leases) entry.release()!!; kept.release()!!; check(drops==1,"Unrelated retained owned model disposes once after lease cleanup");
    OwnedEntity result;
    ui::window::WindowHandle{Value} old_typed=ui::window::downcast{Value}(f.a)!!;
    f.a.@update(&f.app; windows::Context a)
    {
        result=visual::@replace_root_view{Owned}(a,&resources,&source,&render_owned; OwnedConstruction model,windows::Context window)
        { check(window.info()!!.root.equals(old),"Old root stays installed throughout new-root construction"); }!!;
        check(a.info()!!.root_type==Owned && a.window_handle()!!.state_type==Owned,"Authorized root swap updates current root metadata inside the original scope");
    }!!;
    check(!source.live && f.a.info()!!.root.equals(result.id(&f.app)!!),
        "Installed replacement and returned owner refer to the new entity");
    check(@fault_is(old_typed.entity(&f.app),windows::TYPE_MISMATCH),"Prior typed window handle cannot read a different replacement root type");
    entity::WeakEntity{Owned} weak=result.downgrade()!!; result.release()!!;
    OwnedEntity retained=weak.upgrade()!!; retained.release()!!;
    check(f.origin.window_handle()!!.state_type==Owned && drops==1,"Stable origin refreshes root tag while installed root retains an independent model owner");
    f.a.remove()!!;
    f.app.discard_created()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && drops==2,"Removing installed root releases its independent owner exactly once");
    resources.close()!!; f.close(); mem::free(f);
}
fn void foreign_and_stale_guards()
{
    Fixture* f=mem::new(Fixture); f.init(); Fixture* other=mem::new(Fixture); other.init();
    bodies=0; Value candidate={5,{}};
    check(@fault_is(visual::@update_window_entity{Value}(f.origin,other.a_model; Context model,windows::Context window) { bodies++; },gpui::WRONG_APP) && !bodies,
        "Target update rejects foreign entity provenance before callback");
    check(@fault_is(visual::@new_window_entity{Value}(f.origin,&other.store,&candidate; Construction model,windows::Context window) { bodies++; },gpui::WRONG_APP) &&
        !bodies && candidate.number==5 && !f.app.current_windows.depth,"Foreign construction store preserves candidate and closes fresh window scope");
    uint projected=projections;
    check(@fault_is(visual::focus{Value}(f.origin,other.a_model),gpui::WRONG_APP) && projections==projected,"Foreign focus target rejects before structural projection");
    Entity foreign=f.store.new({6,other.a_focus.downgrade()!!})!!;
    check(@fault_is(visual::focus{Value}(f.origin,foreign),gpui::WRONG_APP),"Projected focus identity must belong to associated App"); foreign.release()!!;
    gpui::FocusHandle transient=f.app.focus_handle()!!; gpui::WeakFocusHandle weak=transient.downgrade()!!; transient.release()!!;
    Entity stale_focus=f.store.new({7,weak})!!;
    check(@fault_is(visual::focus{Value}(f.origin,stale_focus),ownership::STALE_HANDLE) && !f.app.active_scopes,"Stale projected weak identity fails without leaving read scope pins"); stale_focus.release()!!;
    Entity retired=f.store.new({8,{}})!!; Entity borrowed=retired; retired.release()!!;
    check(@fault_is(visual::@update_window_entity{Value}(f.origin,borrowed; Context model,windows::Context window) { bodies++; },ownership::STALE_HANDLE) && !bodies,
        "Stale target entity rejects before window route lookup or callback");
    gpui::App moved=f.app; windows::VisualOrigin moved_origin=f.origin; moved_origin.owner=&moved;
    check(@fault_is(moved_origin.app(),gpui::APP_MOVED),"Copied App storage has no associated-origin authority");
    uint thread=f.app.thread; f.app.thread++;
    check(@fault_is(visual::focus{Value}(f.origin,f.a_model),gpui::WRONG_THREAD) &&
        @fault_is(visual::@new_window_entity{Value}(f.origin,&f.store,&candidate; Construction model,windows::Context window) { bodies++; },gpui::WRONG_THREAD) &&
        !bodies && candidate.number==5,"Visual operations retain optimized thread guards before candidate transfer or callback"); f.app.thread=thread;
    other.close(); mem::free(other); f.close(); mem::free(f);
}
fn void focus_and_guards()
{
    Fixture* f=mem::new(Fixture); f.init(); check(f.a.render()!! && f.b.render()!!,"Focus fixture commits CPU trees");
    projections=0; visual::focus{Value}(f.origin,f.b_model)!!;
    check(projections==1 && f.b_focus.is_focused(&windows::access(f.a)!!.tree)!! && !f.b_focus.is_focused(&windows::access(f.b)!!.tree)!!,
        "Focus projects target state but selects associated A instead of target current B");
    f.a.@update(&f.app; windows::Context a)
    {
        check(@fault_is(visual::focus{Value}(f.origin,f.a_model),windows::WINDOW_BUSY),"Copied origin focus rejects active associated record");
        visual::focus{Value}(a,f.a_model)!!;
    }!!;
    check(f.a_focus.is_focused(&windows::access(f.a)!!.tree)!!,"Supplied checked context reuses associated focus authority");
    el::Key[3] keys={(el::Key)1,(el::Key)2,(el::Key)3};
    el::FocusTrap trap=windows::access(f.a)!!.tree.push_focus_trap(f.a.find(keys[..])!!)!!;
    check(@fault_is(visual::focus{Value}(f.origin,f.b_model),el::FOCUS_TRAPPED) && f.a_focus.is_focused(&windows::access(f.a)!!.tree)!!,"Focus trap failure preserves prior associated focus");
    windows::access(f.a)!!.tree.pop_focus_trap(trap)!!;
    projection_failure=true;
    check(@fault_is(visual::focus{Value}(f.origin,f.a_model),EXPECTED_FAULT) && !f.app.active_scopes && !f.app.current_windows.depth,"Projection fault releases read and window scopes"); projection_failure=false;
    gpui::WeakFocusHandle selected=windows::access(f.a)!!.tree.state.logical_focus;
    gpui::FocusHandle[256] focus_leases; uint free;
    foreach (lease : f.app.focus_state.leases.leases) if (!lease.alive && lease.generation!=ulong::max) free++;
    foreach (&entry : focus_leases[:free]) *entry=f.a_focus.clone()!!;
    check(@fault_is(visual::focus{Value}(f.origin,f.a_model),ownership::CAPACITY) && gpui::same_focus_weak(selected,windows::access(f.a)!!.tree.state.logical_focus),
        "Focus owner upgrade capacity fails before focus mutation"); foreach (&entry : focus_leases[:free]) entry.release()!!;
    OwnedStore owned_models; owned_models.init(&f.app)!!; Owned model={44,f.app.focus_handle()!!,true}; OwnedEntity last=owned_models.adopt(&model)!!;
    gpui::WeakFocusHandle dying;
    last.@read(&f.app; entity::Context{Owned} context) { dying=entity::scoped_data{Owned}(context)!!.value.focus.downgrade()!!; }!!;
    uint prior=drops; retiring=&last; visual::focus{Owned}(f.origin,last)!!;
    check(!last.store && drops==prior+1 && @fault_is(dying.upgrade(),ownership::STALE_HANDLE),"Projection upgrade occurs before releasing the model's final read pin and temporary focus owner releases afterward"); owned_models.close()!!;
    uint thread=f.app.thread; f.app.thread++;
    check(@fault_is(f.origin.app(),gpui::WRONG_THREAD) && @fault_is(visual::window_handle{Value}(f.origin),gpui::WRONG_THREAD),"Visual origin getters retain optimized thread checks"); f.app.thread=thread;
    f.close(); mem::free(f);
}
fn void run()
{
    origin_and_target_routing(); construction_and_authority(); root_staging_and_ownership(); foreign_and_stale_guards(); focus_and_guards();
    io::printn("VisualContext V181 passed: registration-resolved origins, five scoped operations, associated/target routing and explicit staged ownership");
}

module any_view_checks;
import gpui, gpui::entity @public, ui, ui::view, ownership, std::io, libc;
import ui::views @public;
import ui::elements @public;
alias dv=module ui::views;
alias view=module ui::view;
alias entity=module gpui::entity;
alias el=module ui::elements;
excuse { RENDER_FAILED }
struct ModelA { uint height; bool fail; }
struct ModelB { uint height; }
struct Trace { uint drops, renders; bool rendering_seen, recursion_rejected, weak_released; dv::AnyWeakView* drop_weak; }
struct OwnedModel { Trace* trace; bool live; }
dv::AnyView* release_during_render;
dv::AnyWeakView* weak_during_render;
Trace* render_trace;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("ANY VIEW V123 CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void OwnedModel.dispose(&self)
{
    if (self.live)
    {
        self.trace.drops++;
        if (self.trace.drop_weak)
        {
            check(@fault_is(self.trace.drop_weak.upgrade(),ownership::STALE_HANDLE),"Model identity retires before disposer can upgrade weak metadata");
            self.trace.drop_weak.release()!!; self.trace.drop_weak=null; self.trace.weak_released=true;
        }
    }
    *self={};
}
fn void? render_a(entity::Context{ModelA} model, el::ComposeContext context)
{
    ModelA value=model.read()!;
    (void)context.add(el::box((el::Key)7,(float)value.height).width(el::px(20)).bg(ui::rgb(0xff0000)).on_click((ui::Action)1))!;
    if (value.fail) return RENDER_FAILED~;
}
fn void? render_b(entity::Context{ModelB} model, el::ComposeContext context)
{
    ModelB value=model.read()!;
    (void)context.add(el::box((el::Key)7,(float)value.height).width(el::px(20)).bg(ui::rgb(0x00ff00)).on_click((ui::Action)2))!;
}
fn el::Element description(uint key=2) => el::box((el::Key)key,0).height(el::content()).column(0,0);
fn void? draw(el::Tree* tree, dv::AnyView[] values)
{
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,2); el::Frame frame)
    {
        foreach (i,value : values) (void)value.mount(frame,frame.root()!,description((uint)i+2))!;
        frame.finish()!;
    }!;
}
fn el::ElementId first_child(el::Tree* tree)
{
    el::Key[3] path={(el::Key)1,(el::Key)2,(el::Key)7}; return tree.find(path[..])!!;
}
fn void heterogeneous(gpui::App* app)
{
    entity::Store{ModelA} a_store; a_store.init(app)!!;
    entity::Store{ModelB} b_store; b_store.init(app)!!;
    entity::Entity{ModelA} a_model=a_store.new((ModelA){12,false})!!;
    entity::Entity{ModelB} b_model=b_store.new((ModelB){18})!!;
    view::View{ModelA} a=view::adopt{ModelA}(app,&a_model,&render_a)!!;
    view::View{ModelB} b=view::adopt{ModelB}(app,&b_model,&render_b)!!;
    dv::Registry registry; registry.init(app)!!;
    dv::AnyView[2] values;
    values[0]=view::erase_clone{ModelA}(&registry,a)!!;
    values[1]=view::erase{ModelB}(&registry,&b)!!;
    check(!b.entity.store && values[0].entity_type()!! == ModelA && values[1].entity_type()!! == ModelB && values[0].id()!!.equals(a.id(app)!!),"Erasure preserves exact type/entity metadata and explicit source ownership");
    el::Tree tree; tree.init(app)!!;
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,2); el::Frame frame)
    {
        (void)a.mount(frame,frame.root()!!,description())!!; frame.finish()!!;
    }!!;
    el::ElementId first=first_child(&tree); tree.focus(first)!!;
    draw(&tree,values[..])!!;
    check(first_child(&tree).equals(first) && tree.focused()!!.equals(first) && tree.quads()!!.len == 6 && tree.quads()!![0].r == 1 && tree.quads()!![5].g == 1 && tree.hit(11,35)!!.action == (ui::Action)2,
        "Heterogeneous erased views render in order and retain typed view control identity/focus");
    check(@fault_is(view::clone_typed{ModelB}(values[0]),dv::TYPE_MISMATCH) && @fault_is(view::downcast{ModelB}(&values[0]),dv::TYPE_MISMATCH) && values[0].registry == &registry,"Wrong-type downcast rejects before cast and preserves source");
    view::View{ModelA} typed=view::clone_typed{ModelA}(values[0])!!;
    dv::AnyView same=view::erase_clone{ModelA}(&registry,typed)!!;
    check(values[0].same_entity(same)!!,"Independent erasures compare underlying entity identity");
    typed.entity.@update(app; entity::Context{ModelA} model) { model.set((ModelA){22,true})!!; }!!;
    check(@fault_is(draw(&tree,values[..]),RENDER_FAILED) && tree.quads()!![0].height == 12 && tree.focused()!!.equals(first),"Erased renderer fault preserves prior scene/focus and clears render pin");
    check(!values[0].info()!!.rendering,"Failed erased render clears reentrancy guard");
    typed.entity.@update(app; entity::Context{ModelA} model) { model.set((ModelA){22,false})!!; }!!;
    draw(&tree,values[..])!!; check(tree.quads()!![0].height == 22,"Erased view can render again after failure");
    dv::AnyView alias_copy=values[0]; dv::AnyView independent=values[0].clone()!!; alias_copy.release()!!;
    check(@fault_is(values[0].info(),ownership::STALE_HANDLE) && independent.id()!!.equals(a.id(app)!!),"Ordinary AnyView copy aliases lease; explicit clone survives");
    values[0]={}; dv::AnyView moved=independent.take();
    check(!independent.registry,"Erased take clears source");
    view::View{ModelA} consumed=view::downcast{ModelA}(&moved)!!;
    check(!moved.registry && consumed.id(app)!!.equals(a.id(app)!!),"Consuming typed downcast clears erased source after independent typed lease admission");
    entity::Entity{ModelB} extracted=view::downcast_entity{ModelB}(&values[1])!!;
    check(!values[1].registry && extracted.read(app)!!.height == 18,"Entity downcast transfers typed entity ownership");
    extracted.release()!!; consumed.release()!!; typed.release()!!; same.release()!!; a.release()!!;
    tree.close()!!; registry.close()!!; a_store.close()!!; b_store.close()!!;
}
fn void? render_owned(entity::Context{OwnedModel} model, el::ComposeContext context)
{
    (void)model.revision()!;
    if (render_trace) render_trace.renders++;
    if (release_during_render)
    {
        render_trace.rendering_seen=release_during_render.info()!.rendering;
        release_during_render.release()!; release_during_render=null;
        dv::AnyView fresh=weak_during_render.upgrade()!;
        render_trace.recursion_rejected=@fault_is(fresh.mount(context.frame,context.root()!,description(8)),dv::VIEW_BUSY);
        fresh.release()!;
        check(!render_trace.drops,"Erased render pin retains typed payload through callback after external release");
    }
    (void)context.add(el::box((el::Key)7,12).bg(ui::rgb(0xffffff)))!;
}
fn void weak_lifetime(gpui::App* app)
{
    Trace trace; entity::Store{OwnedModel} store; store.init(app)!!;
    OwnedModel payload={&trace,true}; entity::Entity{OwnedModel} model=store.adopt(&payload)!!;
    view::View{OwnedModel} typed=view::adopt{OwnedModel}(app,&model,&render_owned)!!;
    view::WeakView{OwnedModel} typed_weak=typed.downgrade()!!;
    gpui::EntityId identity=typed.id(app)!!;
    dv::Registry registry; registry.init(app)!!;
    dv::AnyView value=view::erase_clone{OwnedModel}(&registry,typed)!!;
    dv::AnyWeakView weak=value.downgrade()!!;
    dv::AnyView stale=value; value.release()!!;
    check(!trace.drops && weak.id()!!.equals(identity),"Weak metadata does not require a live erased strong wrapper");
    value=weak.upgrade()!!;
    check(value.id()!!.equals(identity) && @fault_is(stale.info(),ownership::STALE_HANDLE),"Weak upgrade recreates strong wrapper from another typed entity owner without reviving stale lease");
    typed.release()!!; check(!trace.drops,"Recreated erased strong owns the remaining model lease");
    value.release()!!;
    check(trace.drops == 1 && weak.entity_type()!! == OwnedModel && @fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Weak metadata retains no model payload and cannot revive expired entity");
    OwnedModel replacement={&trace,true}; entity::Entity{OwnedModel} next=store.adopt(&replacement)!!;
    check(!next.id(app)!!.equals(identity) && @fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Reused model slot cannot revive erased weak identity");
    next.release()!!;
    dv::AnyWeakView expired=view::erase_weak{OwnedModel}(&registry,typed_weak)!!;
    check(expired.id()!!.equals(identity) && @fault_is(expired.upgrade(),ownership::STALE_HANDLE),"Typed expired weak view can be erased without model retention or resurrection");
    check(@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Weak metadata has explicit registry lifetime despite expired model");
    dv::AnyWeakView alias_copy=weak; dv::AnyWeakView independent=weak.clone()!!; alias_copy.release()!!;
    check(@fault_is(weak.info(),ownership::STALE_HANDLE) && independent.id()!!.equals(identity),"Weak metadata assignment aliases; explicit clone owns independent control lease");
    weak={}; dv::AnyWeakView moved=independent.take(); check(!independent.registry,"Weak metadata take clears source");
    moved.release()!!; expired.release()!!; registry.close()!!; store.close()!!;
}
fn void reentrant_retirement(gpui::App* app)
{
    Trace trace; entity::Store{OwnedModel} store; store.init(app)!!;
    OwnedModel payload={&trace,true}; entity::Entity{OwnedModel} model=store.adopt(&payload)!!;
    view::View{OwnedModel} typed=view::adopt{OwnedModel}(app,&model,&render_owned)!!;
    dv::Registry registry; registry.init(app)!!; dv::AnyView value=view::erase{OwnedModel}(&registry,&typed)!!;
    dv::AnyWeakView weak=value.downgrade()!!; trace.drop_weak=&weak;
    value.release()!!;
    check(trace.drops == 1 && trace.weak_released && !weak.registry,"Final strong retirement holds metadata until reentrant final weak cleanup completes");
    registry.close()!!; store.close()!!;
}
fn void render_pin(gpui::App* app)
{
    Trace trace; render_trace=&trace;
    entity::Store{OwnedModel} store; store.init(app)!!; OwnedModel payload={&trace,true};
    entity::Entity{OwnedModel} model=store.adopt(&payload)!!;
    view::View{OwnedModel} typed=view::adopt{OwnedModel}(app,&model,&render_owned)!!;
    dv::Registry registry; registry.init(app)!!;
    dv::AnyView value=view::erase{OwnedModel}(&registry,&typed)!!;
    dv::AnyWeakView weak=value.downgrade()!!;
    el::Tree tree; tree.init(app)!!;
    release_during_render=&value; weak_during_render=&weak;
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        (void)value.mount(frame,frame.root()!!,description())!!;
        check(!value.registry && trace.drops == 1 && trace.rendering_seen && trace.recursion_rejected,"Mount pin survives external release, rejects recursive wrapper rendering and disposes model on return");
        frame.finish()!!;
    }!!;
    check(tree.quads()!!.len == 1 && @fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Copied staged output survives final erased model release");
    weak_during_render=null; render_trace=null;
    tree.close()!!; weak.release()!!; registry.close()!!; store.close()!!;
}
fn void provenance(gpui::App* app)
{
    entity::Store{ModelA} store; store.init(app)!!; entity::Entity{ModelA} model=store.new((ModelA){12,false})!!;
    view::View{ModelA} typed=view::adopt{ModelA}(app,&model,&render_a)!!;
    dv::Registry first; first.init(app)!!; dv::Registry other; other.init(app)!!;
    dv::AnyView value=view::erase_clone{ModelA}(&first,typed)!!; dv::AnyWeakView weak=value.downgrade()!!;
    dv::AnyView foreign=value; foreign.registry=&other;
    dv::AnyWeakView foreign_weak=weak; foreign_weak.registry=&other;
    check(@fault_is(foreign.info(),ownership::STALE_HANDLE) && @fault_is(foreign_weak.upgrade(),ownership::STALE_HANDLE),"Foreign strong/weak registry rejected before private payload access");
    dv::Registry moved=first; foreign.registry=&moved;
    check(@fault_is(foreign.info(),ownership::REGISTRY_MOVED),"Copied registry cannot authorize dynamic view access");
    uint thread=app.thread; app.thread++;
    bool wrong_thread=@fault_is(value.info(),gpui::WRONG_THREAD) && @fault_is(weak.upgrade(),gpui::WRONG_THREAD); app.thread=thread;
    check(wrong_thread,"Dynamic strong and weak operations validate App thread");
    gpui::App foreign_app; foreign_app.init()!!; dv::Registry foreign_registry; foreign_registry.init(&foreign_app)!!;
    check(@fault_is(view::erase{ModelA}(&foreign_registry,&typed),gpui::WRONG_APP) && typed.entity.store == &store,"Foreign erasure preserves typed source");
    el::Tree foreign_tree; foreign_tree.init(&foreign_app)!!;
    dv::AnyView[1] values={value}; check(@fault_is(draw(&foreign_tree,values[..]),gpui::WRONG_APP),"Foreign frame rejects dynamic mount before model/root mutation");
    foreign_tree.close()!!; foreign_registry.close()!!; foreign_app.close()!!;
    check(@fault_is(first.close(),ownership::OWNERS_REMAIN),"Live dynamic model/control owners block registry close");
    value.release()!!; weak.release()!!; first.close()!!; other.close()!!;
    typed.release()!!; store.close()!!;
}
fn void capacities(gpui::App* app)
{
    entity::Store{ModelA} store; store.init(app)!!; entity::Entity{ModelA} model=store.new((ModelA){12,false})!!;
    view::View{ModelA} typed=view::adopt{ModelA}(app,&model,&render_a)!!;
    dv::Registry registry; registry.init(app)!!;
    dv::AnyWeakView only_weak=view::erase_weak{ModelA}(&registry,typed.downgrade()!!)!!;
    dv::AnyView[64] objects;
    foreach (&value : objects) *value=view::erase_clone{ModelA}(&registry,typed)!!;
    uint slot=typed.id(app)!!.slot-1;
    check(store.storage.slots[slot].strong == 65,"Each independent erased object owns one explicit entity lease");
    check(@fault_is(view::erase_clone{ModelA}(&registry,typed),ownership::CAPACITY) && store.storage.slots[slot].strong == 65,"Strong object capacity rolls back temporary typed clone");
    check(@fault_is(only_weak.upgrade(),ownership::CAPACITY) && store.storage.slots[slot].strong == 65,
        "Weak recreation object failure releases temporary model owner and preserves weak control");
    foreach (&value : objects) value.release()!!;
    only_weak.release()!!;
    dv::AnyView value=view::erase_clone{ModelA}(&registry,typed)!!;
    dv::AnyWeakView weak=value.downgrade()!!;
    dv::AnyView[256] leases; leases[0]=value.take();
    for (uint i=1;i<256;i++) leases[i]=leases[0].clone()!!;
    check(@fault_is(leases[0].clone(),ownership::CAPACITY) && @fault_is(weak.upgrade(),ownership::CAPACITY),"Strong lease exhaustion rejects clone and existing-wrapper weak upgrade");
    view::View{ModelA} preserved=typed.clone()!!;
    uint owners=store.storage.slots[slot].strong;
    check(@fault_is(view::erase{ModelA}(&registry,&preserved),ownership::CAPACITY) && preserved.entity.store == &store && store.storage.slots[slot].strong == owners,
        "Initial erased strong lease failure preserves source and balances partial object admission");
    preserved.release()!!;
    el::Tree tree; tree.init(app)!!;
    dv::AnyView[1] full={leases[0]}; check(@fault_is(draw(&tree,full[..]),ownership::CAPACITY),"Render pin exhaustion rejects before callback");
    foreach (&lease : leases) lease.release()!!;
    value=weak.upgrade()!!;
    weak.release()!!;
    dv::AnyWeakView[256] weak_leases; weak_leases[0]=value.downgrade()!!;
    for (uint i=1;i<256;i++) weak_leases[i]=weak_leases[0].clone()!!;
    check(@fault_is(value.downgrade(),ownership::CAPACITY) && @fault_is(weak_leases[0].upgrade(),ownership::CAPACITY),"Weak lease exhaustion propagates instead of allocating a second metadata object");
    weak_leases[255].release()!!;
    dv::AnyView upgraded=weak_leases[0].upgrade()!!; upgraded.release()!!;
    for (uint i=0;i<255;i++) weak_leases[i].release()!!;
    weak=value.downgrade()!!; value.release()!!;
    // Fill entity leases after final erased strong release. A weak upgrade must
    // roll back any attempted strong-control admission when the entity is full.
    entity::Entity{ModelA}[256] entity_leases;
    entity_leases[0]=typed.entity.clone()!!;
    for (uint i=1;i<255;i++) entity_leases[i]=typed.entity.clone()!!;
    check(@fault_is(weak.upgrade(),ownership::CAPACITY),"Model lease exhaustion preserves weak metadata and rejects recreation");
    entity_leases[254].release()!!;
    value=weak.upgrade()!!;
    check(@fault_is(view::downcast{ModelA}(&value),ownership::CAPACITY) && value.registry == &registry,"Consuming downcast preserves erased owner when typed lease cannot be admitted");
    value.release()!!;
    for (uint i=0;i<254;i++) entity_leases[i].release()!!;
    weak.release()!!; tree.close()!!; typed.release()!!; registry.close()!!; store.close()!!;
}
fn void weak_object_capacity(gpui::App* app)
{
    entity::Store{ModelA} store; store.init(app)!!; entity::Entity{ModelA} model=store.new((ModelA){12,false})!!;
    view::View{ModelA} typed=view::adopt{ModelA}(app,&model,&render_a)!!;
    view::WeakView{ModelA} weak=typed.downgrade()!!;
    dv::Registry registry; registry.init(app)!!;
    dv::AnyWeakView[64] objects;
    foreach (&value : objects) *value=view::erase_weak{ModelA}(&registry,weak)!!;
    uint slot=typed.id(app)!!.slot-1;
    check(store.storage.slots[slot].strong == 1 && @fault_is(view::erase_weak{ModelA}(&registry,weak),ownership::CAPACITY),"Weak metadata object capacity never acquires a model lease");
    dv::AnyView strong=view::erase_clone{ModelA}(&registry,typed)!!;
    check(@fault_is(strong.downgrade(),ownership::CAPACITY) && dv::access(strong)!!.references == 1,"Weak downgrade object failure leaves strong control reference count unchanged");
    objects[63].release()!!;
    dv::AnyWeakView admitted=strong.downgrade()!!;
    check(dv::access(strong)!!.references == 2,"Weak control reference increments only after admission");
    admitted.release()!!; strong.release()!!;
    for (uint i=0;i<63;i++) objects[i].release()!!;
    typed.release()!!; registry.close()!!; store.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    heterogeneous(&app); weak_lifetime(&app); reentrant_retirement(&app); render_pin(&app); provenance(&app); capacities(&app); weak_object_capacity(&app);
    app.close()!!;
    io::printn("AnyView V123 checks passed: heterogeneous typed erasure/downcasts, model-vs-weak metadata lifetime, explicit leases, render pins, identity/fault preservation and runtime capacity/provenance/thread guards");
}

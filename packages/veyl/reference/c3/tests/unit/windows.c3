module window_checks;
import gpui, gpui::entity @public, gpui::globals, ui, ui::elements, ui::view, ui::views, ui::windows @public, ui::window @public, ownership, std::io, libc;
alias windows=module ui::windows;
alias window=module ui::window;
alias el=module ui::elements;
alias view=module ui::view;
alias views=module ui::views;
alias entity=module gpui::entity;
alias globals=module gpui::globals;
excuse { RENDER_FAILED, UPDATE_FAILED }
struct Metric { uint height; }
struct Theme { uint shade; }
struct OptionalTheme { uint shade; }
struct Trace { uint renders, drops; bool reject_reentry; windows::AnyWindowHandle handle; }
struct Model { Trace* trace; entity::WeakEntity{Metric} metric; uint height; bool omit, theme, fail, notify, overflow; }
struct Other { uint height; }
struct Owned { Trace* trace; bool live; }
windows::Context saved;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("WINDOW V125 CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void Owned.dispose(&self)
{
    if (self.live) { self.trace.drops++; self.trace.reject_reentry=@fault_is(self.trace.handle.remove(),windows::WINDOW_BUSY); }
    *self={};
}
fn void? render_model(entity::Context{Model} context, el::ComposeContext builder)
{
    Model model=context.read()!; model.trace.renders++;
    gpui::App* app=builder.app()!;
    uint height=model.height;
    if (!model.omit) height+=model.metric.read(app)!.height;
    if (model.theme) height+=globals::get{Theme}(app)!.shade;
    if (model.notify) context.notify()!;
    if (model.overflow)
    {
        // Exercise sticky capture failure even if a renderer handles the fault.
        for (uint i=1;i <= 65;i++)
        {
            if (catch gpui::record_dependency(app,(gpui::EntityId){.store=(uptr)1,.registry=1,.generation=1,.slot=i})) break;
        }
    }
    (void)builder.add(el::box((el::Key)3,(float)height).width(el::px(10)).bg(ui::rgb(0xffffff)).on_click((ui::Action)1))!;
    if (model.fail) return RENDER_FAILED~;
}
fn void? render_other(entity::Context{Other} model, el::ComposeContext builder)
{
    Other value=model.read()!;
    if (try theme=globals::get{OptionalTheme}(builder.app()!)) value.height+=theme.shade;
    (void)builder.add(el::box((el::Key)3,(float)value.height).bg(ui::rgb(0xffffff)))!;
}
fn void? render_owned(entity::Context{Owned} model, el::ComposeContext builder) { }
fn windows::AnyWindowHandle create(windows::Registry* windows, views::Registry* erased, view::View{Model} root, ui::Rect bounds={0,0,100,80})
{
    views::AnyView prepared=view::erase_clone{Model}(erased,root)!!;
    windows::AnyWindowHandle result=windows.create(&prepared,bounds)!!;
    check(!prepared.registry,"Retained window explicitly consumes root view source"); return result;
}
fn void dependencies(gpui::App* app)
{
    windows::Registry registry; registry.init(app)!!;
    views::Registry erased; erased.init(app)!!;
    entity::Store{Model} models; models.init(app)!!;
    entity::Store{Metric} metrics; metrics.init(app)!!;
    entity::Entity{Metric} metric=metrics.new((Metric){5})!!;
    globals::set{Theme}(app,{2})!!;
    Trace a_trace, b_trace;
    entity::Entity{Model} a=models.new({&a_trace,metric.downgrade()!!,10,false,true,false,false,false})!!;
    entity::Entity{Model} b=models.new({&b_trace,metric.downgrade()!!,20,true,false,false,false,false})!!;
    view::View{Model} av=view::clone_entity{Model}(app,a,&render_model)!!;
    view::View{Model} bv=view::clone_entity{Model}(app,b,&render_model)!!;
    windows::AnyWindowHandle first=create(&registry,&erased,av);
    windows::AnyWindowHandle second=create(&registry,&erased,bv,{120,0,100,80});
    check(first.render()!! && second.render()!! && !first.render()!! && !second.render()!!,"Each retained window renders independently and skips clean frames");
    check(first.quads()!![0].height == 17 && second.quads()!![0].x == 120 && first.info()!!.entity_dependencies == 2 && first.info()!!.global_dependencies == 1,"Actual scene and copied read dependencies belong to each window");
    metric.@update(app; entity::Context{Metric} context) { context.set((Metric){8})!!; }!!;
    check(first.info()!!.dirty && !second.info()!!.dirty,"Only windows that read changed secondary model become dirty");
    check(first.render()!! && first.quads()!![0].height == 20,"Dependent redraw reads updated model through real native layout");
    globals::set{Theme}(app,{3})!!;
    check(first.info()!!.dirty && !second.info()!!.dirty && first.render()!!,"Global reads invalidate only dependent windows");
    window::WindowHandle{Model} typed=window::downcast{Model}(first)!!;
    typed.@read(app; entity::Context{Model} context) { check(context.read()!!.height == 10,"Typed root read validates model context"); }!!;
    typed.@update(app; entity::Context{Model} context, windows::Context window)
    {
        saved=window;
        check(window.info()!!.id.equals(first.id) && window.app()!! == app,"Window update context has current identity and App");
        check(@fault_is(first.render(),windows::WINDOW_BUSY) && @fault_is(first.remove(),windows::WINDOW_BUSY),"Borrowed window rejects recursive render/removal");
        Model value=context.read()!!; value.omit=true; value.theme=false; context.set(value)!!;
    }!!;
    check(@fault_is(saved.info(),windows::STALE_WINDOW_SCOPE),"Copied window context expires at update exit");
    check(first.render()!! && first.info()!!.entity_dependencies == 1 && !first.info()!!.global_dependencies,"Successful frame retires omitted dependencies");
    metric.@update(app; entity::Context{Metric} context) { context.set((Metric){9})!!; }!!;
    globals::set{Theme}(app,{4})!!;
    check(!first.info()!!.dirty && !second.info()!!.dirty,"Retired reads no longer invalidate retained windows");
    typed.@update(app; entity::Context{Model} context, windows::Context window)
    {
        Model value=context.read()!!; value.omit=false; value.fail=true; context.set(value)!!;
    }!!;
    check(@fault_is(first.render(),RENDER_FAILED) && first.info()!!.dirty && first.quads()!![0].height == 10 && first.info()!!.entity_dependencies == 1,"Failed render preserves committed scene/dependencies and remains dirty");
    typed.@update(app; entity::Context{Model} context, windows::Context window)
    { Model value=context.read()!!; value.fail=false; value.overflow=true; context.set(value)!!; }!!;
    check(@fault_is(first.render(),gpui::CAPACITY) && first.info()!!.entity_dependencies == 1 && !app.capture.active,"Caught capture overflow still aborts publication and expires capture");
    typed.@update(app; entity::Context{Model} context, windows::Context window)
    { Model value=context.read()!!; value.overflow=false; value.notify=true; context.set(value)!!; }!!;
    check(first.render()!! && first.info()!!.dirty,"Notify during draw remains scheduled after successful commit");
    typed.@update(app; entity::Context{Model} context, windows::Context window)
    { Model value=context.read()!!; value.notify=false; context.set(value)!!; }!!;
    check(first.render()!! && !first.info()!!.dirty,"Next stable frame clears dirty state");
    metric.release()!!;
    check(first.info()!!.dirty && !second.info()!!.dirty,"Final model release invalidates weak dependent windows without retaining model");
    check(@fault_is(first.render(),ownership::STALE_HANDLE),"Expired weak dependency reaches renderer without resurrection");
    check(@fault_is(update_fault(typed,app),UPDATE_FAILED) && @fault_is(saved.info(),windows::STALE_WINDOW_SCOPE),"Faulting root update expires window/model contexts");
    registry.remove_all()!!; registry.close()!!;
    av.release()!!; bv.release()!!; a.release()!!; b.release()!!;
    erased.close()!!; models.close()!!; metrics.close()!!; (void)globals::erase{Theme}(app)!!;
}
fn void? update_fault(window::WindowHandle{Model} handle, gpui::App* app)
{
    handle.@update(app; entity::Context{Model} model, windows::Context window) { saved=window; return UPDATE_FAILED~; }!;
}
fn void lifecycle(gpui::App* app)
{
    windows::Registry registry; registry.init(app)!!;
    views::Registry erased; erased.init(app)!!;
    entity::Store{Other} models; models.init(app)!!;
    entity::Entity{Other} model=models.new({8})!!;
    view::View{Other} typed=view::clone_entity{Other}(app,model,&render_other)!!;
    views::AnyView source=view::erase_clone{Other}(&erased,typed)!!;
    windows::AnyWindowHandle handle=registry.create(&source)!!;
    check(@fault_is(registry.close(),ownership::OWNERS_REMAIN) && @fault_is(app.close(),ownership::OWNERS_REMAIN),"Retained windows and their registry block premature teardown");
    windows::AnyWindowHandle copied=handle;
    windows::AnyWindowHandle[1] handles;
    check(registry.handles(handles[..])!! == 1 && handles[0].id.equals(handle.id),"Registry enumerates copied nonowning window identities");
    check(@fault_is(registry.handles(handles[:0]),gpui::CAPACITY),"Short window enumeration rejects before writing");
    check(@fault_is(window::downcast{Model}(handle),windows::TYPE_MISMATCH),"Window type mismatch rejects before typed root access");
    window::WindowHandle{Other} exact=window::downcast{Other}(handle)!!;
    entity::Entity{Other} clone=exact.entity(app)!!; check(clone.id(app)!!.equals(model.id(app)!!),"Typed entity getter admits independent root lease"); clone.release()!!;
    handle.@update(app; windows::Context window) { saved=window; window.remove_window()!!; }!!;
    check(@fault_is(copied.info(),windows::STALE_WINDOW) && @fault_is(saved.info(),windows::STALE_WINDOW),"Requested removal retires handle identity at scope exit");
    source=view::erase_clone{Other}(&erased,typed)!!; handle=registry.create(&source)!!;
    check(handle.id.slot == copied.id.slot && handle.id.generation != copied.id.generation && @fault_is(copied.info(),windows::STALE_WINDOW),"Slot reuse never revives copied window handles");
    uint thread=app.thread; app.thread++;
    check(@fault_is(handle.info(),gpui::WRONG_THREAD) && @fault_is(handle.remove(),gpui::WRONG_THREAD),"Window read/remove keeps runtime thread validation"); app.thread=thread;
    windows::Registry moved=registry;
    check(@fault_is(moved.close(),windows::REGISTRY_MOVED),"Moved registry has no lifecycle authority");
    windows::Registry other; other.init(app)!!; windows::AnyWindowHandle foreign=handle; foreign.registry=&other;
    check(@fault_is(foreign.info(),windows::STALE_WINDOW),"Foreign registry cannot redirect valid slot/generation");
    gpui::App another; another.init()!!;
    check(@fault_is(handle.info(&another),gpui::WRONG_APP),"Explicit App read validates provenance"); another.close()!!;
    windows::Record* record=windows::access(handle)!!; record.serial=ulong::max;
    check(@fault_is(windows::begin_context(handle),gpui::GENERATION_EXHAUSTED) && record.access == windows::Access.NONE,"Exhausted serial rejects without partial borrow");
    handle.remove()!!; other.close()!!;
    source=view::erase_clone{Other}(&erased,typed)!!; registry.order=ulong::max;
    check(@fault_is(registry.create(&source),gpui::GENERATION_EXHAUSTED) && source.registry,"Failed creation retains root ownership"); registry.order=0; source.release()!!;
    registry.close()!!; typed.release()!!; model.release()!!; erased.close()!!; models.close()!!;
}
fn void replacement(gpui::App* app)
{
    windows::Registry registry; registry.init(app)!!;
    views::Registry erased; erased.init(app)!!;
    entity::Store{Other} plain; plain.init(app)!!;
    entity::Store{Owned} owned; owned.init(app)!!;
    Trace trace; Owned payload={&trace,true}; entity::Entity{Owned} model=owned.adopt(&payload)!!;
    view::View{Owned} typed=view::adopt{Owned}(app,&model,&render_owned)!!;
    views::AnyView source=view::erase{Owned}(&erased,&typed)!!;
    windows::AnyWindowHandle handle=registry.create(&source)!!; trace.handle=handle;
    window::WindowHandle{Owned} prior=window::downcast{Owned}(handle)!!;
    entity::Entity{Other} next=plain.new({4})!!;
    view::View{Other} next_view=view::adopt{Other}(app,&next,&render_other)!!;
    source=view::erase{Other}(&erased,&next_view)!!;
    windows::AnyWindowHandle updated=handle.replace_root(&source)!!;
    check(!source.registry && trace.drops == 1 && trace.reject_reentry && @fault_is(prior.info(),windows::TYPE_MISMATCH),"Root replacement explicitly transfers new view, drops final old root, blocks reentrant lifecycle and rejects old typed handle");
    check(updated.id.equals(handle.id) && updated.info()!!.root_type == Other && updated.render()!! && updated.quads()!![0].height == 4,"Root replacement preserves window identity and renders actual new root type");
    globals::set{OptionalTheme}(app,{3})!!;
    check(updated.info()!!.dirty && updated.render()!! && updated.quads()!![0].height == 7,"A missing global read subscribes to later installation");
    app.clear_globals()!!;
    check(updated.info()!!.dirty && updated.render()!! && updated.quads()!![0].height == 4,"Clearing globals invalidates committed reads even when renderer uses fallback");
    updated.remove()!!;
    check(@fault_is(handle.info(),windows::STALE_WINDOW),"Final removal closes all nonowning copies");
    registry.close()!!; erased.close()!!; plain.close()!!; owned.close()!!;
}
fn void capacity(gpui::App* app)
{
    windows::Registry registry; registry.init(app)!!;
    views::Registry erased; erased.init(app)!!;
    entity::Store{Other} store; store.init(app)!!;
    entity::Entity{Other} model=store.new({4})!!;
    view::View{Other} typed=view::adopt{Other}(app,&model,&render_other)!!;
    views::AnyView base=view::erase{Other}(&erased,&typed)!!;
    windows::AnyWindowHandle[64] handles;
    foreach (&handle : handles)
    { views::AnyView source=base.clone()!!; *handle=registry.create(&source)!!; }
    views::AnyView extra=base.clone()!!;
    check(@fault_is(registry.create(&extra),gpui::CAPACITY) && extra.registry && registry.count == 64,"Full real window registry preserves extra owned root and prior records");
    extra.release()!!;
    check(registry.handles(handles[..])!! == 64,"Full window enumeration copies every live identity");
    registry.remove_all()!!;
    foreach (handle : handles) check(@fault_is(handle.info(),windows::STALE_WINDOW),"Bulk removal retires every copied handle");
    for (uint i=0;i < 64;i++) registry.slots[i].generation=ulong::max;
    extra=base.clone()!!;
    check(@fault_is(registry.create(&extra),gpui::CAPACITY) && extra.registry,"Exhausted window generations cannot wrap or consume root source");
    extra.release()!!; base.release()!!; registry.close()!!; erased.close()!!; store.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    dependencies(&app); lifecycle(&app); replacement(&app); capacity(&app); app.close()!!;
    io::printn("Window V125 checks passed: retained independent roots/scenes, checked typed scopes and identities, committed entity/global dependencies, selective redraw and lifecycle/fault rollback");
}

module composition_checks_ui;
import gpui, gpui::entity, ui, ui::component, ui::view, ownership, std::io, libc;
import ui::custom;
import input::context;
import ui::elements @public;
alias el=module ui::elements;
alias component=module ui::component;
alias view=module ui::view;
alias entity=module gpui::entity;
alias custom=module ui::custom;
excuse { RENDER_FAILED }
struct Trace
{
    uint renders, drops;
    el::ComposeContext last, outer, inner;
    el::Frame frame;
    bool drop_expired, drop_blocked, outer_suspended, outer_restored, inner_expired;
}
struct Piece { Trace* trace; uint height; bool owned, fail, nested; }
struct Alternate { uint height; bool fail; }
struct Model { uint height; bool fail, mutate; Trace* trace; }
struct OwnedModel { Trace* trace; bool live; }
struct Layer { Trace* trace; uint remaining; bool owned; }
struct Gauge { uint height; }
struct Unit { bool ready; }
entity::Context{Model} saved_model;
view::View{OwnedModel}* release_during_render;
Trace* owned_trace;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("COMPOSITION V122 CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void Piece.dispose(&self)
{
    if (!self.owned) return;
    self.trace.drops++;
    self.trace.drop_expired=@fault_is(self.trace.last.root(),el::STALE_COMPOSE_SCOPE);
    self.trace.drop_blocked=@fault_is(self.trace.frame.add(self.trace.frame.root()!!,el::box((el::Key)99,1)),el::WRONG_PHASE);
    *self={};
}
fn void OwnedModel.dispose(&self) { if (self.live) self.trace.drops++; *self={}; }
fn void Layer.dispose(&self) { if (self.owned) self.trace.drops++; *self={}; }
fn void? render_piece(Piece* value, el::ComposeContext context)
{
    value.trace.renders++; value.trace.last=context;
    check(context.app()! == value.trace.frame.tree.app,"Builder scope validates App access");
    check(@fault_is(value.trace.frame.layout(),el::WRONG_PHASE),"Builder cannot reenter layout");
    check(@fault_is(value.trace.frame.add(value.trace.frame.root()!,el::box((el::Key)90,1)),el::WRONG_PHASE),"Builder cannot append outside current subtree");
    input::context::KeyContext named=input::context::parse_context("Component")!;
    check(@fault_is(value.trace.frame.named_context(value.trace.frame.root()!,&named),el::WRONG_PHASE),"Builder cannot mutate an ancestor through another Node API");
    context.frame.named_context(context.root()!,&named)!;
    if (value.nested)
    {
        value.trace.outer=context;
        Piece inner={value.trace,value.height,true,false,false};
        (void)component::adopt{Piece}(context.frame,context.root()!,el::box((el::Key)8,0).height(el::content()).column(0,0),&inner,&render_piece)!;
        value.trace.outer_restored=context.root()!.index > 0;
        value.trace.inner_expired=@fault_is(value.trace.inner.root(),el::STALE_COMPOSE_SCOPE);
        value.trace.last=context;
    }
    else
    {
        if (value.trace.outer.serial)
        {
            value.trace.inner=context;
            value.trace.outer_suspended=@fault_is(value.trace.outer.root(),el::STALE_COMPOSE_SCOPE);
        }
        char[1] text={'X'};
        (void)context.add(el::box((el::Key)7,(float)value.height).width(el::px(20)).label((String)text[..],1,ui::rgb(0xffffff)).bg(ui::rgb(0x224466)).on_click((ui::Action)1))!;
        text[0]='Z';
    }
    if (value.fail) return RENDER_FAILED~;
}
fn void? render_alternate(Alternate* value, el::ComposeContext context)
{
    (void)context.add(el::box((el::Key)7,(float)value.height).width(el::px(20)).bg(ui::rgb(0x662244)).on_click((ui::Action)1))!;
    if (value.fail) return RENDER_FAILED~;
}
fn el::Element root_description() => el::box((el::Key)2,0).height(el::content()).column(0,0);
fn void? draw_piece(el::Tree* tree, Trace* trace, uint height=12, bool nested=false, bool fail=false, bool commit=true)
{
    Piece source={trace,height,true,fail,nested};
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        trace.frame=frame;
        (void)component::adopt{Piece}(frame,frame.root()!,root_description(),&source,&render_piece)!;
        check(!source.owned && trace.drop_expired && trace.drop_blocked,"Consumed component expires build context before owned payload disposal");
        check(@fault_is(trace.last.root(),el::STALE_COMPOSE_SCOPE),"Build context expires before frame layout");
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn el::ElementId child(el::Tree* tree)
{
    el::Key[3] path={(el::Key)1,(el::Key)2,(el::Key)7}; return tree.find(path[..])!!;
}
fn void components(gpui::App* app)
{
    el::Tree tree; tree.init(app)!!; Trace trace;
    draw_piece(&tree,&trace)!!; el::ElementId first=child(&tree); tree.focus(first)!!;
    check(trace.renders == 1 && trace.drops == 1 && tree.hit(11,21)!!.id.equals(first) && tree.quads()!![0].height == 12,"Consumed component builds real copied text, scene and input subtree");
    check(tree.state.committed_text[0] == 'X',"Component callback scratch text is copied before return/disposal");
    draw_piece(&tree,&trace,18)!!;
    check(child(&tree).equals(first) && tree.focused()!!.equals(first) && tree.quads()!![0].height == 18,"Same component type/key retains control identity/focus while value changes");
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        check(@fault_is(component::add{Alternate}(frame,frame.root()!!,root_description(),(Alternate){24,true},&render_alternate),RENDER_FAILED),"Plain component renderer fault reaches caller");
        check(@fault_is(frame.finish(),el::COMPOSITION_FAILED),"Failed builder cannot publish partial subtree");
    }!!;
    check(child(&tree).equals(first) && tree.focused()!!.equals(first) && tree.quads()!![0].height == 18,"Failed type/namespace change preserves old scene and focus");
    draw_piece(&tree,&trace,16)!!;
    check(child(&tree).equals(first),"Aborted namespace allocation does not replace committed component identity");
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        Alternate value={24,false};
        (void)component::add{Alternate}(frame,frame.root()!!,root_description(),value,&render_alternate)!!;
        check(value.height == 24,"Plain component add preserves caller copy");
        frame.finish()!!;
    }!!;
    check(!child(&tree).equals(first) && !tree.focused()!!.slot && @fault_is(tree.activations(first),el::STALE_ELEMENT),"Different component type at same keys retires old focused identity");
    trace={}; draw_piece(&tree,&trace,12,true)!!;
    check(trace.renders == 2 && trace.drops == 2 && trace.outer_suspended && trace.outer_restored && trace.inner_expired,"Nested component scopes restore outer authority and retire inner authority");
    tree.close()!!;
}
fn void? render_layer(Layer* value, el::ComposeContext context)
{
    value.trace.renders++;
    if (!value.remaining) return;
    Layer next={value.trace,value.remaining-1,true};
    defer next.dispose();
    (void)component::adopt{Layer}(context.frame,context.root()!,root_description(),&next,&render_layer)!;
}
fn void bounded_nesting(gpui::App* app)
{
    el::Tree tree; tree.init(app,el::LEGACY_TREE_LIMITS)!!; Trace trace; Layer source={&trace,100,true};
    tree.@frame({0,0,50,40},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        check(@fault_is(component::adopt{Layer}(frame,frame.root()!!,root_description(),&source,&render_layer),el::CAPACITY),"Path/depth capacity bounds recursive component construction");
        check(!source.owned && tree.state.compose_depth == 0 && trace.renders == el::LEGACY_TREE_LIMITS.depth-1 && trace.drops == el::LEGACY_TREE_LIMITS.depth,"Recursive failure unwinds every admitted scope/source and caller retains/disposes failed child");
        check(@fault_is(frame.finish(),el::COMPOSITION_FAILED),"Nested builder failure poisons outer staging frame");
    }!!;
    tree.close()!!;
}
fn void admission(gpui::App* app)
{
    el::Tree tree; tree.init(app)!!; Trace trace; Piece source={&trace,12,true,false,false};
    tree.@frame({0,0,50,40},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        trace.frame=frame;
        (void)frame.add(frame.root()!!,root_description())!!;
        uint count=tree.state.node_count;
        check(@fault_is(component::adopt{Piece}(frame,frame.root()!!,root_description(),&source,&render_piece),el::DUPLICATE_KEY) && source.owned && !trace.drops && tree.state.node_count == count,"Root admission failure preserves source ownership and prior staging nodes");
        check(@fault_is(component::adopt{Piece}(frame,frame.root()!!,el::box((el::Key)3,0),&source,null),el::INVALID_COMPOSITION) && source.owned,"Missing render callback rejects before source transfer");
        tree.state.namespace_serial=ulong::max;
        check(@fault_is(component::adopt{Piece}(frame,frame.root()!!,el::box((el::Key)3,0),&source,&render_piece),el::GENERATION_EXHAUSTED) && source.owned && tree.state.node_count == count,"Namespace exhaustion rejects before root mutation/source transfer");
        tree.state.namespace_serial=0;
    }!!;
    source.owned=false; // Caller still owns this test value; avoid using expired frame in its fixture disposer.
    tree.close()!!;
}
fn void? render_model(entity::Context{Model} model, el::ComposeContext context)
{
    saved_model=model; Model value=model.read()!; value.trace.renders++;
    if (value.mutate) { value.height++; model.set(value)!; }
    (void)context.add(el::box((el::Key)7,(float)value.height).width(el::px(20)).bg(ui::rgb(0x225588)).on_click((ui::Action)1))!;
    if (value.fail) return RENDER_FAILED~;
}
fn void? draw_view(el::Tree* tree, view::View{Model} item, bool commit=true)
{
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        (void)item.mount(frame,frame.root()!,root_description())!;
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn void views(gpui::App* app)
{
    Trace trace; entity::Store{Model} store; store.init(app)!!;
    entity::Entity{Model} model=store.new((Model){12,false,false,&trace})!!;
    view::View{Model} item=view::adopt{Model}(app,&model,&render_model)!!;
    check(!model.store,"View adoption takes existing entity lease explicitly");
    view::View{Model} independent=item.clone()!!; view::WeakView{Model} weak=item.downgrade()!!;
    uint thread=app.thread; app.thread++;
    bool wrong_thread=@fault_is(weak.upgrade(),gpui::WRONG_THREAD); app.thread=thread;
    check(wrong_thread,"Weak view upgrades enforce App thread");
    el::Tree tree; tree.init(app)!!; draw_view(&tree,item)!!;
    el::ElementId first=child(&tree); tree.focus(first)!!;
    check(@fault_is(saved_model.read(),gpui::STALE_CONTEXT),"Model context expires at end of view render");
    item.entity.@update(app; entity::Context{Model} context) { Model value=context.read()!!; value.height=18; context.set(value)!!; }!!;
    draw_view(&tree,independent)!!;
    check(child(&tree).equals(first) && tree.focused()!!.equals(first) && tree.quads()!![0].height == 18,"View clones of same entity preserve keyed identity across model updates");
    tree.@frame({0,0,50,40},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        uint count=tree.state.node_count;
        item.entity.@read(app; entity::Context{Model} held)
        {
            (void)held;
            check(@fault_is(item.mount(frame,frame.root()!!,root_description()),gpui::BORROW_CONFLICT) && tree.state.node_count == count,"View requires exclusive model access before admitting root");
        }!!;
    }!!;
    item.entity.@update(app; entity::Context{Model} context) { Model value=context.read()!!; value.fail=true; value.mutate=true; context.set(value)!!; }!!;
    check(@fault_is(draw_view(&tree,item),RENDER_FAILED) && child(&tree).equals(first) && tree.quads()!![0].height == 18,"View renderer fault leaves committed subtree unchanged");
    check(item.entity.read(app)!!.height == 19,"Explicit model writes during failed render retain existing entity semantics");
    item.entity.@update(app; entity::Context{Model} context) { Model value=context.read()!!; value.fail=false; value.mutate=false; context.set(value)!!; }!!;
    draw_view(&tree,item)!!;
    check(child(&tree).equals(first) && tree.quads()!![0].height == 19,"Fault releases exclusive scope and permits next view render");
    gpui::App other_app; other_app.init()!!; el::Tree other_tree; other_tree.init(&other_app)!!;
    check(@fault_is(draw_view(&other_tree,item),gpui::WRONG_APP),"Foreign App view rejects before subtree mutation");
    other_tree.close()!!; other_app.close()!!;
    view::View{Model} alias_copy=item; alias_copy.release()!!;
    check(@fault_is(item.id(app),ownership::STALE_HANDLE) && independent.id(app)!!.slot > 0,"Ordinary view copy aliases lease; explicit clone survives");
    item={}; view::View{Model} moved=independent.take();
    check(!independent.entity.store && moved.id(app)!!.slot > 0,"View take clears source");
    view::View{Model} upgraded=weak.upgrade()!!; upgraded.release()!!;
    moved.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Weak view cannot extend entity lifetime");
    entity::Entity{Model} replacement=store.new((Model){22,false,false,&trace})!!;
    view::View{Model} fresh=view::adopt{Model}(app,&replacement,&render_model)!!;
    draw_view(&tree,fresh)!!;
    check(!child(&tree).equals(first) && !tree.focused()!!.slot,"Reused entity slot/generation at identical keys cannot inherit old view focus/identity");
    fresh.release()!!; tree.close()!!; store.close()!!;
}
fn void omission(gpui::App* app)
{
    Trace trace; el::Tree tree; tree.init(app)!!;
    entity::Store{Model} store; store.init(app)!!;
    entity::Entity{Model} model=store.new((Model){12,false,false,&trace})!!;
    check(@fault_is(view::adopt{Model}(app,&model,null),el::INVALID_VIEW) && model.store == &store,"Invalid view constructor retains caller entity lease");
    view::View{Model} item=view::clone_entity{Model}(app,model,&render_model)!!;
    model.release()!!;
    draw_view(&tree,item)!!; el::ElementId first=child(&tree); ulong token=tree.state.nodes[1].path.namespaces[1];
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame) { frame.finish()!!; }!!;
    foreach (scope : tree.state.namespaces) check(!scope.alive,"Omitted view namespace retires on successful commit");
    draw_view(&tree,item)!!;
    check(!child(&tree).equals(first) && tree.state.nodes[1].path.namespaces[1] != token,"Reappearing same view gets fresh namespace and cannot revive omitted control identity");
    item.release()!!; tree.close()!!; store.close()!!;
}
fn void? render_owned(entity::Context{OwnedModel} model, el::ComposeContext context)
{
    (void)model.revision()!;
    if (release_during_render) { release_during_render.release()!; release_during_render=null; }
    check(!owned_trace.drops,"Model scope pins final entity during renderer even if view is released");
    (void)context.add(el::box((el::Key)7,12).bg(ui::rgb(0xffffff)))!;
}
fn void render_pin(gpui::App* app)
{
    Trace trace; owned_trace=&trace;
    entity::Store{OwnedModel} store; store.init(app)!!; OwnedModel value={&trace,true};
    entity::Entity{OwnedModel} model=store.adopt(&value)!!;
    view::View{OwnedModel} item=view::adopt{OwnedModel}(app,&model,&render_owned)!!;
    view::WeakView{OwnedModel} weak=item.downgrade()!!;
    el::Tree tree; tree.init(app)!!; release_during_render=&item;
    tree.@frame({0,0,50,40},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        (void)item.mount(frame,frame.root()!!,root_description())!!;
        check(!item.entity.store && trace.drops == 1 && @fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Exclusive scope releases final owned model after render completes");
        frame.finish()!!;
    }!!;
    tree.close()!!; store.close()!!; owned_trace=null;
}
fn void samples(gpui::App* app)
{
    Trace trace; el::Tree tree; tree.init(app)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    tree.@frame({0,0,50,36},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.measured_uniform_list(frame.root()!!,el::box((el::Key)2,36),{20,0,0,false},handle,{.horizontal=el::UniformWidth.UNCONSTRAINED})!!;
        frame.layout()!!;
        frame.@measured_uniform_rows(list; el::Frame target, uint index, el::Node row)
        {
            (void)index; trace.frame=target; Piece value={&trace,12,true,false,false};
            (void)component::adopt{Piece}(target,row,el::box((el::Key)9,0).height(el::content()).column(0,0),&value,&render_piece)!!;
        }!!;
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    check(trace.renders == 4 && trace.drops == 4 && handle.uniform_info()!!.measurement.height == 12,"Owned components compose into isolated samples and actual virtual rows");
    tree.close()!!; handle.release()!!; scrolls.close()!!;
}
fn custom::Layout{Gauge,Unit,Unit}? request_gauge(Gauge* value, el::CustomContext context) => {{20,(float)value.height},{true}};
fn Unit? prepaint_gauge(Gauge* value, Unit* layout, el::CustomContext context) => {layout.ready};
fn void? paint_gauge(Gauge* value, Unit* layout, Unit* prepaint, el::CustomContext context)
{
    check(layout.ready && prepaint.ready,"Composed custom leaf retains its own phase state after builder returns");
    context.quad({0,0,20,(float)value.height},ui::rgb(0xffffff))!;
}
fn void? render_gauge(Gauge* value, el::ComposeContext context)
{
    (void)custom::add{Gauge,Unit,Unit}(context.frame,context.root()!,el::box((el::Key)7,0).height(el::content()).width(el::px(20)).clip().on_click((ui::Action)5),*value,
        {.request=&request_gauge,.prepaint=&prepaint_gauge,.paint=&paint_gauge})!;
}
fn void custom_composition(gpui::App* app)
{
    el::Tree tree; tree.init(app)!!;
    tree.@frame({10,20,50,40},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        (void)component::add{Gauge}(frame,frame.root()!!,root_description(),(Gauge){12},&render_gauge)!!;
        frame.finish()!!;
    }!!;
    check(tree.quads()!!.len == 1 && tree.quads()!![0].x == 10 && tree.quads()!![0].y == 20 && tree.quads()!![0].height == 12 && tree.hit(11,21)!!.action == (ui::Action)5,
        "Component-built custom leaf survives builder lifetime and shares committed paint/input geometry");
    tree.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    components(&app); admission(&app); bounded_nesting(&app); views(&app); omission(&app); render_pin(&app); samples(&app); custom_composition(&app);
    app.close()!!;
    io::printn("Composition V122 checks passed: consumed components, nested scoped subtrees, exact type/entity identity, view leases/weak/model borrows, staged faults and sampled rows");
}

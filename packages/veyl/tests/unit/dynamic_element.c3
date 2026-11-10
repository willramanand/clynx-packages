module dynamic_element_checks;
import gpui, gpui::entity, ui, ui::elements @public, ui::dynamic @public, ui::element @public;
import ui::view, ui::views, ui::custom, image, ownership, std::io, libc;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
alias element=module ui::element;
alias custom=module ui::custom;
alias view=module ui::view;
alias views=module ui::views;
alias entity=module gpui::entity;
excuse { RENDER_FAILED, SCOPE_FAILED }
struct Trace { uint drops, renders, requests, paints; bool blocked; }
struct Owned { Trace* trace; bool live, fail; uint height; }
struct Plain { uint height; }
struct Unit { bool ready; }
element::Context{Owned} saved;
bool reenter_drop;
fn void check(bool condition, String message)
{
    if (!condition) { io::eprintfn("DYNAMIC ELEMENT V124 CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void Owned.dispose(&self)
{
    if (!self.live) return;
    self.trace.drops++;
    if (reenter_drop) self.trace.blocked=@fault_is(saved.take_state(),dynamic::ELEMENT_BUSY);
    *self={};
}
fn Owned? Owned.clone(self)
{
    check(self.live,"Clone only reads a live owned payload"); return self;
}
fn void? render(Owned* value, el::ComposeContext context)
{
    value.trace.renders++;
    (void)context.add(el::box((el::Key)9,(float)value.height).width(el::px(10)).bg(ui::rgb(0xffffff)))!;
    if (value.fail) return RENDER_FAILED~;
}
fn void? plain_render(Plain* value, el::ComposeContext context)
{
    (void)context.add(el::box((el::Key)9,(float)value.height).width(el::px(10)).bg(ui::rgb(0xffffff)))!;
}
fn void? view_render(entity::Context{Plain} value, el::ComposeContext context)
{
    Plain model=value.read()!; (void)context.add(el::box((el::Key)9,(float)model.height).width(el::px(10)).bg(ui::rgb(0xffffff)))!;
}
fn custom::Layout{Owned,Unit,Unit}? request(Owned* value, el::CustomContext context)
{
    value.trace.requests++; return {{10,(float)value.height},{true}};
}
fn Unit? prepaint(Owned* value, Unit* layout, el::CustomContext context) => {layout.ready};
fn void? paint(Owned* value, Unit* layout, Unit* state, el::CustomContext context)
{
    value.trace.paints++; context.quad({0,0,10,(float)value.height},ui::rgb(0xff0000))!;
}
fn el::Element description(uint key) => el::box((el::Key)key,0).height(el::content()).column(0,0).align(el::Align.START);
fn void heterogeneous(gpui::App* app)
{
    dynamic::Registry registry; registry.init(app)!!;
    views::Registry view_registry; view_registry.init(app)!!;
    entity::Store{Plain} store; store.init(app)!!;
    entity::Entity{Plain} model=store.new((Plain){7})!!;
    view::View{Plain} typed=view::adopt{Plain}(app,&model,&view_render)!!;
    views::AnyView erased=view::erase_clone{Plain}(&view_registry,typed)!!;
    Trace trace; Owned component={&trace,true,false,8}; Owned leaf={&trace,true,false,6};
    char[1] scratch={'X'};
    dynamic::AnyElement[5] values;
    values[0]=registry.element(el::box((el::Key)2,4).label((String)scratch[..],1,ui::rgb(0xffffff)))!!;
    values[1]=element::adopt{Owned}(&registry,description(3),&component,&render)!!;
    values[2]=custom::prepare{Owned,Unit,Unit}(&registry,el::box((el::Key)4,0).height(el::content()),&leaf,{.request=&request,.prepaint=&prepaint,.paint=&paint})!!;
    values[3]=view::prepare_element{Plain}(&registry,description(5),&typed)!!;
    values[4]=registry.view(description(6),&erased)!!;
    scratch[0]='Z';
    check(!component.live && !leaf.live && !typed.entity.store && !erased.registry,"Prepared adapters explicitly consume each source only after admission");
    char[1] copied; check(values[0].copy_text(copied[..])!! == 1 && copied[0] == 'X',"Builtin snapshot owns exact text independently of caller");
    check(values[3].value_type()!! == view::View{Plain} && values[4].value_type()!! == views::AnyView,"View wrapper payload types remain distinct from models");
    el::Tree tree; tree.init(app)!!;
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,2).align(el::Align.START); el::Frame frame)
    {
        el::Node[5] nodes;
        foreach (i,&value : values)
        {
            dynamic::AnyElement copied_alias=*value;
            nodes[i]=value.attach(frame,frame.root()!!)!!;
            check(!value.registry && @fault_is(copied_alias.info(),ownership::STALE_HANDLE),"Successful attachment consumes owner and retires assignment aliases");
        }
        check(trace.drops == 1 && trace.renders == 1 && !trace.requests,"Component consumed before layout; custom state remains owned by frame");
        frame.layout()!!;
        check(frame.bounds(nodes[0])!!.y == 20 && frame.bounds(nodes[1])!!.height == 8 && frame.bounds(nodes[2])!!.y == 36 && frame.bounds(nodes[3])!!.height == 7 && frame.bounds(nodes[4])!!.y == 53,"Different payload types share native layout and declaration order");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    check(trace.drops == 2 && trace.requests == 1 && trace.paints == 1 && tree.quads()!!.len > 4,"Frame finishes copied builtin and transferred custom lifecycle");
    tree.close()!!; registry.close()!!; view_registry.close()!!; store.close()!!;
}
fn void scopes(gpui::App* app)
{
    dynamic::Registry registry; registry.init(app)!!;
    Trace trace; Owned source={&trace,true,false,6};
    dynamic::AnyElement value=element::adopt{Owned}(&registry,description(2),&source,&render)!!;
    element::Context{Owned} previous;
    element::@downcast_mut{Owned}(value; element::Context{Owned} context)
    {
        saved=context; previous=context;
        check(@fault_is(value.release(),dynamic::ELEMENT_BUSY),"Owner cannot release while typed scope holds private pin");
        Owned clone=context.clone_owned()!!; clone.dispose();
        Owned old=context.take_state()!!;
        check(!value.info()!!.has_value && @fault_is(context.take_state(),dynamic::ELEMENT_EMPTY),"Take explicitly clears owned payload and checks empty state");
        context.adopt(&old)!!;
        Owned replacement={&trace,true,false,9}; reenter_drop=true;
        context.adopt(&replacement)!!; reenter_drop=false;
        check(!replacement.live && trace.blocked,"Replace disposes old owned payload under reentrancy guard");
    }!!;
    check(@fault_is(previous.take_state(),dynamic::STALE_ELEMENT_SCOPE),"Copied typed scope expires at callback exit");
    element::@downcast_mut{Owned}(value; element::Context{Owned} context)
    {
        check(@fault_is(previous.take_state(),dynamic::STALE_ELEMENT_SCOPE),"New scope cannot revive previous serial");
    }!!;
    value.release()!!; check(trace.drops == 3,"Clone, replacement and final state each dispose once");
    dynamic::AnyElement plain=element::value{Plain}(&registry,description(2),(Plain){3},&plain_render)!!;
    element::@downcast_mut{Plain}(plain; element::Context{Plain} context)
    {
        check(context.read()!!.height == 3,"Plain payload read checks exact type");
        context.set((Plain){8})!!; Plain taken=context.take_state()!!;
        check(taken.height == 8,"Plain updates and take use same scoped contract");
        context.set((Plain){4})!!;
    }!!;
    check(@fault_is(dynamic::begin_borrow(plain,Owned),dynamic::TYPE_MISMATCH),"Type mismatch rejects before cast");
    dynamic::AnyElement builtin=registry.element(el::box((el::Key)3,1))!!;
    check(@fault_is(dynamic::begin_borrow(builtin,el::Element),dynamic::IMMUTABLE_ELEMENT),"Owned descriptor snapshots cannot be changed through raw typed copies");
    check(@fault_is(scope_fault(plain),SCOPE_FAILED) && !plain.info()!!.busy,"Faulting typed callback releases its private pin and busy state");
    dynamic::Data* plain_data=dynamic::access(plain)!!;
    plain_data.serial=ulong::max;
    check(@fault_is(dynamic::begin_borrow(plain,Plain),el::GENERATION_EXHAUSTED),"Exhausted serial preserves prepared payload");
    builtin.release()!!; plain.release()!!; registry.close()!!;
}
fn void? scope_fault(dynamic::AnyElement value)
{
    element::@downcast_mut{Plain}(value; element::Context{Plain} context) { return SCOPE_FAILED~; }!;
}
fn void snapshots(gpui::App* app)
{
    dynamic::Registry registry; registry.init(app)!!;
    image::Registry images; images.init()!!; char[4] pixel={255,0,0,255};
    image::Owner owner=image::rgba(&images,1,1,pixel[..])!!; image::Weak weak=owner.downgrade()!!;
    dynamic::AnyElement value=registry.element(el::box((el::Key)2,4).picture(owner))!!;
    owner.release()!!;
    image::Owner retained=weak.upgrade()!!; retained.release()!!;
    el::Tree tree; tree.init(app)!!;
    tree.@frame({0,0,8,8},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        (void)value.attach(frame,frame.root()!!)!!;
        check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Frame captured image bytes before snapshot clone retires");
        frame.finish()!!;
    }!!;
    check(tree.image_pixels()!!.len >= 4 && tree.image_pixels()!![0] == 255 && tree.image_pixels()!![3] == 255,"Prepared image snapshot survives original owner release");
    tree.close()!!; images.close()!!; registry.close()!!;
}
fn void tracked_snapshot(gpui::App* app)
{
    dynamic::Registry registry; registry.init(app)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!;
    el::ScrollHandle owner=scrolls.create()!!; el::WeakScrollHandle weak=owner.downgrade()!!;
    dynamic::AnyElement value=registry.element(description(2).height(el::px(10)).scroll_y().track_scroll(owner))!!;
    owner.release()!!;
    el::Tree tree; tree.init(app)!!;
    tree.@frame({0,0,20,20},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node node=value.attach(frame,frame.root()!!)!!;
        (void)frame.add(node,el::box((el::Key)3,30))!!;
        frame.finish()!!;
    }!!;
    el::ScrollHandle retained=weak.upgrade()!!;
    check(retained.info()!!.bound && retained.info()!!.maximum.y == 20,"Frame binding retains explicitly cloned prepared scroll tracker");
    retained.release()!!; tree.close()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Closing bound tree releases final tracker owner");
    scrolls.close()!!; registry.close()!!;
}
fn void failures(gpui::App* app)
{
    dynamic::Registry registry; registry.init(app)!!; el::Tree tree; tree.init(app)!!;
    dynamic::AnyElement retry=registry.element(el::box((el::Key)2,4).bg(ui::rgb(0xffffff)))!!;
    tree.@frame({0,0,20,20},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,1))!!;
        check(@fault_is(retry.attach(frame,frame.root()!!),el::DUPLICATE_KEY) && retry.info()!!.state == dynamic::ElementState.PREPARED,"Pre-admission failure preserves retryable owner");
    }!!;
    tree.@frame({0,0,20,20},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        (void)retry.attach(frame,frame.root()!!)!!; frame.finish()!!;
    }!!;
    Trace trace; Owned source={&trace,true,true,6};
    dynamic::AnyElement failed=element::adopt{Owned}(&registry,description(2),&source,&render)!!;
    tree.@frame({0,0,20,20},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        check(@fault_is(failed.attach(frame,frame.root()!!),RENDER_FAILED) && failed.info()!!.state == dynamic::ElementState.FAILED && !failed.info()!!.has_value,"Renderer fault marks consumed prepared element failed");
        check(@fault_is(frame.finish(),el::COMPOSITION_FAILED),"Failed dynamic renderer blocks publication");
    }!!;
    failed.release()!!;
    check(trace.drops == 1 && tree.quads()!!.len == 1 && tree.quads()!![0].height == 4,"Failed callback releases payload once and preserves prior scene");
    tree.close()!!; registry.close()!!;
}
fn void guards(gpui::App* app)
{
    dynamic::Registry registry, other; registry.init(app)!!; other.init(app)!!;
    dynamic::AnyElement value=registry.element(el::box((el::Key)2,1))!!;
    dynamic::AnyElement foreign=value; foreign.registry=&other;
    check(@fault_is(foreign.info(),ownership::STALE_HANDLE),"Foreign wrapper/token rejects");
    dynamic::Registry moved=registry;
    check(@fault_is(moved.close(),ownership::REGISTRY_MOVED),"Moved registry rejects before resource access");
    uint thread=app.thread; app.thread++;
    check(@fault_is(value.info(),gpui::WRONG_THREAD) && @fault_is(value.release(),gpui::WRONG_THREAD),"Thread guards retain owner on rejected release"); app.thread=thread;
    check(@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Registry requires explicit owner cleanup");
    value.release()!!;
    dynamic::AnyElement[64] values;
    foreach (&entry : values) *entry=registry.element(el::box((el::Key)2,1))!!;
    Trace trace; Owned source={&trace,true,false,4};
    check(@fault_is(element::adopt{Owned}(&registry,description(2),&source,&render),ownership::CAPACITY) && source.live && !trace.drops,"Preparation capacity failure retains caller owned source");
    source.dispose(); foreach (&entry : values) entry.release()!!;
    Plain plain={3}; value=element::value{Plain}(&registry,description(2),plain,&plain_render)!!;
    dynamic::Data* data=dynamic::access(value)!!; data.serial=ulong::max;
    check(@fault_is(dynamic::begin_borrow(value,Plain),el::GENERATION_EXHAUSTED) && !value.info()!!.busy,"Serial exhaustion does not open a partial borrow");
    data.serial=0;
    dynamic::Owner[255] pins;
    foreach (&pin : pins) *pin=value.token.clone()!!;
    check(@fault_is(dynamic::begin_borrow(value,Plain),ownership::CAPACITY) && !value.info()!!.busy && data.serial == 0,"Private-pin exhaustion leaves borrow admission atomic");
    el::Tree tree; tree.init(app)!!;
    tree.@frame({0,0,20,20},description(1); el::Frame frame)
    {
        check(@fault_is(value.attach(frame,frame.root()!!),ownership::CAPACITY) && value.info()!!.state == dynamic::ElementState.PREPARED,"Attach pin capacity rejects before root or payload admission");
    }!!;
    foreach (&pin : pins) pin.release()!!;
    gpui::App other_app; other_app.init()!!;
    el::Tree foreign_tree; foreign_tree.init(&other_app)!!;
    foreign_tree.@frame({0,0,20,20},description(1); el::Frame frame)
    {
        check(@fault_is(value.attach(frame,frame.root()!!),gpui::WRONG_APP),"Cross-App attachment rejects before consumption");
    }!!;
    el::ScrollRegistry foreign_scrolls; foreign_scrolls.init(&other_app)!!;
    el::ScrollHandle tracker=foreign_scrolls.create()!!;
    check(@fault_is(registry.element(description(2).scroll_y().track_scroll(tracker)),gpui::WRONG_APP),"Snapshot checks tracker App before publication and rolls back temporary clone");
    tracker.release()!!; foreign_scrolls.close()!!; foreign_tree.close()!!; other_app.close()!!;
    tree.close()!!; value.release()!!; registry.close()!!; other.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    heterogeneous(&app); scopes(&app); snapshots(&app); tracked_snapshot(&app); failures(&app); guards(&app);
    app.close()!!;
    io::printn("Dynamic element V124 checks passed: heterogeneous preparation/attachment, copied snapshots, explicit payload scopes, one-shot ownership, retry/fault rollback and runtime guards");
}

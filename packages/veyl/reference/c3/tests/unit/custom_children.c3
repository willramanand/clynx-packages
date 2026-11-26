module custom_children_checks;
import gpui, ui, ui::custom, ui::component, ui::elements @public, std::io, libc;
alias el=module ui::elements;
alias custom=module ui::custom;
excuse { CHILD_FAILED }
struct Trace
{
    uint requests, prepaints, paints, dropped;
    uint[8] drops;
    el::Frame frame;
    el::CustomContext request;
    el::ComposeContext builder;
    el::Node first, second;
    ui::Rect child;
    bool fail, child_fail, own_extent;
}
struct Value { Trace* trace; uint tag; bool live; }
struct Unit { bool ready; }
struct Piece { Trace* trace; bool live; }
fn void check(bool condition, String message)
{
    if (!condition) { io::eprintfn("CUSTOM CHILDREN V124 CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void Value.dispose(&self)
{
    if (self.live) self.trace.drops[self.trace.dropped++]=self.tag;
    *self={};
}
fn void Piece.dispose(&self)
{
    if (self.live) check(@fault_is(self.trace.request.is_measurement(),el::STALE_CUSTOM_SCOPE),"Component disposal cannot revive suspended custom request authority");
    *self={};
}
fn void? render_piece(Piece* value, el::ComposeContext context) { }
fn custom::Layout{Value,Unit,Unit}? request(Value* value, el::CustomContext context)
{
    Trace* trace=value.trace; trace.requests++;
    if (value.tag == 2)
    {
        if (trace.child_fail) return CHILD_FAILED~;
        return {{8,7},{true}};
    }
    trace.request=context;
    context.@children(; el::ComposeContext builder)
    {
        trace.builder=builder;
        check(@fault_is(context.is_measurement(),el::STALE_CUSTOM_SCOPE),"Custom authority suspends during child construction");
        check(@fault_is(trace.frame.layout(),el::WRONG_PHASE),"Child scope cannot reenter layout");
        check(@fault_is(builder.child(trace.frame.root()!,el::box((el::Key)90,1)),el::WRONG_PHASE),"Every child mutation stays in current subtree");
        trace.first=builder.add(el::box((el::Key)3,10).width(el::px(11)).bg(ui::rgb(0xffffff)))!;
        Value child={trace,2,true};
        trace.second=custom::adopt{Value,Unit,Unit}(builder.frame,builder.root()!,el::box((el::Key)4,0).height(el::content()),&child,callbacks())!;
        check(!child.live,"Nested custom admission consumes owned child");
        Piece piece={trace,true};
        (void)ui::component::adopt{Piece}(builder.frame,builder.root()!,el::box((el::Key)5,0).absolute(),&piece,&render_piece)!;
        if (trace.fail) return CHILD_FAILED~;
    }!;
    check(!context.is_measurement()! && @fault_is(trace.builder.root(),el::STALE_COMPOSE_SCOPE),"Request authority restored while builder expires");
    return {{trace.own_extent ? 40 : 0,trace.own_extent ? 40 : 0},{true}};
}
fn Unit? prepaint(Value* value, Unit* layout, el::CustomContext context)
{
    value.trace.prepaints++;
    if (value.tag == 1)
    {
        check(layout.ready,"Parent layout state admitted");
        value.trace.child=context.child_bounds(value.trace.second)!;
        check(@fault_is(context.child_bounds(value.trace.frame.root()!),el::CUSTOM_INVALID),"Child geometry cannot inspect ancestor");
        check(@fault_is(context.child_bounds(value.trace.second.frame.root()!),el::CUSTOM_INVALID),"Root is not a descendant");
    }
    return {true};
}
fn void? paint(Value* value, Unit* layout, Unit* state, el::CustomContext context)
{
    value.trace.paints++;
    if (value.tag == 2) context.quad({0,0,8,7},ui::rgb(0xff0000))!;
}
fn custom::Callbacks{Value,Unit,Unit} callbacks() => {.request=&request,.prepaint=&prepaint,.paint=&paint};
fn void run()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    for (uint iteration=0;iteration < 4;iteration++)
    {
        Trace trace={.fail=iteration == 2,.child_fail=iteration == 3,.own_extent=iteration == 1};
        Value parent={&trace,1,true};
        tree.@frame({10,20,80,80},el::box((el::Key)1,0).column(0,0).align(el::Align.START); el::Frame frame)
        {
            trace.frame=frame;
            el::Node node=custom::adopt{Value,Unit,Unit}(frame,frame.root()!!,el::box((el::Key)2,0).height(el::content()).width(el::px(50)).column(2,3).align(el::Align.START),&parent,callbacks())!!;
            if (trace.fail || trace.child_fail)
            {
                check(@fault_is(frame.layout(),CHILD_FAILED),"Subtree construction/request fault reaches frame");
                check(@fault_is(frame.commit(),el::CUSTOM_FAILED),"Child fault prevents publication");
            }
            else
            {
                frame.layout()!!;
                check(trace.requests == 2 && frame.bounds(node)!!.width == 50 && frame.bounds(node)!!.height == (trace.own_extent ? 44 : 24),"Native container uses children or maximum own intrinsic extent");
                check(frame.bounds(trace.first)!!.x == 12 && frame.bounds(trace.first)!!.y == 22 && frame.bounds(trace.second)!!.y == 35,"Native padding and gap position custom descendants");
                frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
                check(trace.prepaints == 2 && trace.paints == 2 && trace.child.y == 35,"Descendants receive once-only lifecycle and final child bounds");
            }
        }!!;
        check(trace.dropped == 2 && trace.drops[0] == 2 && trace.drops[1] == 1,"Nested payloads drop exactly once in reverse admission order");
        check(tree.quads()!!.len == 2 && tree.quads()!![1].y == 35,"Failed frame preserves prior committed subtree paint");
    }
    tree.close()!!; app.close()!!;
    io::printn("Custom children V124 checks passed: scoped construction, native subtree/intrinsic layout, once-only phases, final bounds and reverse rollback cleanup");
}

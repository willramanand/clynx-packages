module anchored_checks;
import ui @public,ui::elements @public,ui::anchored,ui::canvas,ui::dynamic,ui::layout;
import gpui,gpu,ownership,std::io,libc,std::math;
alias el=module ui::elements;
alias anchor=module ui::anchored;
alias dynamic=module ui::dynamic;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("ANCHORED/DEFERRED/CANVAS V209 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) { if (err!=expected) io::eprintfn("Overlay fault got %s expected %s",err,expected); return err==expected; } return false; }
excuse { EXPECTED_PREPAINT,EXPECTED_PAINT }
uint[64] prepaint_order,paint_order;
ui::Rect[16] observed;
uint prepaints,paints,payload_drops,result_drops;
el::CustomContext expired;
struct Payload { uint id; bool fail_prepaint,fail_paint; }
fn void Payload.dispose(&self) { if (self.id) { payload_drops++; self.id=0; } }
struct Prepared { uint id; }
fn void Prepared.dispose(&self) { if (self.id) { result_drops++; self.id=0; } }
alias CanvasCallbacks=canvas::Callbacks{Payload,Prepared};
fn Prepared? prepare(Payload* payload,el::CustomContext context)
{
    observed[payload.id]=context.bounds()!; expired=context;
    prepaint_order[prepaints++]=payload.id;
    if (payload.fail_prepaint) return EXPECTED_PREPAINT~;
    return {payload.id};
}
fn void? paint(Payload* payload,Prepared* prepared,el::CustomContext context)
{
    check(prepared.id==payload.id,"Canvas paint receives its own typed prepaint result exactly once");
    paint_order[paints++]=payload.id;
    ui::Rect bounds=context.bounds()!;
    context.quad({0,0,bounds.width,bounds.height},{0,1,0,1})!;
    if (payload.fail_paint) return EXPECTED_PAINT~;
}
fn CanvasCallbacks callbacks() => {&prepare,&paint};
fn el::Node? add_canvas(el::Frame frame,el::Node parent,el::Key key,uint id,float width=10,float height=10,bool fail_prepaint=false,bool fail_paint=false)
{
    Payload payload={id,fail_prepaint,fail_paint};
    return canvas::adopt{Payload,Prepared}(frame,parent,el::box(key,height).width(el::px(width)),&payload,callbacks());
}
fn void geometry()
{
    ui::Rect viewport={0,0,100,80}; ui::Rect natural={0,0,30,20};
    anchor::Result result=anchor::fit(anchor::anchored().at({95,70}),natural,viewport)!!;
    check(result.bounds.x==65 && result.bounds.y==50 && result.flipped_x && result.flipped_y,"Switch fitting independently flips corners only when each axis fully fits");
    result=anchor::fit(anchor::anchored().at({95,70}).snap(),natural,viewport)!!;
    check(result.bounds.x==70 && result.bounds.y==60 && !result.flipped_x,"Snap fitting keeps chosen anchor and moves the overfull far edges");
    result=anchor::fit(anchor::anchored().at({95,70}).snap_with_margin({3,4,5,6}),natural,viewport)!!;
    check(result.bounds.x==65 && result.bounds.y==54,"Snap margins apply precise overflow-side physical edges");
    result=anchor::fit(anchor::anchored().at({2,2}).snap_with_margin({10,10,10,10}),natural,viewport)!!;
    check(result.bounds.x==2 && result.bounds.y==2,"Source snap margin does not move an element that already fits the actual window");
    result=anchor::fit(anchor::anchored().at({95,70}).snap_with_margin({3,4,5,6}),{0,0,150,100},viewport)!!;
    check(result.bounds.x==3 && result.bounds.y==4,"Oversized content aligns to near edges after far-edge snap");
    result=anchor::fit(anchor::anchored().attach({80,60,10,10},anchor::Anchor.BOTTOM_RIGHT).with_offset({2,3}),natural,viewport)!!;
    check(result.bounds.x==48 && result.bounds.y==37 && result.flipped_x && result.flipped_y,"Attached placement flips both target/child corners and signed offsets when overflow improves");
    result=anchor::fit(anchor::anchored().attach({40,0,20,10},anchor::Anchor.TOP_RIGHT),{0,0,120,20},viewport)!!;
    check(!result.flipped_x && result.bounds.x==0,"Attached equal-overflow tie keeps original side before final edge snap");
    result=anchor::fit(anchor::anchored().local().at({5.5f,7.5f}).snap(),{20,30,20,10},viewport)!!;
    check(result.bounds.x==26 && result.bounds.y==38,"Local positioning adds natural origin and rounds final logical translation once");
    result=anchor::fit(anchor::anchored().at({95,10}).with_offset({4,3}),{0,0,20,10},viewport)!!;
    check(result.bounds.x==75 && result.bounds.y==10,"Pinned switch branch recomputes raw anchor origin without reapplying offset");
    anchor::Options invalid; invalid.anchor=bitcast((uint)99,anchor::Anchor);
    check(@fault_is(anchor::fit(invalid,natural,viewport),anchor::INVALID_ANCHOR),"Invalid anchor enum rejects copied solver admission");
    invalid={}; invalid.point.x=bitcast(0x7fc00000U,float);
    check(@fault_is(anchor::fit(invalid,natural,viewport),anchor::INVALID_ANCHOR) && @fault_is(anchor::fit({},natural,{0,0,-1,80}),anchor::INVALID_ANCHOR),"Nonfinite options/invalid viewport reject before producing geometry");
}
fn void overlay(el::Tree* tree)
{
    prepaints=0; paints=0; payload_drops=0; result_drops=0;
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node clipped=frame.add(frame.root()!!,el::box((el::Key)2,30).width(el::px(40)).column(0,0).clip())!!;
        el::Node menu=frame.anchored(clipped,el::box((el::Key)3,20).width(el::px(30)).column(0,0).bg({1,0,0,1}).on_click((ui::Action)3),anchor::anchored().at({95,70}))!!;
        frame.defer_draw(menu,{.priority=5})!!;
        (void)add_canvas(frame,menu,(el::Key)4,1)!!;
        (void)frame.add(frame.root()!!,el::box((el::Key)5,80).width(el::px(100)).absolute().left(el::px(0)).top(el::px(0)).bg({0,0,1,1}).on_click((ui::Action)5))!!;
        frame.finish()!!;
    }!!;
    check(observed[1].x==65 && observed[1].y==50 && prepaints==1 && paints==1 && payload_drops==1 && result_drops==1,"Anchored descendants/canvas receive final fitted bounds and typed phase state disposes once on commit");
    check(tree.hit(85,65)!!.action==(ui::Action)3,"Deferred overlay escapes ancestor clip and wins hit order after later ordinary sibling");
    gpu::Quad[] quads=tree.quads()!!;
    check(quads[quads.len-2].r==1 && quads[quads.len-2].x==65 && quads[quads.len-1].g==1,"Deferred subtree paints after ordinary sibling in fitted logical coordinates");
    check(@fault_is(expired.bounds(),el::STALE_FRAME),"Canvas contexts expire after the source frame callback");
}
fn void priority(el::Tree* tree)
{
    prepaints=0; paints=0; payload_drops=0; result_drops=0;
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)add_canvas(frame,frame.root()!!,(el::Key)2,1)!!;
        el::Element description=el::box((el::Key)3,30).width(el::px(30)).column(0,0).absolute().left(el::px(10)).top(el::px(10)).bg({1,0,0,1}).on_click((ui::Action)10);
        el::Node high=frame.add(frame.root()!!,description)!!; frame.defer_draw(high,{.priority=10})!!;
        (void)add_canvas(frame,high,(el::Key)4,10)!!;
        el::Node nested=frame.add(high,el::box((el::Key)5,20).width(el::px(20)).column(0,0).absolute().left(el::px(0)).top(el::px(0)).bg({0,1,0,1}).on_click((ui::Action)1))!!;
        frame.defer_draw(nested,{.priority=1})!!; (void)add_canvas(frame,nested,(el::Key)6,3)!!;
        description.key=(el::Key)7; description.action=(ui::Action)2; description.background={0,0,1,1};
        el::Node low=frame.add(frame.root()!!,description)!!; frame.defer_draw(low,{.priority=2})!!;
        (void)add_canvas(frame,low,(el::Key)8,2)!!;
        frame.finish()!!;
    }!!;
    check(prepaints==4 && prepaint_order[0]==1 && prepaint_order[1]==2 && prepaint_order[2]==10 && prepaint_order[3]==3,"Deferred prepaint preserves stable per-round priority and processes nested draws in a later round");
    check(paints==4 && paint_order[0]==1 && paint_order[1]==3 && paint_order[2]==2 && paint_order[3]==10,"Deferred nested subtree paints exactly once in global stable priority after normal canvas");
    check(tree.hit(25,25)!!.action==(ui::Action)10 && payload_drops==4 && result_drops==4,"Hit priority matches final paint and nested canvas owners dispose exactly once");
}
fn void custom_clip(el::Tree* tree)
{
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node menu=frame.anchored(frame.root()!!,el::box((el::Key)3,20).width(el::px(30)).column(0,0).bg({1,0,0,1}).on_click((ui::Action)3),anchor::anchored().at({95,70}))!!;
        frame.defer_draw(menu,{.priority=3,.clip={60,50,10,10},.has_clip=true})!!;
        (void)frame.add(frame.root()!!,el::box((el::Key)5,80).width(el::px(100)).absolute().left(el::px(0)).top(el::px(0)).bg({0,0,1,1}).on_click((ui::Action)5))!!;
        frame.finish()!!;
    }!!;
    gpu::Quad[] quads=tree.quads()!!; gpu::Quad final=quads[quads.len-1];
    check(final.x==65 && final.y==50 && final.width==5 && final.height==10 && tree.hit(68,55)!!.action==(ui::Action)3 && tree.hit(85,65)!!.action==(ui::Action)5,"Explicit deferred content mask clips paint and hit identically while ordinary content remains below");
}
fn void measurement_and_attach(el::Tree* tree)
{
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Element description=el::box((el::Key)3,0).width(el::content()).height(el::content()).column(2,0).bg({1,0,0,1});
        el::Node menu=frame.anchored(frame.root()!!,description,anchor::anchored().at({95,70}))!!;
        (void)add_canvas(frame,menu,(el::Key)4,6,20,10)!!;
        el::Node ordinary=frame.add(frame.root()!!,el::box((el::Key)5,5))!!;
        frame.layout()!!;
        check(frame.bounds(menu)!!.width==24 && frame.bounds(menu)!!.height==14 && frame.bounds(ordinary)!!.y==0,"Anchored content measures child extent/padding while remaining outside normal sibling flow");
        frame.prepaint()!!;
        check(frame.bounds(menu)!!.x==71 && frame.bounds(menu)!!.y==56 && observed[6].x==73 && observed[6].y==58,"Fitted measured container and padded canvas descendants share one rounded translation");
        frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node target=frame.add(frame.root()!!,el::box((el::Key)2,10).width(el::px(10)).absolute().left(el::px(80)).top(el::px(60)))!!;
        el::Node menu=frame.anchored(frame.root()!!,el::box((el::Key)3,20).width(el::px(30)).column(0,0).bg({1,0,0,1}))!!;
        frame.defer_draw(menu)!!; frame.layout()!!;
        frame.set_anchor(menu,anchor::anchored().attach(frame.bounds(target)!!,anchor::Anchor.BOTTOM_RIGHT).with_offset({2,3}))!!;
        frame.prepaint()!!;
        check(frame.bounds(menu)!!.x==48 && frame.bounds(menu)!!.y==37,"Post-layout attachment uses checked target bounds and final two-axis side selection");
        frame.paint()!!; frame.commit()!!;
    }!!;
}
fn void scroll_frame(el::Tree* tree)
{
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node parent=frame.add(frame.root()!!,el::box((el::Key)2,30).width(el::px(40)).column(0,0).scroll_y())!!;
        (void)frame.add(parent,el::box((el::Key)5,200).shrink(0))!!;
        el::Node menu=frame.anchored(parent,el::box((el::Key)3,20).width(el::px(30)).column(0,0).bg({1,0,0,1}).on_click((ui::Action)3),anchor::anchored().at({15,40}).snap())!!;
        frame.defer_draw(menu)!!; frame.finish()!!;
    }!!;
}
fn void scrolling(el::Tree* tree)
{
    scroll_frame(tree);
    check(tree.hit(20,45)!!.action==(ui::Action)3,"Initial window-coordinate overlay is outside its scrolling parent clip");
    el::ScrollResult2D moved=tree.scroll_by(10,10,{0,50})!!;
    check(moved.consumed.y==50,"Underlying parent scroll performs a real committed offset change");
    scroll_frame(tree);
    gpu::Quad[] quads=tree.quads()!!;
    check(quads[quads.len-1].x==15 && quads[quads.len-1].y==40 && tree.hit(20,45)!!.action==(ui::Action)3,"Window-coordinate anchored overlay remains stable after ancestor scroll and clip reset");
}
fn void wheel_frame(el::Tree* tree)
{
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node high=frame.add(frame.root()!!,el::box((el::Key)3,30).width(el::px(40)).column(0,0).absolute().left(el::px(10)).top(el::px(10)).scroll_y().bg({1,0,0,1}).on_click((ui::Action)3))!!;
        frame.defer_draw(high,{.priority=10,.clip={10,10,10,10},.has_clip=true})!!;
        (void)frame.add(high,el::box((el::Key)8,100).shrink(0))!!;
        el::Node nested=frame.add(high,el::box((el::Key)4,30).width(el::px(40)).column(0,0).absolute().left(el::px(0)).top(el::px(0)).scroll_y().bg({0,0,1,1}).on_click((ui::Action)4))!!;
        frame.defer_draw(nested,{.priority=1})!!;
        (void)frame.add(nested,el::box((el::Key)9,100).shrink(0))!!;
        frame.finish()!!;
    }!!;
}
fn void wheel_priority(el::Tree* tree)
{
    wheel_frame(tree);
    el::Key[2] high_path={(el::Key)1,(el::Key)3};
    el::Key[3] low_path={(el::Key)1,(el::Key)3,(el::Key)4};
    el::ElementId high=tree.find(high_path[..])!!; el::ElementId low=tree.find(low_path[..])!!;
    el::ScrollResult2D moved=tree.scroll_by(15,15,{0,12})!!;
    check(moved.consumed.y==12 && tree.scroll_info(high)!!.offset==12 && tree.scroll_info(low)!!.offset==0,"Wheel target follows global overlay paint rank instead of later nested prepaint order");
    wheel_frame(tree); moved=tree.scroll_by(35,25,{0,7})!!;
    check(moved.consumed.y==7 && tree.scroll_info(high)!!.offset==12 && tree.scroll_info(low)!!.offset==7,"Wheel priority also honors the higher layer's explicit content mask while preserving logical parent indices");
}
fn void? failed_frame(el::Tree* tree,bool prepaint)
{
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=frame.add(frame.root()!,el::box((el::Key)9,20).width(el::px(30)).column(0,0).bg({1,1,0,1}))!;
        frame.defer_draw(node)!;
        (void)add_canvas(frame,node,(el::Key)10,4,10,10,prepaint,!prepaint)!;
        frame.finish()!;
    }!;
}
fn void? excessive_depth(el::Tree* tree)
{
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node parent=frame.root()!;
        for (uint i=0;i<11;i++)
        {
            parent=frame.add(parent,el::box((el::Key)(i+2),20).width(el::px(30)).column(0,0))!;
            frame.defer_draw(parent)!;
        }
        frame.finish()!;
    }!;
}
fn void ownership_and_failure(el::Tree* tree)
{
    el::Key[2] path={(el::Key)1,(el::Key)3}; el::ElementId old=tree.find(path[..])!!;
    uint count=(uint)tree.quads()!!.len; uint before=payload_drops; uint old_results=result_drops;
    check(@fault_is(failed_frame(tree,true),EXPECTED_PREPAINT) && payload_drops==before+1 && result_drops==old_results,"Failed canvas prepaint releases captured payload and preserves uncreated phase result");
    before=payload_drops; old_results=result_drops;
    check(@fault_is(failed_frame(tree,false),EXPECTED_PAINT) && payload_drops==before+1 && result_drops==old_results+1,"Failed deferred canvas paint drops its typed prepaint result and source exactly once");
    check(tree.find(path[..])!!.equals(old) && tree.quads()!!.len==count && tree.hit(25,25)!!.action==(ui::Action)10,"Both staged callback failures preserve prior committed identity, hit and paint output");
    check(@fault_is(excessive_depth(tree),el::CAPACITY) && tree.find(path[..])!!.equals(old),"Source ten-round bound reports capacity and rolls back an eleven-level deferred frame");
    dynamic::Registry registry; registry.init(tree.app)!!;
    Payload source={.id=9};
    dynamic::AnyElement owned=canvas::prepare{Payload,Prepared}(&registry,el::box((el::Key)7,10).width(el::px(10)),&source,callbacks())!!;
    check(!source.id,"Prepared owned canvas explicitly adopts caller payload after successful admission");
    dynamic::AnyElement borrowed=owned; before=payload_drops; borrowed.release()!!;
    check(@fault_is(owned.info(),ownership::STALE_HANDLE) && payload_drops==before+1,"Canvas prepared owner follows checked alias invalidation without implicit retain");
    registry.close()!!;
}
fn void run() @noinline
{
    geometry();
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    overlay(&tree); custom_clip(&tree); measurement_and_attach(&tree); scrolling(&tree); wheel_priority(&tree); priority(&tree); ownership_and_failure(&tree);
    tree.close()!!; app.close()!!;
    io::printn("Anchored/deferred/canvas V209 passed: source fitting/attach/snap/local rules, viewport clip escape, bounded nested rounds, priority hit/paint, typed one-shot canvas and staged failure/owner cleanup; no windows");
}

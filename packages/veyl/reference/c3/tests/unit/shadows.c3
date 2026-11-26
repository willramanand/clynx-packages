module shadow_checks;
import ui @public, ui::elements @public, ui::custom, gpui, gpu, std::math, std::io, libc;
alias el=module ui::elements;
alias custom=module ui::custom;
excuse { PAINT_FAILED }
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("SHADOW V132 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn bool near(float a,float b,float tolerance=0.002f) => math::abs(a-b)<tolerance;
fn ui::BoxShadow outer(float blur=4,float spread=0)
    => ui::box_shadow(0,0,{0,0,0,0.5f},blur,spread)!!;
fn void masks()
{
    ui::Rect rect={0,0,100,60}; ui::BoxShadow shadow=outer(0);
    check(shadow.coverage(rect,0,50,30)!! == 1 && shadow.coverage(rect,0,-1,30)!! == 0 && shadow.coverage(rect,0,0,30)!! == 0.5f,"Zero blur uses antialiased box distance");
    check(shadow.coverage(rect,20,0,0)!! == 0 && shadow.coverage(rect,20,20,0)!! == 0.5f,"Rounded zero-blur corner rejects its outer corner");
    shadow=outer();
    check(near(shadow.coverage(rect,0,50,30)!!,1) && near(shadow.coverage(rect,0,0,30)!!,0.5f),"Four-sample Gaussian retains center mass and half-plane edge");
    check(near(shadow.coverage(rect,0,-4,30)!!,0.15865525f),"One-sigma outside edge matches independent normal-CDF anchor");
    check(near(shadow.coverage({0,0,1,1},0,0.5f,0.5f)!!,0.009895564f,0.0001f),"Thin box convolution matches independent product-of-erf anchor");
    check(near(shadow.coverage(rect,15,2,3)!!,shadow.coverage(rect,15,98,57)!!,0.00001f),"Rounded blur is symmetric across both axes");
    shadow=outer(0); shadow.inset=true; shadow.spread_radius=5;
    check(shadow.coverage(rect,0,2,30)!! == 1 && shadow.coverage(rect,0,50,30)!! == 0 && shadow.coverage(rect,0,-1,30)!! == 0,"Inset is complementary hole clipped to original element");
    shadow.spread_radius=100;
    check(shadow.coverage(rect,0,50,30)!! == 1,"Collapsed inset hole fills the element");
    shadow=outer(0,-100);
    check(shadow.coverage(rect,0,50,30)!! == 0,"Collapsed outer spread has no coverage");
    shadow=outer(1e-25f);
    check(math::is_finite(shadow.coverage(rect,0,0,30)!!) && near(shadow.coverage(rect,0,0,30)!!,0.5f),"Normalized integration avoids tiny positive sigma density overflow at an exact edge");
    shadow=outer(); shadow.blur_radius=-1; check(!shadow.valid(),"Negative blur rejects");
    shadow=outer(); shadow.color.a=2; check(!shadow.valid(),"Invalid color alpha rejects");
    check(@fault_is(ui::box_shadow(0,0,ui::rgb(0),257),ui::INVALID_RECT),"Blur bound is explicit");
}
fn void scenes()
{
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene);
    ui::BoxShadow shadow=outer(4,3); shadow.offset_x=5; shadow.offset_y=-2;
    scene.shadow({10,20,100,50},shadow,8)!!;
    gpu::Quad q=scene.paint()[0];
    check(q.image_mode == 3 && q.shape_x == 12 && q.shape_y == 15 && q.shape_width == 106 && q.shape_height == 56 && q.x == 0 && q.y == 3 && q.width == 130 && q.height == 80 && q.radius == 8 && q.stroke == 4,"Outer spread/offset and three-sigma draw bounds match pinned placement");
    gpu::validate_scene(scene.paint())!!;
    scene.reset();
    scene.@clip({20,25,10,10}) { scene.shadow({10,20,100,50},shadow,8)!!; }!!;
    check(scene.paint()[0].x == 20 && scene.paint()[0].y == 25 && scene.paint()[0].shape_x == 12 && scene.paint()[0].shape_width == 106,"Clip preserves unmodified blurred source geometry");
    gpu::validate_scene(scene.paint())!!;
    gpu::Quad[1] bad={scene.paint()[0]}; bad[0].paint_mode=1;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Gradient mode cannot alias shadow parameters");
    bad[0]=scene.paint()[0]; bad[0].stroke=-1;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Negative packed sigma rejects");
    bad[0]=scene.paint()[0]; bad[0].x=-100;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Shadow draw must remain inside its declared tail envelope");
    scene.reset(); shadow.inset=true;
    scene.shadow({10,20,100,50},shadow,8)!!;
    q=scene.paint()[0];
    check(q.image_mode == 4 && q.x == 10 && q.y == 20 && q.width == 100 && q.height == 50 && q.shape_x == 18 && q.shape_y == 21 && q.shape_width == 94 && q.shape_height == 44 && q.radius == 5 && q.color1_r == 10 && q.gradient_x == 8,"Inset hole contracts by spread and preserves separate element geometry");
    gpu::validate_scene(scene.paint())!!;
    bad[0]=q; bad[0].color1_b=-1;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Malformed inset element bounds reject");
    scene.reset(); shadow=ui::box_shadow(5.125f,-2.375f,ui::rgb(0),3.6f,1.2f)!!;
    scene.shadow({10.25f,20.5f,100.75f,50.25f},shadow,8.3f)!!;
    gpu::validate_scene(scene.paint())!!;
    shadow.inset=true; scene.shadow({10.25f,20.5f,100.75f,50.25f},shadow,8.3f)!!;
    gpu::validate_scene(scene.paint())!!;
    scene.reset(); scene.shadow({0,0,20,10},outer(0,-100))!!;
    ui::BoxShadow transparent=outer(); transparent.color.a=0; scene.shadow({0,0,20,10},transparent)!!;
    check(!scene.count,"Collapsed or transparent shadows need no scene slots");
    for (uint i=0;i<gpu::QUAD_CAPACITY;i++) scene.shadow({0,0,10,10},outer(0))!!;
    scene.@clip({30,30,1,1}) { scene.shadow({0,0,10,10},outer(0))!!; }!!;
    check(@fault_is(scene.shadow({0,0,10,10},outer(0)),ui::SCENE_FULL) && scene.count == gpu::QUAD_CAPACITY,"Clipped culling and capacity failure preserve scene");
}
fn void? draw(el::Tree* tree,bool fail=false)
{
    ui::BoxShadow[2] styles={ui::box_shadow(5,5,{0,0,0,0.5f},4)!,ui::box_shadow(2,2,{0,0,0,0.25f},3,1,true)!};
    if (fail) styles[0].offset_x=1000000;
    tree.@frame({0,0,200,100},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,40).width(el::px(100)).absolute().left(el::px(40)).top(el::px(30)).clip().bg(ui::rgb(0xabcdef)).border(1,ui::rgb(0)).on_click((ui::Action)1).shadows(styles[..]))!;
        styles[0].color.a=0; styles[1].spread_radius=1000;
        frame.finish()!;
    }!;
}
fn void frames()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app,el::LEGACY_TREE_LIMITS)!!;
    draw(&tree)!!;
    gpu::Quad[] quads=tree.quads()!!;
    check(quads.len == 4 && quads[0].image_mode == 3 && quads[1].image_mode == 0 && quads[2].image_mode == 4 && quads[3].stroke == 1,"Outer shadows precede background; inset shadows precede border/content");
    check(quads[0].x == 33 && quads[0].y == 23 && quads[0].a == 0.5f && quads[2].shape_width == 98,"Captured temporary list survives source mutation and own clip does not trim outer tail");
    check(!tree.hit(34,24)!!.id.slot,"Shadow tail never expands rectangular hit bounds");
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    check(@fault_is(draw(&tree,true),ui::INVALID_RECT) && tree.find(path[..])!!.equals(id) && tree.quads()!!.len == 4 && tree.quads()!![0].x == 33,"Invalid derived shadow geometry preserves prior committed identity/output");
    ui::BoxShadow[] full=mem::new_array(ui::BoxShadow,ui::SHADOW_CAPACITY+1); defer mem::free(full);
    foreach (&entry : full) *entry=outer(0);
    tree.@frame({0,0,100,60},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)2,10).shadows(full)),el::INVALID_ELEMENT),"Oversized source slice rejects before capture");
        (void)frame.add(frame.root()!!,el::box((el::Key)2,10).shadows(full[:ui::SHADOW_CAPACITY]))!!;
        uint count=frame.tree.state.node_count;
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)3,10).shadows(full[:1])),el::CAPACITY) && frame.tree.state.node_count == count && frame.tree.state.shadow_count == ui::SHADOW_CAPACITY,"Shared arena exhaustion rejects before node publication");
        (void)frame.add(frame.root()!!,el::box((el::Key)3,10))!!;
    }!!;
    check(tree.quads()!!.len == 4,"Aborted shadow capture preserves committed scene");
    tree.@frame({0,0,100,60},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
    {
        ui::BoxShadow[1] style={outer(5)};
        (void)frame.add(frame.root()!!,el::box((el::Key)2,10).width(el::px(20)).absolute().top(el::px(-15)).clip().shadows(style[..]))!!;
        frame.finish()!!;
    }!!;
    check(tree.quads()!!.len == 1 && tree.quads()!![0].image_mode == 3 && tree.quads()!![0].y == 0 && tree.quads()!![0].height == 10,"Offscreen source with visible tail paints before self-clipped content early-out");
    tree.@frame({0,0,100,60},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node parent=frame.add(frame.root()!!,el::box((el::Key)2,30).width(el::px(30)).absolute().left(el::px(10)).top(el::px(10)).column(0,0).clip())!!;
        ui::BoxShadow[1] style={outer(4)};
        (void)frame.add(parent,el::box((el::Key)3,10).width(el::px(20)).absolute().left(el::px(5)).top(el::px(5)).shadows(style[..]))!!;
        frame.finish()!!;
    }!!;
    check(tree.quads()!!.len == 1 && tree.quads()!![0].x == 10 && tree.quads()!![0].y == 10 && tree.quads()!![0].x+tree.quads()!![0].width<=40 && tree.quads()!![0].y+tree.quads()!![0].height<=40,"Child shadows remain clipped by an ancestor content clip");
    tree.close()!!; app.close()!!;
}
struct Value { bool fail; }
struct Unit { bool ready; }
fn custom::Layout{Value,Unit,Unit}? request(Value* value,el::CustomContext context)
{
    check(@fault_is(context.shadow({0,0,10,10},outer()),el::WRONG_PHASE),"Request scope cannot issue shadow paint");
    return {{30,20},{true}};
}
fn Unit? prepaint(Value* value,Unit* layout,el::CustomContext context) => {true};
fn void? paint(Value* value,Unit* layout,Unit* state,el::CustomContext context)
{
    context.shadow({5,5,10,10},ui::box_shadow(2,3,ui::rgb(0),1)!,2)!;
    if (value.fail) return PAINT_FAILED~;
}
fn void custom_frames()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    for (uint i=0;i<2;i++)
    {
        tree.@frame({10,20,50,30},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
        {
            (void)custom::add{Value,Unit,Unit}(frame,frame.root()!!,el::box((el::Key)2,20),{i == 1},{.request=&request,.prepaint=&prepaint,.paint=&paint})!!;
            if (!i) { frame.finish()!!; }
            else { frame.layout()!!; frame.prepaint()!!; check(@fault_is(frame.paint(),PAINT_FAILED),"Custom shadow callback failure propagates"); }
        }!!;
        check(tree.quads()!!.len == 1 && tree.quads()!![0].shape_x == 17 && tree.quads()!![0].shape_y == 28 && tree.quads()!![0].image_mode == 3,"Custom local shadow translates once and failed paint preserves prior scene");
    }
    tree.close()!!; app.close()!!;
}
fn void run()
{
    masks(); scenes(); frames(); custom_frames();
    io::printn("Shadow V132 checks passed: outer/inset spread and Gaussian coverage, tiny sigma, packed validation, clipping/order, copied frame lists, arena faults and custom rollback");
}

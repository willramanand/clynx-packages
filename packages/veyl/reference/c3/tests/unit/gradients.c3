module gradient_checks;
import ui @public, ui::elements @public, ui::custom, gpu, gpui, render::color, std::math, std::io, libc;
alias el=module ui::elements;
alias custom=module ui::custom;
excuse { PAINT_FAILED }
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("GRADIENT V131 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn bool near(float a,float b) => math::abs(a-b)<0.00001f;
fn ui::LinearGradient gray(float angle=90)
    => ui::linear_gradient(angle,ui::color_stop(ui::rgb(0),0),ui::color_stop(ui::rgb(0xffffff),1))!!;
fn void values()
{
    ui::Rect rect={10,20,100,50}; ui::LinearGradient value=gray();
    check(near(value.sample(rect,10,45)!!.r,0) && near(value.sample(rect,110,45)!!.r,1),"90-degree gradient runs from physical left to right");
    check(near(value.sample(rect,60,45)!!.r,0.21404114f),"sRGB midpoint decodes once to linear output, rather than blending linear intensities");
    value=gray(0); check(near(value.sample(rect,60,20)!!.r,1) && near(value.sample(rect,60,70)!!.r,0),"Zero degrees points toward top");
    value=gray(180); check(near(value.sample(rect,60,20)!!.r,0) && near(value.sample(rect,60,70)!!.r,1),"180 degrees points toward bottom");
    value=gray(270); check(near(value.sample(rect,10,45)!!.r,1) && near(value.sample(rect,110,45)!!.r,0),"270 degrees points toward left");
    value=gray(45);
    check(near(value.sample({0,0,200,100},200,50)!!.r,color::decode_channel(0.9472135955f)),"Nonsquare diagonal follows pinned GPUI aspect-adjusted direction and dominant-axis extent");
    value=gray(); value.from.percentage=0.25f; value.to.percentage=0.75f;
    check(near(value.sample(rect,-100,45)!!.r,0) && near(value.sample(rect,35,45)!!.r,0) && near(value.sample(rect,85,45)!!.r,1) && near(value.sample(rect,1000,45)!!.r,1),"Stop percentages and both outside regions clamp");
    value.from.percentage=0.5f; value.to.percentage=0.5f;
    check(near(value.sample(rect,59,45)!!.r,0) && near(value.sample(rect,60,45)!!.r,1),"Coincident stops produce a right-owned hard edge without division by zero");
    ui::Color transparent_red=ui::rgb(0xff0000); transparent_red.a=0;
    value=ui::linear_gradient(90,{transparent_red,0},{ui::rgb(0x0000ff),1})!!;
    ui::Color middle=value.sample(rect,60,45)!!;
    check(near(middle.r,0.21404114f) && near(middle.b,0.21404114f) && middle.g == 0 && middle.a == 0.5f,"Straight endpoint RGB and alpha interpolate independently, matching pinned GPUI policy");
    value=ui::linear_gradient(90,{ui::rgb(0xff0000),0},{ui::rgb(0x0000ff),1},ui::GradientSpace.OKLAB)!!;
    middle=value.sample(rect,60,45)!!;
    check(near(middle.r,0.2637343f) && near(middle.g,0.08657168f) && near(middle.b,0.36282427f),"Oklab red/blue midpoint matches independent linear-RGB numeric anchor");
    check(near(value.sample(rect,10,45)!!.r,1) && near(value.sample(rect,110,45)!!.b,1),"Oklab endpoints round-trip with bounded output gamut");
    value.angle=-1; check(!value.valid() && @fault_is(value.sample(rect,0,0),ui::INVALID_RECT),"Negative angle rejects");
    value=gray(); value.from.percentage=0.8f; value.to.percentage=0.2f; check(!value.valid(),"Reversed stops reject");
    value=gray(); value.to.color.r=1.1f; check(!value.valid(),"Unbounded color rejects before Oklab conversion");
    value=gray(); float infinity=float::max; infinity*=2; value.angle=infinity; check(!value.valid(),"Nonfinite selector rejects");
    check(gray(360).angle == 0 && @fault_is(gray().sample({0,0,0,10},0,0),ui::INVALID_RECT),"360-degree canonicalization and empty sampling guard");
}
fn void scene()
{
    ui::Scene* output=mem::new(ui::Scene); defer mem::free(output);
    output.@clip({40,30,20,25}) { output.gradient({10,20,100,50},gray(),15,2)!!; }!!;
    gpu::Quad q=output.paint()[0];
    check(q.x == 40 && q.y == 30 && q.width == 20 && q.height == 25 && q.shape_x == 10 && q.shape_y == 20 && q.shape_width == 100 && q.shape_height == 50 && q.radius == 15 && q.stroke == 2 && q.gradient_x == 1 && q.gradient_y == 0 && q.paint_mode == 1,"Clipping preserves full gradient/rounded shape coordinates and packed direction/stops");
    gpu::validate_scene(output.paint())!!;
    gpu::Quad[1] bad={q}; bad[0].gradient_x=0;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Zero packed direction rejects");
    bad[0]=q; bad[0].paint_mode=0;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Plain shader mode cannot smuggle gradient payload");
    bad[0]=q; bad[0].image_mode=2;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Triangle mode cannot alias gradient data");
    bad[0]=q; bad[0].shape_x=41;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Cropped gradient must remain inside original bounds");
    bad[0]=q; bad[0].stop0=0.9f; bad[0].stop1=0.1f;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Packed reversed stops reject");
    ui::LinearGradient invalid=gray(); invalid.to.percentage=2;
    check(@fault_is(output.gradient({0,0,0,0},invalid),ui::INVALID_RECT) && output.count == 1,"Invalid gradient rejects before empty culling or publication");
    output.reset();
    ui::LinearGradient lab=gray(); lab.space=ui::GradientSpace.OKLAB;
    output.gradient({0,0,10,10},lab,100,100)!!;
    check(output.paint()[0].paint_mode == 2 && output.paint()[0].radius == 5 && output.paint()[0].stroke == 5,"Oklab tag and clamped radius/stroke share existing shape path");
    gpu::validate_scene(output.paint())!!;
    output.reset();
    for (uint i=0;i<gpu::QUAD_CAPACITY;i++) output.gradient({0,0,1,1},gray())!!;
    output.@clip({10,10,1,1}) { output.gradient({0,0,1,1},gray())!!; }!!;
    check(@fault_is(output.gradient({0,0,1,1},gray()),ui::SCENE_FULL) && output.count == gpu::QUAD_CAPACITY,"Invisible gradients need no capacity; visible failure preserves output");
}
fn void? build(el::Tree* tree,ui::LinearGradient gradient,bool commit=true)
{
    tree.@frame({0,0,100,30},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,50).gradient(gradient).rounded(8).on_click((ui::Action)1).hover_bg(ui::rgb(0x112233)).pressed_bg(ui::rgb(0x445566)))!;
        if (commit) { frame.finish()!; }
        else { frame.layout()!; frame.prepaint()!; frame.paint()!; }
    }!;
}
fn void elements()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    (void)tree.pointer({.x=-10,.y=-10})!!;
    build(&tree,gray())!!;
    check(tree.quads()!![0].paint_mode == 1 && tree.quads()!![0].height == 30 && tree.quads()!![0].shape_height == 50,"Element gradient shares clipped retained frame paint");
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    (void)tree.pointer({.x=10,.y=10})!!; build(&tree,gray())!!;
    check(tree.quads()!![0].paint_mode == 0 && tree.quads()!![0].r == ui::rgb(0x112233).r,"Explicit solid hover overrides gradient");
    (void)tree.pointer({.x=10,.y=10,.pressed=true,.down=true})!!; build(&tree,gray())!!;
    check(tree.quads()!![0].paint_mode == 0 && tree.quads()!![0].r == ui::rgb(0x445566).r,"Explicit pressed style takes precedence");
    (void)tree.pointer({.x=-10,.y=-10,.cancelled=true})!!; build(&tree,gray())!!;
    check(tree.quads()!![0].paint_mode == 1 && tree.find(path[..])!!.equals(id),"Gradient returns with stable keyed identity after interaction");
    ui::LinearGradient invalid=gray(); invalid.angle=-1;
    check(@fault_is(build(&tree,invalid),el::INVALID_ELEMENT) && tree.quads()!![0].paint_mode == 1,"Invalid element gradient preserves committed scene");
    build(&tree,gray(180),false)!!;
    check(tree.quads()!![0].gradient_x == 1 && tree.quads()!![0].gradient_y == 0,"Uncommitted gradient frame preserves previous output");
    check(!el::box((el::Key)2,0).gradient(gray()).bg(ui::rgb(0)).has_gradient && el::box((el::Key)2,0).bg(ui::rgb(0)).gradient(gray()).has_gradient,"Last base background setter controls solid versus gradient");
    tree.close()!!; app.close()!!;
}
struct Value { bool fail; }
struct Unit { bool ready; }
fn custom::Layout{Value,Unit,Unit}? request(Value* value,el::CustomContext context) => {{30,20},{true}};
fn Unit? prepaint(Value* value,Unit* layout,el::CustomContext context) => {true};
fn void? paint(Value* value,Unit* layout,Unit* state,el::CustomContext context)
{
    context.gradient({1,2,20,10},gray(),2)!;
    if (value.fail) return PAINT_FAILED~;
}
fn void custom_paint()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    for (uint i=0;i<2;i++)
    {
        tree.@frame({10,20,50,30},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
        {
            (void)custom::add{Value,Unit,Unit}(frame,frame.root()!!,el::box((el::Key)2,20),{i == 1},{.request=&request,.prepaint=&prepaint,.paint=&paint})!!;
            if (!i) { frame.finish()!!; }
            else { frame.layout()!!; frame.prepaint()!!; check(@fault_is(frame.paint(),PAINT_FAILED),"Custom gradient paint fault propagates"); }
        }!!;
        check(tree.quads()!!.len == 1 && tree.quads()!![0].shape_x == 11 && tree.quads()!![0].shape_y == 22 && tree.quads()!![0].paint_mode == 1,"Custom local gradient translates once and callback failure preserves prior scene");
    }
    tree.close()!!; app.close()!!;
}
fn void run()
{
    values(); scene(); elements(); custom_paint();
    io::printn("Gradient V131 checks passed: sRGB/Oklab anchors, pinned angles/aspect/stops, hard edges, clipped rounded packing, renderer guards, Element states and custom-frame rollback");
}

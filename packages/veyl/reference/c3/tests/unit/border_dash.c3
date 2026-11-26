module border_dash_checks;
import ui @public, ui::elements @public, ui::custom, gpu, gpui, std::math, std::io, libc;
alias el=module ui::elements;
alias custom=module ui::custom;
const DASHED=ui::BorderStyle.DASHED;
excuse { PAINT_FAILED }
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("DASH V134 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn bool near(float a,float b,float tolerance=0.0005f) => math::abs(a-b)<tolerance;
fn void masks()
{
    ui::BorderWidths uniform={2,2,2,2}; ui::Rect bounds={0,0,100,60};
    check(uniform.coverage(bounds,{},2,1,DASHED)!! == 1 && uniform.coverage(bounds,{},5,1,DASHED)!! == 0 && near(uniform.coverage(bounds,{},4,1,DASHED)!!,0.5f),"Straight 2px border has four-pixel dashes, two-pixel gaps and antialiased transitions");
    check(uniform.coverage(bounds,{},0.5f,1,DASHED)!! == 1 && uniform.coverage(bounds,{},99.5f,1,DASHED)!! == 1,"Straight fitting begins and ends with a dash");
    check(uniform.coverage({0,0,6,60},{},3,1,DASHED)!! == 1,"Too-short edge remains a continuous dash");
    check(near(uniform.coverage({0,0,9,60},{},4.5f,1,DASHED)!!,0) && uniform.coverage({0,0,9,60},{},8.5f,1,DASHED)!! == 1,"Short edge shrinks the single gap to fit endpoint dashes");
    ui::BorderWidths varied={2,4,3,1}; ui::Corners radii={8,12,16,4}; bounds={0,0,120,80};
    check(near(varied.coverage(bounds,radii,20,1,DASHED)!!,0.45367292f),"Rounded top phase matches independent cumulative-perimeter anchor");
    check(near(varied.coverage(bounds,radii,118,30,DASHED)!!,0.53065867f),"Rounded right side continues the top-right arc phase");
    float diagonal=0.70710678118f;
    check(near(varied.coverage(bounds,radii,108+11*diagonal,12-11*diagonal,DASHED)!!,1),"Top-right arc uses slower neighboring edge velocity");
    check(near(varied.coverage(bounds,radii,4-2.5f*diagonal,76+2.5f*diagonal,DASHED)!!,0.37748425f),"Bottom-left arc follows clockwise mirrored phase");
    ui::BorderWidths left={0,0,0,2}; bounds={0,0,100,60};
    check(left.coverage(bounds,{},1,0.25f,DASHED)!!>0 && math::is_finite(left.coverage(bounds,{},1,0.25f,DASHED)!!),"Single-side unrounded corner uses the nonzero orientation instead of division by zero");
    check(left.coverage(bounds,{8,0,4,0},50,0.25f,DASHED)!! == 0 && ui::border_widths(0,0,0,0).coverage(bounds,{8,0,4,0},0,0,DASHED)!! == 0,"Absent edges and all-zero borders remain empty");
    uniform.top=1e-40f;
    check(@fault_is(uniform.coverage(bounds,{},20,1,DASHED),ui::INVALID_RECT),"Unrepresentable float dash-space rejects before division");
    uniform={1e-25f,1e-25f,1e-25f,1e-25f};
    check(math::is_finite(uniform.coverage(bounds,{},20,0,DASHED)!!),"Very small but representable authored widths remain supported");
    ui::BorderStyle bad; *((uint*)&bad)=2;
    check(!bad.valid() && @fault_is(uniform.coverage(bounds,{},0,0,bad),ui::INVALID_RECT),"Unknown style value rejects");
}
fn void scene()
{
    ui::Scene* output=mem::new(ui::Scene); defer mem::free(output);
    output.@clip({20,25,30,20}) { output.border({10,20,100,60},ui::rgb(0),{2,4,3,1},{8,12,16,4},DASHED)!!; }!!;
    gpu::Quad quad=output.paint()[0];
    check(quad.image_mode == 5 && quad.stroke == 1 && quad.x == 20 && quad.y == 25 && quad.shape_x == 10 && quad.shape_y == 20 && quad.shape_width == 100 && quad.corner_br == 16 && quad.u == 2 && quad.v == 4,"Clipping preserves original dash phase geometry and checked style tag");
    gpu::validate_scene(output.paint())!!;
    gpu::Quad[1] bad={quad}; bad[0].stroke=2;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Unknown packed border style rejects");
    bad[0]=quad; bad[0].u=1e-40f;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Forged nonrepresentable dash-space rejects in renderer admission");
    sz count=output.count;
    check(@fault_is(output.border({0,0,100,60},ui::rgb(0),{1e-40f,2,2,2},{},DASHED),ui::INVALID_RECT) && output.count == count,"Invalid derived phase leaves prior scene intact");
    ui::BorderStyle invalid; *((uint*)&invalid)=2;
    check(@fault_is(output.border({0,0,0,0},ui::rgb(0),{},{},invalid),ui::INVALID_RECT) && output.count == count,"Bad style rejects before empty culling");
    output.reset();
    for (uint i=0;i<gpu::QUAD_CAPACITY;i++) output.border({0,0,10,10},ui::rgb(0),{1,1,1,1},{},DASHED)!!;
    check(@fault_is(output.border({0,0,10,10},ui::rgb(0),{1,1,1,1},{},DASHED),ui::SCENE_FULL) && output.count == gpu::QUAD_CAPACITY,"Dashed border capacity failure is atomic");
}
fn void? draw(el::Tree* tree,ui::BorderStyle style=DASHED,bool commit=true,bool tiny=false)
{
    tree.@frame({0,0,100,30},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
    {
        ui::BorderWidths widths=tiny ? ui::border_widths(1e-40f,2,2,2) : ui::border_widths(2,4,3,1);
        (void)frame.add(frame.root()!,el::box((el::Key)2,50).corners({8,12,16,4}).borders(widths,ui::rgb(0)).border_style(style).on_click((ui::Action)1))!;
        style=ui::BorderStyle.SOLID;
        if (commit) { frame.finish()!; }
        else { frame.layout()!; frame.prepaint()!; frame.paint()!; }
    }!;
}
fn void frames()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    draw(&tree)!!;
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    check(tree.quads()!!.len == 1 && tree.quads()!![0].stroke == 1 && tree.quads()!![0].shape_height == 50 && tree.quads()!![0].height == 30,"Copied dashed Element style survives caller mutation and cropped viewport");
    tree.focus(id)!!; draw(&tree)!!;
    check(tree.quads()!!.len == 2 && tree.quads()!![0].stroke == 1 && tree.quads()!![1].stroke == 0 && tree.quads()!![1].image_mode == 5,"Focus ring remains its independent solid style");
    ui::BorderStyle invalid; *((uint*)&invalid)=2;
    check(@fault_is(draw(&tree,invalid),el::INVALID_ELEMENT) && tree.find(path[..])!!.equals(id) && tree.quads()!![0].stroke == 1,"Invalid copied enum rejects without replacing prior frame");
    check(@fault_is(draw(&tree,DASHED,true,true),ui::INVALID_RECT) && tree.quads()!![0].stroke == 1,"Derived nonfinite phase failure preserves committed scene");
    draw(&tree,ui::BorderStyle.SOLID,false)!!;
    check(tree.quads()!![0].stroke == 1,"Uncommitted style change preserves dashed output");
    tree.@frame({0,0,100,30},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,20).rounded(5).border(2,ui::rgb(0)).border_style(DASHED))!!;
        frame.finish()!!;
    }!!;
    check(tree.quads()!!.len == 1 && tree.quads()!![0].image_mode == 5 && tree.quads()!![0].stroke == 1 && tree.quads()!![0].corner_tl == 5,"Legacy uniform width/radius route through dashed border primitive when selected");
    tree.close()!!; app.close()!!;
}
struct Value { bool fail; }
struct Unit { bool ready; }
fn custom::Layout{Value,Unit,Unit}? request(Value* value,el::CustomContext context) => {{30,20},{true}};
fn Unit? prepaint(Value* value,Unit* layout,el::CustomContext context) => {true};
fn void? paint(Value* value,Unit* layout,Unit* state,el::CustomContext context)
{
    context.border({1,2,20,10},ui::rgb(0),{1,2,3,4},{1,2,3,4},DASHED)!;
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
            else { frame.layout()!!; frame.prepaint()!!; check(@fault_is(frame.paint(),PAINT_FAILED),"Custom dashed border fault propagates"); }
        }!!;
        check(tree.quads()!!.len == 1 && tree.quads()!![0].shape_x == 11 && tree.quads()!![0].shape_y == 22 && tree.quads()!![0].stroke == 1,"Custom dash phase geometry translates once and failure preserves prior output");
    }
    tree.close()!!; app.close()!!;
}
fn void run()
{
    masks(); scene(); frames(); custom_frames();
    io::printn("Dash V134 checks passed: pinned straight/rounded side-arc phases and numeric anchors, unequal/zero widths, finite range/enum guards, clipping, copied styles and failed-frame rollback");
}

module corner_checks;
import ui @public, ui::elements @public, ui::custom, image, gpui, gpu, std::math, std::io, libc;
alias el=module ui::elements;
alias custom=module ui::custom;
excuse { PAINT_FAILED }
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("CORNER V133 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn bool near(float a,float b) => math::abs(a-b)<0.00002f;
fn ui::Corners asymmetric() => {20,0,10,0};
fn void masks()
{
    ui::Rect bounds={0,0,100,60}; ui::Corners radii=asymmetric();
    check(radii.coverage(bounds,0,0)!! == 0 && radii.coverage(bounds,100,0)!! == 0.5f && radii.coverage(bounds,100,60)!! == 0 && radii.coverage(bounds,0,60)!! == 0.5f,"Each physical corner selects its independent radius");
    check(radii.coverage(bounds,50,30)!! == 1 && radii.coverage(bounds,20,0)!! == 0.5f,"Center and straight top edge retain signed-distance coverage");
    ui::Corners clamped=ui::corners(100,25,15,2).clamped({0,0,40,30})!!;
    check(clamped.top_left == 15 && clamped.top_right == 15 && clamped.bottom_right == 15 && clamped.bottom_left == 2,"Pinned GPUI clamp caps each corner independently at half the short side");
    check(@fault_is(ui::corners(-1,0,0,0).coverage(bounds,0,0),ui::INVALID_RECT),"Negative corner rejects");
    ui::BorderWidths widths=ui::border_widths(2,3,4,5);
    check(widths.coverage(bounds,{},50,1)!! == 1 && widths.coverage(bounds,{},99,30)!! == 1 && widths.coverage(bounds,{},50,58)!! == 1 && widths.coverage(bounds,{},2,30)!! == 1 && widths.coverage(bounds,{},50,30)!! == 0,"Four physical edge widths shape a ring with empty center");
    check(widths.coverage(bounds,{},50,2)!! == 0.5f && widths.coverage(bounds,{},95,30)!! == 0,"Independent edge transitions are antialiased");
    widths=ui::border_widths(0,0,0,4);
    check(ui::border_widths(0,0,0,0).coverage(bounds,ui::uniform_corners(20),2,6)!! == 0,"All-zero rounded borders have no fringe coverage");
    check(widths.coverage(bounds,{},50,0.25f)!! == 0 && widths.coverage(bounds,{},99.75f,30)!! == 0 && widths.coverage(bounds,{},0.25f,30)!! == 0.75f,"Zero edges suppress antialias ghost strips while the selected side remains");
    widths=ui::border_widths(8,1,1,4);
    check(near(widths.coverage(bounds,ui::uniform_corners(20),8,12)!!,0.54852701f),"Unequal corner widths match independent quarter-ellipse distance anchor");
    widths.top=-1; check(@fault_is(widths.coverage(bounds,radii,2,2),ui::INVALID_RECT),"Malformed edge width rejects");
    ui::BoxShadow outer=ui::box_shadow(0,0,ui::rgb(0))!!;
    check(outer.coverage_corners(bounds,radii,0,0)!! == 0 && outer.coverage_corners(bounds,radii,100,0)!! == 0.5f,"Zero-blur shadow uses source-specific corner quadrant");
    outer.inset=true; outer.spread_radius=4;
    check(outer.coverage_corners(bounds,radii,0,0)!! == 0 && outer.coverage_corners(bounds,radii,100,0)!! == 0.5f && outer.coverage_corners(bounds,radii,50,30)!! == 0,"Inset complement preserves original element corners separately from contracted hole");
}
fn void scenes()
{
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene);
    ui::Corners radii={2,4,6,8}; ui::Rect original={10,20,100,50};
    scene.@clip({20,25,30,20})
    {
        scene.rounded_corners(original,ui::rgb(0x123456),radii)!!;
        scene.border(original,ui::rgb(0xffffff),ui::border_widths(1,2,3,4),radii)!!;
        scene.gradient_corners(original,ui::linear_gradient(90,{ui::rgb(0),0},{ui::rgb(0xffffff),1})!!,radii)!!;
    }!!;
    check(scene.count == 3 && scene.paint()[0].corner_tl == 2 && scene.paint()[0].corner_bl == 8 && scene.paint()[0].x == 20 && scene.paint()[0].shape_x == 10 && scene.paint()[0].shape_width == 100,"Original corner geometry survives clipping");
    check(scene.paint()[1].image_mode == 5 && scene.paint()[1].u == 1 && scene.paint()[1].v == 2 && scene.paint()[1].uw == 3 && scene.paint()[1].vh == 4 && scene.paint()[2].paint_mode == 1 && scene.paint()[2].corner_tr == 4,"Edge payload and gradient corner payload coexist in distinct modes");
    gpu::validate_scene(scene.paint())!!;
    gpu::Quad[1] bad={scene.paint()[0]}; bad[0].corner_tl=26;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Forged unclamped corner rejects");
    bad[0]=scene.paint()[0]; bad[0].radius=1;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Mixed legacy and explicit corner radii reject");
    bad[0]=scene.paint()[1]; bad[0].u=-1;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Malformed packed edge rejects");
    bad[0]=scene.paint()[1]; bad[0].image_mode=0;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Border payload cannot alias atlas sampling");
    scene.reset(); scene.border({0,0,20,10},ui::rgb(0),ui::border_widths(1000,0,0,0))!!;
    gpu::validate_scene(scene.paint())!!;
    scene.reset(); ui::BoxShadow shadow=ui::box_shadow(2,3,ui::rgb(0),4,1,true)!!;
    scene.shadow_corners(original,shadow,radii)!!;
    gpu::Quad inset=scene.paint()[0];
    check(inset.corner_tl == 1 && inset.corner_tr == 3 && inset.corner_br == 5 && inset.corner_bl == 7 && inset.u == 2 && inset.v == 4 && inset.uw == 6 && inset.vh == 8 && inset.gradient_x == 0,"Inset packet has independent hole and element corner values");
    gpu::validate_scene(scene.paint())!!;
    bad[0]=inset; bad[0].u=26;
    check(@fault_is(gpu::validate_scene(bad[..]),gpu::INVALID_SCENE),"Unclamped inset element corner rejects");
    image::Registry images; images.init()!!; char[4] pixels={255,0,0,255};
    image::Owner source=image::rgba(&images,1,1,pixels[..])!!;
    scene.images.reset()!!; image::Run run=scene.images.prepare(source)!!; source.release()!!;
    scene.reset(); scene.sprite_run_masked(run,{0,0,100,100},{10,20,40,30},radii)!!;
    gpu::Quad sprite=scene.paint()[0];
    check(sprite.image_mode == 1 && sprite.x == 10 && sprite.y == 20 && sprite.width == 40 && sprite.height == 30 && sprite.shape_x == 10 && sprite.shape_width == 40 && sprite.corner_bl == 8 && near(sprite.u,0.1f) && near(sprite.v,0.2f),"Copied image run clips UVs independently from original rounded mask bounds");
    gpu::validate_scene(scene.paint(),{},scene.images.data()!!)!!;
    images.close()!!;
    sz count=scene.count;
    check(@fault_is(scene.rounded_corners(original,ui::rgb(0),{-1,0,0,0}),ui::INVALID_RECT) && scene.count == count,"Invalid shape values leave output intact");
    scene.reset(); for (uint i=0;i<gpu::QUAD_CAPACITY;i++) scene.rounded_corners({0,0,10,10},ui::rgb(0),radii)!!;
    check(@fault_is(scene.border(original,ui::rgb(0),{1,2,3,4},radii),ui::SCENE_FULL) && scene.count == gpu::QUAD_CAPACITY,"Visible border capacity failure is atomic");
}
fn void? draw(el::Tree* tree,image::Owner source,ui::Corners radii,bool commit=true)
{
    tree.@frame({0,0,100,30},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
    {
        ui::BorderWidths edges={1,2,3,4};
        (void)frame.add(frame.root()!,el::box((el::Key)2,50).corners(radii).borders(edges,ui::rgb(0)).picture(source,el::ImageFit.STRETCH).bg(ui::rgb(0xffffff)).on_click((ui::Action)1))!;
        radii.top_left=-1; edges.top=100;
        if (commit) { frame.finish()!; }
        else { frame.layout()!; frame.prepaint()!; frame.paint()!; }
    }!;
}
fn void frames()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    image::Registry images; images.init()!!; char[4] pixels={255,255,255,255}; image::Owner source=image::rgba(&images,1,1,pixels[..])!!;
    ui::Corners radii={8,0,4,2}; draw(&tree,source,radii)!!;
    gpu::Quad[] quads=tree.quads()!!;
    check(quads.len == 3 && quads[0].corner_tl == 8 && quads[1].image_mode == 1 && quads[1].corner_br == 4 && quads[1].shape_height == 50 && quads[2].image_mode == 5 && quads[2].u == 1,"Element copied corner/edge values reach fill, clipped image mask and border");
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    check(tree.hit(0,0)!!.id.equals(id),"Visual corner masks do not silently change rectangular hit policy");
    tree.focus(id)!!; draw(&tree,source,radii)!!;
    check(tree.quads()!!.len == 4 && tree.quads()!![3].image_mode == 5 && tree.quads()!![3].corner_tl == 8,"Focus ring shares selected corner shape");
    check(@fault_is(draw(&tree,source,{-1,0,0,0}),el::INVALID_ELEMENT) && tree.find(path[..])!!.equals(id) && tree.quads()!![0].corner_tl == 8,"Invalid corner frame preserves committed shape and identity");
    draw(&tree,source,{1,2,3,4},false)!!;
    check(tree.quads()!![0].corner_tl == 8,"Uncommitted frame retains prior corners");
    check(!el::box((el::Key)2,0).corners(radii).rounded(3).has_corners && el::box((el::Key)2,0).rounded(3).corners(radii).has_corners && !el::box((el::Key)2,0).borders({1,2,3,4},ui::rgb(0)).border(1,ui::rgb(0)).has_border_sides,"Last uniform or asymmetric setters win explicitly");
    tree.close()!!; app.close()!!; source.release()!!; images.close()!!;
}
struct Value { bool fail; }
struct Unit { bool ready; }
fn custom::Layout{Value,Unit,Unit}? request(Value* value,el::CustomContext context)
{
    check(@fault_is(context.border({0,0,10,10},ui::rgb(0),{1,2,3,4}),el::WRONG_PHASE),"Border respects custom phase guard");
    return {{30,20},{true}};
}
fn Unit? prepaint(Value* value,Unit* layout,el::CustomContext context) => {true};
fn void? paint(Value* value,Unit* layout,Unit* state,el::CustomContext context)
{
    context.rounded_corners({1,2,20,10},ui::rgb(0),{1,2,3,4})!;
    context.border({1,2,20,10},ui::rgb(0xffffff),{1,2,3,4},{1,2,3,4})!;
    context.gradient_corners({1,2,20,10},ui::linear_gradient(90,{ui::rgb(0),0},{ui::rgb(0xffffff),1})!,{1,2,3,4})!;
    context.shadow_corners({1,2,20,10},ui::box_shadow(0,0,ui::rgb(0))!,{1,2,3,4})!;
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
            else { frame.layout()!!; frame.prepaint()!!; check(@fault_is(frame.paint(),PAINT_FAILED),"Custom asymmetric primitive fault propagates"); }
        }!!;
        check(tree.quads()!!.len == 4 && tree.quads()!![0].shape_x == 11 && tree.quads()!![0].shape_y == 22 && tree.quads()!![1].image_mode == 5 && tree.quads()!![2].paint_mode == 1 && tree.quads()!![3].corner_bl == 4,"Custom coordinates translate once and failure preserves all prior primitives");
    }
    tree.close()!!; app.close()!!;
}
fn void run()
{
    masks(); scenes(); frames(); custom_frames();
    io::printn("Corner V133 checks passed: GPUI corner clamp/quadrants, asymmetric inner ellipse/zero edges, clipped solid/gradient/image/shadow packets, copied Element/custom values and failure rollback");
}

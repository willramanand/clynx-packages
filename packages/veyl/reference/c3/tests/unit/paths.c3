module path_checks;
import ui, ui::path @public, gpu @public, ownership, gpui, gpui::entity, std::math, std::io, libc;
import ui::custom, ui::elements @public;
alias path=module ui::path;
alias el=module ui::elements;
alias custom=module ui::custom;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("PATH V127 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn path::Builder square(float size=10,path::FillRule rule=path::FillRule.EVEN_ODD)
{
    path::Builder builder=path::fill(rule);
    path::Point[4] points={{0,0},{size,0},{size,size},{0,size}};
    builder.add_polygon(points[..])!!; return builder;
}
fn double area(path::Path mesh)
{
    path::Triangle[] triangles=mem::new_array(path::Triangle,mesh.triangle_count()!!); defer mem::free(triangles);
    (void)mesh.copy_triangles(triangles)!!; double sum=0;
    foreach (t : triangles)
    {
        double a=((double)t.b.x-t.a.x)*((double)t.c.y-t.a.y)-((double)t.b.y-t.a.y)*((double)t.c.x-t.a.x);
        check(a > 0,"Native triangles normalize winding and omit degenerates"); sum+=a/2;
    }
    return sum;
}
fn void geometry(path::Registry* registry)
{
    path::Builder builder=square(20);
    path::Point[4] inner={{5,5},{15,5},{15,15},{5,15}};
    builder.add_polygon(inner[..])!!;
    path::Path mesh=builder.build(registry)!!;
    check(math::abs(area(mesh)-300) < 0.001 && mesh.bounds()!!.width == 20,"Even-odd hole uses actual pinned Lyon geometry"); mesh.release()!!;
    builder.options.fill_rule=path::FillRule.NON_ZERO; mesh=builder.build(registry)!!;
    check(math::abs(area(mesh)-400) < 0.001,"Nonzero same-winding contour fills hole"); mesh.release()!!;
    builder=path::fill(); builder.move_to({0,0})!!; builder.curve_to({10,0},{5,10})!!; builder.close()!!;
    builder.options.tolerance=0.01;
    mesh=builder.build(registry)!!;
    check(mesh.triangle_count()!! > 4 && math::abs(area(mesh)-100.0/3) < 0.3,"Quadratic flattening approximates analytic enclosed area"); mesh.release()!!;
    builder=path::fill(); builder.move_to({0,0})!!; builder.cubic_bezier_to({10,0},{0,10},{10,10})!!; builder.close()!!; builder.options.tolerance=0.01;
    mesh=builder.build(registry)!!;
    check(math::abs(area(mesh)-60) < 0.3,"Cubic flattening approximates independent analytic area"); mesh.release()!!;
    for (uint cap=0;cap < 3;cap++)
    {
        builder=path::stroke(4); builder.options.start_cap=(path::Cap)cap; builder.options.end_cap=(path::Cap)cap;
        builder.move_to({10,10})!!; builder.line_to({30,10})!!; mesh=builder.build(registry)!!;
        check(mesh.bounds()!!.height == 4 && (cap == 0 ? mesh.bounds()!!.width == 20 : mesh.bounds()!!.width == 24),"Butt, square and round cap extents follow stroke options");
        check(cap == 0 ? math::abs(area(mesh)-80) < 0.01 : cap == 1 ? math::abs(area(mesh)-96) < 0.01 : area(mesh)>90 && area(mesh)<93,"Cap areas distinguish real tessellated styles"); mesh.release()!!;
    }
    for (uint join=0;join < 4;join++)
    {
        builder=path::stroke(4); builder.options.join=(path::Join)join;
        builder.move_to({0,10})!!; builder.line_to({10,10})!!; builder.line_to({10,0})!!;
        mesh=builder.build(registry)!!; check(area(mesh)>70 && area(mesh)<90,"Every native join mode builds bounded nondegenerate geometry"); mesh.release()!!;
    }
    builder=path::stroke(2); builder.move_to({0,0})!!; builder.line_to({10,0})!!; builder.scale(2)!!;
    mesh=builder.build(registry)!!; check(mesh.bounds()!!.width == 20 && mesh.bounds()!!.height == 2,"Transform applies before stroke tessellation, retaining authored stroke width"); mesh.release()!!;
    builder=square(); builder.scale(2)!!; builder.translate({5,-3})!!; mesh=builder.build(registry)!!;
    check(mesh.bounds()!!.x == 5 && mesh.bounds()!!.y == -3 && mesh.bounds()!!.width == 20,"Affine composition follows transform then translate"); mesh.release()!!;
    builder=square(); builder.rotate(90)!!; mesh=builder.build(registry)!!;
    check(math::abs(mesh.bounds()!!.x+10)<0.001 && math::abs(mesh.bounds()!!.height-10)<0.001,"Degree rotation uses pinned transform convention"); mesh.release()!!;
}
fn void painting(path::Registry* registry)
{
    path::Builder builder=square(); path::Path mesh=builder.build(registry)!!;
    path::Triangle[8] triangles; sz count=mesh.copy_triangles(triangles[..])!!;
    for (uint y=0;y < 10;y++) for (uint x=0;x < 10;x++)
    {
        uint hits=0; foreach (triangle : triangles[:count]) if (triangle.covers({(float)x+0.5,(float)y+0.5})) hits++;
        check(hits == 1,"Top-left reference assigns each covered pixel to exactly one triangle, including shared diagonal");
    }
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene);
    scene.@clip({12,22,4,4}) { scene.path(mesh,{10,20},{1,0,0,0.5})!!; }!!;
    check(scene.count == 2 && scene.quads[0].image_mode == 2 && scene.quads[0].x == 12 && scene.quads[0].y == 22 && scene.quads[0].width == 4,"Scene clips path rectangles while retaining original triangle geometry and order");
    gpu::validate_scene(scene.quads[:scene.count])!!;
    gpu::Quad invalid=scene.quads[0]; invalid.shape_width=invalid.shape_x; invalid.shape_height=invalid.shape_y;
    gpu::Quad[1] quads={invalid}; check(@fault_is(gpu::validate_scene(quads[..]),gpu::INVALID_SCENE),"Renderer rejects degenerate encoded triangle");
    scene.count=8191; scene.quads[8191].r=77;
    check(@fault_is(scene.path(mesh,{0,0},ui::rgb(0xffffff)),ui::SCENE_FULL) && scene.count == 8191 && scene.quads[8191].r == 77,"Multi-triangle scene admission is atomic on capacity failure");
    check(@fault_is(scene.path(mesh,{1000001,0},ui::rgb(0xffffff)),ui::INVALID_RECT) && scene.count == 8191,"Translated coordinate overflow rejects before partial paint");
    scene.count=8192; scene.@clip({100,100,1,1}) { scene.path(mesh,{0,0},ui::rgb(0xffffff))!!; }!!;
    check(scene.count == 8192,"Completely clipped paths consume no scene capacity"); mesh.release()!!;
}
struct Value { path::Path path; bool fail; }
struct Unit { bool ready; }
excuse { PAINT_FAILED }
fn void Value.dispose(&self) { self.path.dispose(); }
fn custom::Layout{Value,Unit,Unit}? request(Value* value,el::CustomContext context) => {{10,10},{true}};
fn Unit? prepaint(Value* value,Unit* layout,el::CustomContext context) => {true};
fn void? paint(Value* value,Unit* layout,Unit* prepared,el::CustomContext context)
{
    context.path(value.path,{0,0},ui::rgb(0xff0000))!;
    if (value.fail) return PAINT_FAILED~;
}
fn void custom_frame(path::Registry* registry)
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    path::Builder builder=square(); path::Path mesh=builder.build(registry)!!;
    for (uint i=0;i < 2;i++)
    {
        Value value={mesh.clone()!!,i == 1};
        tree.@frame({10,20,20,20},el::box((el::Key)1,0).column(0,0); el::Frame frame)
        {
            (void)custom::adopt{Value,Unit,Unit}(frame,frame.root()!!,el::box((el::Key)2,10).clip(),&value,{.request=&request,.prepaint=&prepaint,.paint=&paint})!!;
            if (i == 0) { frame.finish()!!; }
            else { frame.layout()!!; frame.prepaint()!!; check(@fault_is(frame.paint(),PAINT_FAILED),"Custom path callback fault reaches frame"); }
        }!!;
        check(tree.quads()!!.len == 2 && tree.quads()!![0].x == 10 && tree.quads()!![0].y == 20,"Custom path local origin and failed frame preserve committed scene");
    }
    mesh.release()!!; tree.close()!!; app.close()!!;
}
fn void ownership_checks(path::Registry* registry)
{
    path::Builder builder=square(); path::Path mesh=builder.build(registry)!!;
    path::Path copied=mesh; path::Path clone=mesh.clone()!!; path::WeakPath weak=mesh.downgrade()!!;
    mesh.release()!!; check(@fault_is(copied.bounds(),ownership::STALE_HANDLE) && clone.triangle_count()!! == 2,"Path assignment aliases; explicit clone retains independent lease");
    path::Path upgrade=weak.upgrade()!!; path::Path taken=upgrade.take();
    check(!upgrade.registry && taken.bounds()!!.width == 10,"Explicit take clears owning source");
    clone.release()!!; taken.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Final owner retirement expires weak path identity");
    path::Builder malformed=path::fill();
    check(@fault_is(malformed.line_to({1,1}),path::INVALID_PATH) && !malformed.count,"Missing subpath admission is atomic");
    malformed.options.width=-1;
    check(@fault_is(malformed.build(registry),path::INVALID_PATH) && malformed.options.width == -1,"Invalid build preserves builder state");
    path::Path[64] paths;
    foreach (&entry : paths) *entry=builder.build(registry)!!;
    check(@fault_is(builder.build(registry),ownership::CAPACITY) && builder.count == 5,"Full path registry rejects publication after scoped native cleanup");
    check(@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Registry lifetime requires explicit path release");
    foreach (&entry : paths) entry.release()!!;
    uint thread=registry.thread; registry.thread++;
    check(@fault_is(builder.build(registry),path::WRONG_THREAD),"Path build validates runtime thread before native work"); registry.thread=thread;
    path::Registry moved=*registry; check(@fault_is(moved.close(),path::REGISTRY_MOVED),"Copied registry cannot acquire ownership authority");
}
fn void run()
{
    path::Registry registry; registry.init()!!;
    geometry(&registry); painting(&registry); custom_frame(&registry); ownership_checks(&registry);
    registry.close()!!;
    io::printn("Path V127 checks passed: pinned Lyon holes/curves/strokes/transforms, triangle ownership/coverage, clipped atomic painting and custom frame rollback");
}

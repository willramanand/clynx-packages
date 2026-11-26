module underline_checks;
import gpui, ui, ui::elements @public, ui::custom @public, text @public, gpu, std::math, std::io, libc;
alias el=module ui::elements;
alias custom=module ui::custom;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("UNDERLINE V143 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn void geometry()
{
    text::Decoration wave=text::decoration(2,true)!!;
    ui::UnderlineGeometry shape=ui::underline_geometry(0,0,36,wave)!!;
    check(shape.bounds.height == 6 && shape.thickness == 2,"Wave band height is three snapped strokes");
    check(math::abs(ui::underline_coverage(shape,4.5f,4.6f)!!-1)<0.0001f && math::abs(ui::underline_coverage(shape,4.5f,5.6f)!!-0.5f)<0.0001f,"Quarter-period crest and half-coverage numeric anchors");
    check(math::abs(ui::underline_coverage(shape,13.5f,0.15f)!!-0.25f)<0.0001f && math::abs(ui::underline_coverage(shape,22.5f,5.6f)!!-0.5f)<0.0001f,"Trough antialias and nine-stroke period anchors");
    check(!ui::underline_coverage(shape,-1,3)!! && !ui::underline_coverage(shape,4.5f,6)!!,"Coverage respects primitive band bounds");
    shape=ui::underline_geometry(-2.5f,3.5f,0.01f,text::decoration(1.5f,true)!!)!!;
    check(shape.bounds.x == -2 && shape.bounds.y == 3 && shape.bounds.width == 1 && shape.thickness == 1 && shape.bounds.height == 3,"Source half-toward-zero origin/stroke and positive thin-width clamp");
    check(ui::underline_geometry(0,0,20,text::decoration(1.5001f,true)!!)!!.thickness == 2 && ui::underline_geometry(0,0,20,text::decoration(0.001f,true)!!)!!.thickness == 1,"Stroke snapping above tie and tiny positive thickness");
    check(@fault_is(ui::underline_geometry(0,0,-1,wave),ui::INVALID_RECT) && @fault_is(ui::underline_geometry(1000000,0,1,wave),ui::INVALID_RECT),"Invalid/overflowed shape bounds reject");
    shape.thickness=0; check(@fault_is(ui::underline_coverage(shape,0,0),ui::INVALID_RECT),"Forged geometry rejects before division");
    text::TextRun[1] styles={{.length=2,.color=ui::rgb(0xffffff),.underline=wave}};
    text::TextRuns copied=text::text_runs("AB",styles[..])!!;
    styles[0].underline.wavy=false;
    check(copied.entries[0].underline.wavy && text::glyph_groups(copied).entries[0].underline.wavy,"Copied rich style retains wave identity");
    styles[0].strikethrough=wave;
    check(@fault_is(text::text_runs("AB",styles[..]),text::INVALID_TEXT),"Wavy strike rejects rather than inventing an upstream style");
}
fn void scene()
{
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene);
    text::Decoration wave=text::decoration(2,true)!!;
    ui::HorizontalSpan[5] exclusions={{31.25f,34.75f},{22.75f,27.25f},{24,32},{80,70},{-20,-10}};
    scene.@clip({15.5f,2,40,6}) { scene.underline(10,2,60,wave,ui::rgb(0xffffff),exclusions[..])!!; }!!;
    check(scene.count == 2 && scene.quads[0].x == 15.5f && scene.quads[0].width == 7.25f && scene.quads[1].x == 34.75f && scene.quads[1].width == 20.75f,"Unsorted/overlapping exclusions merge after content clipping");
    foreach (q : scene.quads[:scene.count]) check(q.image_mode == 6 && q.shape_x == 10 && q.shape_width == 60 && q.shape_y == 2 && q.shape_height == 6,"Each clipped gap retains complete original wave phase/shape");
    gpu::validate_scene(scene.paint())!!;
    gpu::Quad bad=scene.quads[0]; bad.stroke=0; check(@fault_is(gpu::validate_scene((&bad)[:1]),gpu::INVALID_SCENE),"Raw zero stroke rejects");
    bad=scene.quads[0]; bad.u=1; check(@fault_is(gpu::validate_scene((&bad)[:1]),gpu::INVALID_SCENE),"Raw wave cannot smuggle atlas sampling");
    bad=scene.quads[0]; bad.shape_height=5; check(@fault_is(gpu::validate_scene((&bad)[:1]),gpu::INVALID_SCENE),"Raw wave band/stroke mismatch rejects");
    scene.count=scene.quads.len-1;
    ui::HorizontalSpan[1] hole={{20,30}};
    check(@fault_is(scene.underline(0,2,60,wave,ui::rgb(0xffffff),hole[..]),ui::SCENE_FULL) && scene.count == scene.quads.len-1,"Split append failure restores prior Scene count");
    scene.reset(); ui::HorizontalSpan[1] full={{-100,100}};
    scene.underline(0,2,60,wave,ui::rgb(0xffffff),full[..])!!; check(!scene.count,"Complete exclusion paints nothing");
    ui::HorizontalSpan[64] maximum;
    foreach (i,&span : maximum) *span={(float)(127-2*i),(float)(128-2*i)};
    scene.underline(0,0,200,wave,ui::rgb(0xffffff),maximum[..])!!;
    check(scene.count == 65,"Inclusive sixty-four reversed exclusions produce sixty-five nonoverlapping visible gaps");
    gpu::validate_scene(scene.paint())!!; scene.reset();
    scene.underline(0,0,0.1f,text::decoration(128,true)!!,ui::rgb(0xffffff))!!;
    check(scene.count == 1 && scene.quads[0].width == 1 && scene.quads[0].shape_height == 384,"Thin-width maximal stroke remains a valid non-rounded wave band");
    gpu::validate_scene(scene.paint())!!; scene.reset();
    ui::HorizontalSpan[65] excessive;
    check(@fault_is(scene.underline(0,0,0,wave,ui::rgb(0xffffff),excessive[..]),ui::INVALID_RECT) && !scene.count,"Span limit validates before zero-width culling");
    hole[0].start=bitcast(0x7fc00000U,float);
    check(@fault_is(scene.underline(0,0,60,wave,ui::rgb(0xffffff),hole[..]),ui::INVALID_RECT) && !scene.count,"Nonfinite exclusion rejects atomically");
}
struct Sample { bool fail; }
struct Unit { bool ready; }
el::CustomContext saved;
fn custom::Layout{Sample,Unit,Unit}? request(Sample* sample,el::CustomContext context)
{
    check(@fault_is(context.underline(0,0,60,text::decoration(2,true)!!,ui::rgb(0xffffff)),el::WRONG_PHASE),"Custom underline is PAINT-only");
    return {{60,8},{true}};
}
fn Unit? prepaint(Sample* sample,Unit* layout,el::CustomContext context) => {layout.ready};
fn void? paint(Sample* sample,Unit* layout,Unit* state,el::CustomContext context)
{
    saved=context; ui::HorizontalSpan[1] holes={{20,30}};
    context.underline(0,2,60,text::decoration(2,true)!,ui::rgb(0xffffff),holes[..])!;
    if (sample.fail)
    {
        holes[0].start=bitcast(0x7fc00000U,float);
        context.underline(0,2,60,text::decoration(2,true)!,ui::rgb(0xffffff),holes[..])!;
    }
}
fn void? draw(el::Tree* tree,bool fail)
{
    tree.@frame({10,20,100,40},el::box((el::Key)1,0).column(0,0).align(el::Align.START);el::Frame frame)
    {
        (void)custom::add{Sample,Unit,Unit}(frame,frame.root()!,el::box((el::Key)2,0).height(el::content()).clip(),(Sample){fail},{.request=&request,.prepaint=&prepaint,.paint=&paint})!;
        frame.finish()!;
    }!;
}
fn void custom_paint()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; draw(&tree,false)!!;
    check(tree.quads()!!.len == 2 && tree.quads()!![0].shape_x == 10 && tree.quads()!![0].shape_y == 22 && tree.quads()!![1].x == 40,"Custom local origin/spans translate once to clipped client geometry");
    check(@fault_is(saved.underline(0,0,60,text::decoration(2,true)!!,ui::rgb(0xffffff)),el::STALE_FRAME),"Committed custom paint frame rejects escaped scope");
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId previous=tree.find(path[..])!!;
    check(@fault_is(draw(&tree,true),ui::INVALID_RECT) && tree.find(path[..])!!.equals(previous) && tree.quads()!!.len == 2,"Failed custom exclusion paint preserves committed Frame");
    tree.close()!!; app.close()!!;
}
fn void run()
{
    geometry(); scene(); custom_paint();
    io::printn("Underline V143 passed: source snap/wave anchors, phase-preserving exclusion merge/clip, raw mode guards, atomic capacity and scoped custom Frame rollback");
}

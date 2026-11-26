module layout_style_native_checks;
import gpui, ui::layout::measured, std::math, std::io, libc;
import ui::layout @public;
import ui::layout::backend @public;
import layout::taffy::raw @public;
alias ly=module ui::layout;
struct Context { uint calls; uint known_seen; uint negative_seen; }
struct RawContext { uint calls; }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("NATIVE LAYOUT STYLE CHECK FAILED: %s",message); libc::exit(1); }
}
fn void near(float actual, float expected, String message)
{
    if (math::abs(actual-expected) >= 0.001f)
    { io::eprintfn("NATIVE LAYOUT STYLE CHECK FAILED: %s (actual %f expected %f)",message,actual,expected); libc::exit(1); }
}
fn ly::Size? measure(Context* context, ly::LayoutId id, ly::Measurement input)
{
    context.calls++;
    if (input.known.width.known)
    { near(input.known.width.pixels,2.0f/1.5f,"known device width is delivered in logical units"); context.known_seen++; }
    return {input.known.width.known ? input.known.width.pixels : 1.4f,0.7f};
}
fn int invalid_result(raw::Measurement* input, raw::MeasuredSize* output, void* context)
{
    RawContext* state=context; state.calls++; *output={bitcast(0x7f800000U,float),10}; return 0;
}
fn ly::Size? oversized(Context* context, ly::LayoutId id, ly::Measurement input)
{
    context.calls++;
    if (input.available.width.kind == ly::SpaceKind.DEFINITE && input.available.width.pixels < 0) context.negative_seen++;
    return {0,0};
}
fn void geometry(ly::Engine engine)
{
    ly::LayoutId[4] children;
    children[0]=engine.request({.width=ly::percent(0.75f),.height=ly::percent(0.5f),
        .min_size={ly::pixels(100),{}},.max_size={ly::pixels(120),{}}})!!;
    ly::LayoutId root=engine.request({.width=ly::pixels(200),.height=ly::pixels(100),.padding=10},children[:1])!!;
    engine.compute(root,{ly::definite(200),ly::definite(100)})!!;
    near(engine.bounds(children[0])!!.x,10,"padding contributes to child origin");
    near(engine.bounds(children[0])!!.width,120,"percent sizing honors maximum constraint");
    near(engine.bounds(children[0])!!.height,40,"percent height uses containing content height");
    ly::Style modified=engine.style(children[0])!!; modified.min_size.width=ly::pixels(150);
    engine.set_style(children[0],modified)!!; engine.compute(root,{ly::definite(200),ly::definite(100)})!!;
    near(engine.bounds(children[0])!!.width,150,"explicit minimum wins a conflicting maximum as in CSS");

    engine.clear()!!;
    children[0]=engine.request({.basis=ly::rem(2),.grow=1,.height=ly::pixels(10)})!!;
    children[1]=engine.request({.basis=ly::pixels(40),.grow=1,.height=ly::pixels(10)})!!;
    root=engine.request({.width=ly::pixels(300),.height=ly::pixels(100)},children[:2])!!;
    engine.compute(root,{ly::definite(300),ly::definite(100)},{1,10,true})!!;
    near(engine.bounds(children[0])!!.width,140,"rem flex basis participates in growth");
    near(engine.bounds(children[1])!!.width,160,"pixel flex basis retains distinct allocation");

    engine.clear()!!;
    children[0]=engine.request({.width=ly::pixels(40),.has_aspect_ratio=true,.aspect_ratio=2})!!;
    root=engine.request({.width=ly::pixels(200),.height=ly::pixels(100),.align_items=ly::Align.START},children[:1])!!;
    engine.compute(root,{ly::definite(200),ly::definite(100)})!!;
    near(engine.bounds(children[0])!!.height,20,"aspect ratio derives auto height");

    engine.clear()!!;
    children[0]=engine.request({.width=ly::pixels(20),.height=ly::pixels(10),
        .margin={.left=ly::margin_pixels(-5),.top=ly::margin_pixels(2),.right=ly::margin_auto()},
        .inset={.left=ly::pixels(-4),.bottom=ly::percent(0.25f)}})!!;
    root=engine.request({.width=ly::pixels(200),.height=ly::pixels(80),.padding=10},children[:1])!!;
    engine.compute(root,{ly::definite(200),ly::definite(80)})!!;
    near(engine.bounds(children[0])!!.x,1,"signed margin and relative inset combine without clamping");
    near(engine.bounds(children[0])!!.y,-3,"percentage bottom inset shifts relative flow position");
    modified=engine.style(children[0])!!; modified.margin={.left=ly::margin_auto()}; modified.inset={};
    engine.set_style(children[0],modified)!!; engine.compute(root,{ly::definite(200),ly::definite(80)})!!;
    near(engine.bounds(children[0])!!.x,170,"automatic main-axis margin absorbs remaining space");

    engine.clear()!!;
    children[0]=engine.request({.position=ly::Position.ABSOLUTE,
        .inset={ly::percent(0.1f),ly::pixels(5),ly::pixels(20),ly::pixels(15)}})!!;
    root=engine.request({.width=ly::pixels(200),.height=ly::pixels(100),.padding=10},children[:1])!!;
    engine.compute(root,{ly::definite(200),ly::definite(100)})!!;
    ly::Bounds absolute=engine.bounds(children[0])!!;
    near(absolute.x,20,"absolute percentage anchor uses padding box"); near(absolute.y,5,"absolute top anchor starts at padding-box edge");
    near(absolute.width,160,"opposing absolute anchors fill width"); near(absolute.height,80,"opposing absolute anchors fill height");

    engine.clear()!!;
    children[0]=engine.request({.width=ly::pixels(45),.height=ly::pixels(10),.align_self=ly::Align.END})!!;
    children[1]=engine.request({.width=ly::pixels(45),.height=ly::pixels(20)})!!;
    children[2]=engine.request({.width=ly::pixels(45),.height=ly::pixels(10)})!!;
    root=engine.request({.width=ly::pixels(100),.height=ly::pixels(70),.wrap=ly::WrapMode.WRAP,
        .align_items=ly::Align.START,.align_content=ly::ContentAlign.SPACE_BETWEEN,.gap={10,5}},children[:3])!!;
    engine.compute(root,{ly::definite(100),ly::definite(70)})!!;
    near(engine.bounds(children[0])!!.y,10,"per-item alignment overrides container");
    near(engine.bounds(children[2])!!.y,60,"wrapped line spacing distributes remaining cross space");
    ly::Style style=engine.style(root)!!; style.wrap=ly::WrapMode.WRAP_REVERSE; style.align_content=ly::ContentAlign.FLEX_START;
    engine.set_style(root,style)!!; engine.compute(root,{ly::definite(100),ly::definite(70)})!!;
    near(engine.bounds(children[1])!!.y,50,"reversed wrap places first line at opposite edge");
    near(engine.bounds(children[2])!!.y,35,"reversed wrap preserves cross gap");

    engine.clear()!!;
    children[0]=engine.request({.width=ly::pixels(10),.height=ly::pixels(10)})!!;
    root=engine.request({.width=ly::pixels(100),.height=ly::pixels(80),.has_padding_edges=true,
        .padding_edges={ly::metric_pixels(1),ly::metric_pixels(2),ly::metric_pixels(3),ly::metric_pixels(4)},
        .border={ly::metric_pixels(0.1f),ly::metric_pixels(0.5f),ly::metric_pixels(1.5f),ly::metric_pixels(2.5f)}},children[:1])!!;
    engine.compute(root,{ly::definite(100),ly::definite(80)},{1.5f,16,true})!!;
    near(engine.bounds(children[0])!!.x,2.0f/1.5f,"per-edge padding plus minimum stroke at fractional scale");
    near(engine.bounds(children[0])!!.y,4.0f/1.5f,"top padding and stroke snap independently");

    engine.clear()!!;
    children[0]=engine.request({.width=ly::pixels(20),.height=ly::pixels(10)})!!;
    children[1]=engine.request(engine.style(children[0])!!)!!;
    root=engine.request({.width=ly::pixels(200),.height=ly::pixels(100),.has_padding_edges=true,
        .padding_edges={.left=ly::metric_percent(0.1f),.top=ly::metric_rem(1)},
        .has_gap_lengths=true,.gap_lengths={ly::metric_percent(0.1f),ly::metric_pixels(0)}},children[:2])!!;
    engine.compute(root,{ly::definite(200),ly::definite(100)},{1,10,true})!!;
    near(engine.bounds(children[0])!!.x,20,"percentage padding resolves against containing width");
    near(engine.bounds(children[0])!!.y,10,"rem padding resolves using requested root font size");
    near(engine.bounds(children[1])!!.x,58,"percentage gap resolves against container inner width");

    engine.clear()!!;
    children[0]=engine.request({.width=ly::percent(1),.height=ly::percent(1)})!!;
    root=engine.request({.width=ly::pixels(100),.height=ly::pixels(60),.overflow_x=ly::Overflow.SCROLL,.overflow_y=ly::Overflow.SCROLL,
        .scrollbar_width=ly::metric_pixels(7)},children[:1])!!;
    engine.compute(root,{ly::definite(100),ly::definite(60)})!!;
    near(engine.bounds(children[0])!!.width,93,"vertical scrollbar reserves horizontal gutter");
    near(engine.bounds(children[0])!!.height,53,"horizontal scrollbar reserves vertical gutter");

    engine.clear()!!;
    children[0]=engine.request({.grid_column={ly::grid_line(2),ly::grid_span(1)},.grid_row={ly::grid_line(2),ly::grid_span(1)}})!!;
    children[1]=engine.request({.grid_column={ly::grid_line(1),ly::grid_span(2)},.grid_row={ly::grid_line(1),ly::grid_span(1)}})!!;
    root=engine.request({.display=ly::Display.GRID,.columns=2,.rows=2,.width=ly::pixels(210),.height=ly::pixels(110),.gap={10,10}},children[:2])!!;
    engine.compute(root,{ly::definite(210),ly::definite(110)})!!;
    near(engine.bounds(children[0])!!.x,110,"explicit grid column start"); near(engine.bounds(children[0])!!.y,60,"explicit grid row start");
    near(engine.bounds(children[0])!!.width,100,"grid placement track width"); near(engine.bounds(children[0])!!.height,50,"grid placement track height");
    near(engine.bounds(children[1])!!.width,210,"grid span covers tracks and gap");
    modified=engine.style(children[0])!!;
    modified.grid_column={ly::grid_line(-2),ly::grid_line(-1)}; modified.grid_row=modified.grid_column;
    engine.set_style(children[0],modified)!!; engine.compute(root,{ly::definite(210),ly::definite(110)})!!;
    near(engine.bounds(children[0])!!.x,110,"negative grid column lines count from explicit end");
    near(engine.bounds(children[0])!!.y,60,"negative grid row lines count from explicit end");

    engine.clear()!!;
    children[0]=engine.request({.intrinsic={80,10}})!!; children[1]=engine.request({.intrinsic={20,10}})!!;
    root=engine.request({.display=ly::Display.GRID,.columns=2,.width=ly::pixels(120),.height=ly::pixels(20)},children[:2])!!;
    engine.compute(root,{ly::definite(120),ly::definite(20)})!!;
    near(engine.bounds(children[0])!!.width,60,"zero-min grid distributes equal fractions");
    style=engine.style(root)!!; style.column_min=ly::GridMin.MIN_CONTENT; engine.set_style(root,style)!!;
    engine.compute(root,{ly::definite(120),ly::definite(20)})!!;
    near(engine.bounds(children[0])!!.width,80,"min-content grid honors intrinsic lower bound");
    near(engine.bounds(children[1])!!.width,40,"remaining fractional grid track receives residual space");
    style.column_min=ly::GridMin.MAX_CONTENT; engine.set_style(root,style)!!;
    engine.compute(root,{ly::definite(120),ly::definite(20)})!!;
    near(engine.bounds(children[0])!!.width,80,"max-content grid uses content maximum");
    near(engine.bounds(children[1])!!.width,20,"max-content grid does not invent fractional growth");
    engine.clear()!!;
    root=engine.request_measured({.width=ly::pixels(10),.height=ly::pixels(10),.padding=8})!!;
    Context context;
    bool succeeded=true;
    if (catch err=measured::compute{Context}(engine,root,{ly::max_content(),ly::max_content()},&context,&oversized)) succeeded=false;
    check(succeeded,"finite negative available space from oversized padding must reach measurement");
    check(context.negative_seen > 0,"oversized padding produces an observable signed constraint");
    near(engine.bounds(root)!!.width,16,"padding enforces border-box minimum after negative available space");
}
fn void device_edges(ly::Engine engine)
{
    engine.clear()!!;
    ly::LayoutId[2] children;
    children[0]=engine.request({.width=ly::pixels(0),.grow=1,.height=ly::pixels(20)})!!;
    children[1]=engine.request(engine.style(children[0])!!)!!;
    ly::LayoutId root=engine.request({.width=ly::pixels(101),.height=ly::pixels(20)},children[..])!!;
    engine.compute(root,{ly::definite(101),ly::definite(20)})!!;
    near(engine.bounds(children[0])!!.width,50,"absolute edge tie rounds toward zero");
    near(engine.bounds(children[1])!!.x,50,"coincident edges snap to same position"); near(engine.bounds(children[1])!!.width,51,"far edge closes total extent");
    engine.compute(root,{ly::definite(101),ly::definite(20)},{1,16,false})!!;
    near(engine.bounds(children[0])!!.width,50.5f,"raw comparison mode exposes fractional flex share");
    engine.compute(root,{ly::definite(101),ly::definite(20)},{1.25f,16,true})!!;
    near(engine.bounds(root)!!.width,100.8f,"authored root length snaps before fractional-scale layout");
    near(engine.bounds(children[0])!!.width,50.4f,"fractional DPI returns logical snapped size");

    engine.clear()!!;
    ly::LayoutId first=engine.request({.width=ly::pixels(0),.grow=1,.height=ly::pixels(20)})!!;
    ly::LayoutId second=engine.request(engine.style(first)!!)!!;
    children={first,second};
    ly::LayoutId nested=engine.request({.width=ly::pixels(0),.grow=1,.height=ly::pixels(20)},children[..])!!;
    children[0]=engine.request(engine.style(first)!!)!!; children[1]=nested;
    root=engine.request({.width=ly::pixels(101),.height=ly::pixels(20)},children[..])!!;
    engine.compute(root,{ly::definite(101),ly::definite(20)})!!;
    near(engine.bounds(nested)!!.x,50,"parent edge is rounded independently");
    near(engine.bounds(second)!!.x,76,"nested absolute origin accumulates unrounded parents");
    near(engine.relative_bounds(second)!!.x,26,"published relative bounds agree with final absolute positions");

    engine.clear()!!;
    ly::LayoutId measured_leaf=engine.request_measured({.width=ly::pixels(1.4f)})!!;
    children[0]=measured_leaf;
    root=engine.request({.width=ly::pixels(10)},children[:1])!!;
    Context context;
    measured::compute{Context}(engine,root,{ly::max_content(),ly::max_content()},&context,&measure,{1.5f,16,true})!!;
    check(context.calls > 0 && context.known_seen > 0,"native measurement receives logical known-dimension passes");
    near(engine.bounds(measured_leaf)!!.width,2.0f/1.5f,"authored width remains device-snapped");
    near(engine.bounds(measured_leaf)!!.height,2.0f/1.5f,"measured logical height rounds up before layout");
}
fn void native_admission()
{
    raw::Node[1] packets={{.parent=uint::max,.style=backend::pack(ly::resolve_style({},ly::DEFAULT_OPTIONS)!!)}};
    raw::Node valid=packets[0]; raw::Space space={2,2,0,0};
    raw::Bounds[1] output={{999,999,999,999}}; RawContext context;
    check(raw::compute(1,&packets[0],1,&space,&invalid_result,&context,&output[0],1) != 0 && !context.calls && output[0].x==999,"native rich wrong version rejects before callback/output");
    packets[0].style.wrap=99;
    check(raw::compute(2,&packets[0],1,&space,&invalid_result,&context,&output[0],1) != 0,"native rich wrap enum rejected");
    packets[0]=valid; packets[0].style.width.kind=99;
    check(raw::compute(2,&packets[0],1,&space,&invalid_result,&context,&output[0],1) != 0,"native rich dimension enum rejected");
    packets[0]=valid; packets[0].style.border.left={2,0.1f};
    check(raw::compute(2,&packets[0],1,&space,&invalid_result,&context,&output[0],1) != 0,"native rich percentage border rejected");
    packets[0]=valid; packets[0].style.has_aspect_ratio=2;
    check(raw::compute(2,&packets[0],1,&space,&invalid_result,&context,&output[0],1) != 0,"native rich optional flag rejected");
    packets[0]=valid; packets[0].style.column_start={1,66};
    check(raw::compute(2,&packets[0],1,&space,&invalid_result,&context,&output[0],1) != 0,"native rich grid range rejected");
    check(!context.calls && output[0].x == 999,"native admission rejects before user callback or output publication");
    packets[0]=valid;
    check(raw::compute(2,&packets[0],1,&space,&invalid_result,&context,&output[0],1) != 0 && context.calls == 1 && output[0].x == 999,"native rich output validator rejects infinite callback result atomically");
}
fn void frame_migration_goldens(ly::Engine engine)
{
    engine.clear()!!;
    ly::LayoutId[2] children;
    children[0]=engine.request({.height=ly::pixels(20),.shrink=1,.overflow_x=ly::Overflow.CLIP,.intrinsic={36,14}})!!;
    children[1]=engine.request({.width=ly::pixels(50),.height=ly::pixels(20),.shrink=1})!!;
    ly::LayoutId root=engine.request({.width=ly::pixels(60),.height=ly::pixels(20)},children[..])!!;
    engine.compute(root,{ly::definite(60),ly::definite(20)})!!;
    near(engine.bounds(children[0])!!.width,36,"native clip preserves intrinsic automatic minimum");
    near(engine.bounds(children[1])!!.width,24,"native remaining shrink respects first intrinsic minimum");
    ly::Style style=engine.style(children[0])!!; style.overflow_x=ly::Overflow.SCROLL;
    engine.set_style(children[0],style)!!; engine.compute(root,{ly::definite(60),ly::definite(20)})!!;
    near(engine.bounds(children[0])!!.width,25,"native scroll disables auto minimum and edge-snaps shrink share");
    near(engine.bounds(children[1])!!.width,35,"native snapped far edge preserves total width");

    engine.clear()!!;
    children[0]=engine.request({.width=ly::pixels(20),.height=ly::pixels(120),.margin={.top=ly::margin_auto(),.bottom=ly::margin_pixels(5)}})!!;
    root=engine.request({.width=ly::pixels(100),.height=ly::pixels(100),.align_items=ly::Align.END},children[:1])!!;
    engine.compute(root,{ly::definite(100),ly::definite(100)})!!;
    near(engine.bounds(children[0])!!.y,-25,"native cross auto margin absorbs negative free space");

    engine.clear()!!;
    children[0]=engine.request({.width=ly::pixels(60),.height=ly::pixels(60)})!!;
    children[1]=engine.request(engine.style(children[0])!!)!!;
    root=engine.request({.width=ly::pixels(100),.height=ly::pixels(100),.wrap=ly::WrapMode.WRAP_REVERSE,
        .gap={0,10},.align_items=ly::Align.START,.align_content=ly::ContentAlign.SPACE_EVENLY},children[..])!!;
    engine.compute(root,{ly::definite(100),ly::definite(100)})!!;
    near(engine.bounds(children[1])!!.y,0,"native distributed overflow uses safe physical start under reversed wrap");
}
fn void run()
{
    gpui::App* app=mem::new(gpui::App); defer mem::free(app); app.init()!!;
    ly::Registry registry; registry.init(app)!!; ly::Engine engine=registry.create()!!;
    geometry(engine); device_edges(engine); native_admission(); frame_migration_goldens(engine);
    engine.release()!!; registry.close()!!; app.close()!!;
    io::printn("Native layout style V119 checks passed: rich GPUI fields, grid placement, logical measured constraints, fractional DPI edges and native packet rejection");
}

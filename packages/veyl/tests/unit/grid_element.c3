module grid_element_checks;
import gpui,ui,ui::elements,ui::layout,ui::layout::measured,ui::style,ui::dynamic,input,ownership,std::math,std::io,libc;
alias el=module ui::elements;
alias ly=module ui::layout;
alias st=module ui::style;
excuse { MEASURE_FAILED }
struct MeasureState { bool fail;uint calls; }
fn ly::Size? fit_measure(MeasureState* state,ly::LayoutId id,ly::Measurement input)
{
    state.calls++;if(state.fail)return MEASURE_FAILED~;
    return {input.known.width.known ? input.known.width.pixels : (input.available.width.kind==ly::SpaceKind.MIN_CONTENT ? 20 : 80),10};
}
fn void check(bool value,String message){if(!value){io::eprintfn("GRID ELEMENT CHECK FAILED: %s",message);libc::exit(1);}}
fn void near(float actual,float expected,String message){if(math::abs(actual-expected)>=0.001f)io::eprintfn("actual%f expected%f",actual,expected);check(math::abs(actual-expected)<0.001f,message);}
macro bool @fault_is(#expression,fault expected){if(catch err=#expression)return err==expected;return false;}
fn el::Element cell(uint key)=>el::box((el::Key)key,0).height(el::content()).bg(ui::rgb(0x224466));
fn void values()
{
    ly::GridTrack[2] authored={ly::track_pixels(50),ly::track_fr(2)};
    ly::GridTracks copied=ly::grid_tracks(authored[..])!!;authored[0]=ly::track_pixels(999);
    check(copied.entries[0].min.value==50,"track slice copied immediately");
    ly::GridTracks repeated=ly::grid_repeat(16,ly::track_fr())!!;
    check(repeated.count==16 && @fault_is(ly::grid_repeat(17),ly::INVALID_STYLE),"bounded copied repeat");
    check(@fault_is(ly::track_minmax(ly::breadth_fr(1),ly::breadth_fr(1)).validate(),ly::INVALID_STYLE),"fraction cannot be track minimum");
    check(@fault_is(ly::track_pixels(-1).validate(),ly::INVALID_STYLE),"negative fixed track rejected");
    ly::Metric forged;*(uint*)&forged.kind=99;
    check(@fault_is(ly::track_fit(forged),ly::INVALID_STYLE),"fit-content does not coerce forged metric enum");
    el::Element grid=el::box((el::Key)1,0).grid(copied,{},10,5)!!;
    ly::Style mapped=grid.layout_style()!!;
    check(mapped.display==ly::Display.GRID && mapped.grid.enabled && mapped.grid.columns.count==2 && mapped.gap.width==10,"Element copied grid mapping");
    st::Refinement patch=st::refinement().grid(copied).with_grid_column({ly::grid_line(2),ly::grid_span(1)});
    el::Element refined=el::box((el::Key)2,0).refine(patch)!!;
    st::Style snapshot=refined.style_values()!!;
    check(snapshot.container==st::Container.GRID && snapshot.grid_options.columns.entries[0].min.value==50 && snapshot.grid_column.start.value==2,"copied design-system roundtrip");
    st::Refinement clear=st::refinement().with_grid_column({});
    check(patch.merge(clear)!!.resolve()!!.grid_column.start.kind==ly::GridPlacementKind.AUTO,"explicit placement clear wins");
    check(patch.merge(st::refinement().with_grid_options({}))!!.resolve()!!.grid_options.columns.count==0,"explicit copied grid tracks clear wins");
    check(refined.row(0,0).layout_style()!!.display==ly::Display.FLEX,"row explicitly changes display mode");
}
fn void geometry(el::Tree* tree)
{
    ly::GridTrack[2] cols={ly::track_pixels(50),ly::track_fr()};ly::GridTrack[2] rows={ly::track_pixels(40),ly::track_fr()};
    el::Element root=cell(1).grid(ly::grid_tracks(cols[..])!!,ly::grid_tracks(rows[..])!!,10,10)!!;
    tree.@frame({0,0,200,120},root;el::Frame f)
    {
        el::Node a=f.add(f.root()!!,cell(2))!!;el::Node b=f.add(f.root()!!,cell(3))!!;
        el::Node c=f.add(f.root()!!,cell(4))!!;el::Node d=f.add(f.root()!!,cell(5))!!;
        f.layout()!!;
        near(f.bounds(a)!!.width,50,"fixed first column");near(f.bounds(b)!!.x,60,"column gap");near(f.bounds(b)!!.width,140,"fraction consumes remaining width");
        near(f.bounds(c)!!.y,50,"row gap");near(f.bounds(d)!!.height,70,"fraction row consumes remaining height");
        f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
}
fn void responsive(el::Tree* tree,float width,float middle,float last)
{
    ly::GridTrack[3] authored={ly::track_pixels(40),ly::track_minmax(ly::breadth_pixels(80),ly::breadth_fr(1)),ly::track_fr(2)};
    el::Element root=cell(1).grid(ly::grid_tracks(authored[..])!!,ly::grid_repeat(1,ly::track_fr())!!,10,0)!!.inset(10);
    tree.@frame({0,0,width,100},root;el::Frame f)
    {
        el::Node a=f.add(f.root()!!,cell(2))!!;el::Node b=f.add(f.root()!!,cell(3))!!;
        el::Node nested=f.add(f.root()!!,cell(4).grid(ly::grid_repeat(2)!!,{},4,0)!!)!!;
        el::Node x=f.add(nested,cell(5))!!;el::Node y=f.add(nested,cell(6))!!;
        f.layout()!!;
        near(f.bounds(a)!!.x,10,"grid padding content origin");near(f.bounds(b)!!.width,middle,"minmax flexible minimum");near(f.bounds(nested)!!.width,last,"responsive fraction redistribution");
        near(f.bounds(y)!!.x-f.bounds(x)!!.x,(last-4)/2+4,"nested grid receives allocated responsive width");
        near(f.bounds(nested)!!.height,80,"nested grid row stretch");f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
}
fn void alignment(el::Tree* tree)
{
    el::Element root=cell(1).grid(ly::grid_repeat(1,ly::track_pixels(100))!!,ly::grid_repeat(1,ly::track_pixels(80))!!)!!.grid_align(ly::Align.END,ly::Align.CENTER)!!;
    ly::GridRange at={ly::grid_line(1),ly::grid_span(1)};
    tree.@frame({0,0,100,80},root;el::Frame f)
    {
        el::Element fixed=cell(2).width(el::px(20)).height(el::px(10)).grid_place(at,at)!!;
        el::Node inherited=f.add(f.root()!!,fixed)!!;fixed.key=(el::Key)3;
        el::Node own=f.add(f.root()!!,fixed.grid_self(ly::Align.START,ly::Align.END)!!)!!;f.layout()!!;
        near(f.bounds(inherited)!!.x,40,"grid justify-items maps horizontal centering");near(f.bounds(inherited)!!.y,70,"grid align-items maps vertical end");
        near(f.bounds(own)!!.x,80,"grid justify-self overrides container");near(f.bounds(own)!!.y,0,"grid align-self overrides container");
        f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
}
fn void auto_flow(el::Tree* tree,ly::GridFlow flow)
{
    bool column=flow==ly::GridFlow.COLUMN||flow==ly::GridFlow.COLUMN_DENSE;
    bool dense=flow==ly::GridFlow.ROW_DENSE||flow==ly::GridFlow.COLUMN_DENSE;
    ly::GridTracks cols=ly::grid_repeat(column ? 0 : 3,ly::track_pixels(50))!!;
    ly::GridTracks rows=ly::grid_repeat(column ? 3 : 0,ly::track_pixels(20))!!;
    el::Element root=cell(1).grid(cols,rows)!!.grid_auto(ly::grid_repeat(1,ly::track_pixels(50))!!,ly::grid_repeat(1,ly::track_pixels(20))!!,flow)!!;
    ly::GridRange span={.start=ly::grid_span(2)};
    tree.@frame({0,0,150,60},root;el::Frame f)
    {
        el::Element wide=column ? cell(2).grid_place({},span)!! : cell(2).grid_place(span)!!;
        (void)f.add(f.root()!!,wide)!!;wide.key=(el::Key)3;(void)f.add(f.root()!!,wide)!!;
        el::Node third=f.add(f.root()!!,cell(4))!!;f.layout()!!;
        near(column ? f.bounds(third)!!.x : f.bounds(third)!!.y,dense ? 0 : (column ? 50 : 20),"dense backfills earlier hole; sparse preserves cursor");
        near(column ? f.bounds(third)!!.y : f.bounds(third)!!.x,column ? 40 : 100,"auto placement span hole coordinate");
        f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
}
fn void placement_and_containing(el::Tree* tree)
{
    el::Element root=cell(1).grid(ly::grid_repeat(3,ly::track_pixels(50))!!,ly::grid_repeat(2,ly::track_pixels(30))!!,5,5)!!.inset(10);
    tree.@frame({10,20,200,100},root;el::Frame f)
    {
        el::Node last=f.add(f.root()!!,cell(2).grid_place({ly::grid_line(-2),ly::grid_line(-1)},{ly::grid_line(2),ly::grid_span(1)})!!)!!;
        el::Node overlay=f.add(f.root()!!,cell(3).absolute().left(el::px(7)).right(el::px(11)).top(el::px(3)).bottom(el::px(9)))!!;
        el::Node line_overlay=f.add(f.root()!!,cell(4).absolute().left(el::px(0)).right(el::px(0)).top(el::px(0)).bottom(el::px(0)).grid_place({ly::grid_line(2),ly::grid_line(3)},{ly::grid_line(1),ly::grid_line(2)})!!)!!;
        f.layout()!!;
        near(f.bounds(last)!!.x,130,"negative grid lines use explicit end");near(f.bounds(last)!!.y,65,"row line/span placement");
        near(f.bounds(overlay)!!.x,17,"absolute inset uses outer padding containing block");near(f.bounds(overlay)!!.width,182,"opposing insets stretch auto width");near(f.bounds(overlay)!!.height,88,"opposing block insets stretch auto height");
        near(f.bounds(line_overlay)!!.x,75,"absolute grid line containing block");near(f.bounds(line_overlay)!!.width,50,"absolute grid area width");
        f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
    el::Element mixed=root.label("own",1,ui::rgb(0xffffff));
    tree.@frame({0,0,200,100},mixed;el::Frame f)
    {
        el::Node a=f.add(f.root()!!,cell(2))!!;el::Node b=f.add(f.root()!!,cell(3))!!;
        el::Node over=f.add(f.root()!!,cell(4).absolute().width(el::px(12)).height(el::px(10)).right(el::px(5)).bottom(el::px(4)))!!;
        f.layout()!!;near(f.bounds(a)!!.width,50,"owncontent overlay preserves authored grid flow");near(f.bounds(b)!!.x,65,"owncontent preserves authored grid gaps");near(f.bounds(over)!!.x,183,"mixed content absolute anchor remains outer padding box");
        f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
    tree.@frame({0,0,200,100},mixed;el::Frame f)
    {
        el::Node flow=f.add(f.root()!!,cell(2))!!;
        el::Node over=f.add(f.root()!!,cell(3).absolute().left(el::px(0)).right(el::px(0)).top(el::px(0)).bottom(el::px(0)).grid_place({ly::grid_line(2),ly::grid_line(3)},{ly::grid_line(2),ly::grid_line(3)})!!)!!;
        f.layout()!!;
        near(f.bounds(flow)!!.x,10,"own content keeps authored flow origin");
        near(f.bounds(over)!!.x,65,"mixed own content absolute uses authored grid column and gap");
        near(f.bounds(over)!!.y,45,"mixed own content absolute uses authored row and gap");
        near(f.bounds(over)!!.width,50,"mixed authored grid containing block width");
        near(f.bounds(over)!!.height,30,"mixed authored grid containing block height");
        f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
}
fn void track_sizing(gpui::App* app)
{
    ly::Registry registry;registry.init(app)!!;defer registry.close()!!;
    ly::Engine engine=registry.create()!!;defer engine.release()!!;
    ly::LayoutId left=engine.request_measured({})!!;ly::LayoutId right=engine.request({})!!;ly::LayoutId[2] children={left,right};
    ly::GridTrack[2] cols={ly::track_fit(ly::metric_pixels(50))!!,ly::track_fr()};
    ly::Style style={.display=ly::Display.GRID,.width=ly::pixels(100),.height=ly::pixels(20),.grid={.columns=ly::grid_tracks(cols[..])!!,.enabled=true}};
    ly::LayoutId root=engine.request(style,children[..])!!;MeasureState state;
    measured::compute{MeasureState}(engine,root,{ly::definite(100),ly::definite(20)},&state,&fit_measure)!!;
    near(engine.bounds(left)!!.width,50,"fit-content caps max-content above min-content");near(engine.bounds(right)!!.width,50,"fit-content leaves fraction remainder");
    state.fail=true;check(@fault_is(measured::compute{MeasureState}(engine,root,{ly::definite(200),ly::definite(20)},&state,&fit_measure),MEASURE_FAILED),"late measure fault propagates");
    near(engine.bounds(left)!!.width,50,"late native measure failure preserves prior geometry");
    engine.clear()!!;
    left=engine.request({})!!;right=engine.request({})!!;children={left,right};
    cols={ly::track_rem(2),ly::track_percent(0.25f)};style={.display=ly::Display.GRID,.width=ly::pixels(200),.height=ly::pixels(20),.grid={.columns=ly::grid_tracks(cols[..])!!,.enabled=true}};
    root=engine.request(style,children[..])!!;engine.compute(root,{ly::definite(200),ly::definite(20)},{1.5f,16,true})!!;
    near(engine.bounds(left)!!.width,32,"rem track resolves using explicit rem size and density");near(engine.bounds(right)!!.width,50,"percentage track uses scaled content size");near(engine.bounds(right)!!.x,32,"resolved track edges return logical coordinates");
    style.grid.columns.entries[0]=ly::track_pixels(5.25f);engine.set_style(root,style)!!;engine.compute(root,{ly::definite(200),ly::definite(20)},{1.5f,16,true})!!;
    near(engine.bounds(left)!!.width,8.0f/1.5f,"absolute fractional track rounds in device space once");
    ly::Info before=engine.info()!!;style.grid.columns.count=17;
    check(@fault_is(engine.set_style(root,style),ly::INVALID_STYLE),"forged copied count rejects before engine mutation");check(engine.info()!!.revision==before.revision,"invalid tracks preserve engine revision");
}
fn void mixed_intrinsic_floor(el::Tree* tree)
{
    el::Element mixed=cell(2).grid(ly::grid_repeat(2,ly::track_pixels(50))!!,ly::grid_repeat(1,ly::track_pixels(10))!!,5,0)!!.inset(10).label("01234567890123456789",2,ui::rgb(0xffffff));
    tree.@frame({0,0,400,100},cell(1).column(0,0).align(el::Align.START);el::Frame f)
    {
        el::Node grid=f.add(f.root()!!,mixed)!!;
        el::Node over=f.add(grid,cell(3).absolute().left(el::px(0)).right(el::px(0)).top(el::px(0)).bottom(el::px(0)).grid_place({ly::grid_line(2),ly::grid_line(3)},{ly::grid_line(1),ly::grid_line(2)})!!)!!;
        f.layout()!!;
        near(f.bounds(grid)!!.width,260,"mixed grid retains own-content intrinsic width floor plus padding");
        near(f.bounds(grid)!!.height,34,"mixed grid retains max own-content and flow intrinsic height");
        near(f.bounds(over)!!.x,65,"intrinsically sized mixed grid keeps authored absolute containing column");
        near(f.bounds(over)!!.width,50,"absolute child does not resize authored track");
        f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
}
fn void block_and_input(el::Tree* tree)
{
    tree.set_scale(1.5f)!!;
    el::Element root=cell(1).block(5).scroll_y();
    tree.@frame({0,0,120,50},root;el::Frame f)
    {
        el::Node first=f.add(f.root()!!,cell(2).height(el::px(30)).width(el::px(50)).on_click((ui::Action)1))!!;
        el::Node second=f.add(f.root()!!,cell(3).height(el::px(30)).width(el::px(50)).on_click((ui::Action)2))!!;
        f.layout()!!;near(f.bounds(first)!!.x,5,"block content padding");near(f.bounds(second)!!.y,35,"real block vertical flow");f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
    el::Key[1] root_path={(el::Key)1};el::Key[2] first_path={(el::Key)1,(el::Key)2};el::Key[2] second_path={(el::Key)1,(el::Key)3};
    el::ElementId first=tree.find(first_path[..])!!;el::ElementId second=tree.find(second_path[..])!!;
    near(tree.scroll_info(tree.find(root_path[..])!!)!!.limit,20,"block content extents feed scroll");
    check(tree.hit(10,10)!!.id.equals(first),"logical hit geometry matches block paint");
    tree.focus(first)!!;(void)tree.key(input::Key.TAB,true)!!;check(tree.focused()!!.equals(second),"declaration focus order retained");
    input::Event point=tree.logical_event({.kind=input::Kind.MOVE,.x=15,.y=15})!!;near(point.x,10,"DPI pointer conversion remains logical");
    near(tree.quads()!![1].x,7.5f,"block quads receive physical density exactly once");tree.set_scale(1)!!;
    el::Element grid=cell(1).grid(ly::grid_repeat(2,ly::track_pixels(50))!!,ly::grid_repeat(2,ly::track_pixels(30))!!)!!.scroll_y();
    tree.@frame({0,0,100,30},grid;el::Frame f)
    {
        (void)f.add(f.root()!!,cell(2).grid_place({ly::grid_line(2),ly::grid_span(1)},{ly::grid_line(1),ly::grid_span(1)})!!.on_click((ui::Action)1))!!;
        (void)f.add(f.root()!!,cell(3).grid_place({ly::grid_line(1),ly::grid_span(1)},{ly::grid_line(1),ly::grid_span(1)})!!.on_click((ui::Action)2))!!;
        (void)f.add(f.root()!!,cell(4).grid_place({ly::grid_line(1),ly::grid_span(1)},{ly::grid_line(2),ly::grid_span(1)})!!)!!;
        f.finish()!!;
    }!!;
    first=tree.find(first_path[..])!!;second=tree.find(second_path[..])!!;
    check(tree.hit(10,10)!!.id.equals(second) && tree.quads()!![1].x==50,"grid placement changes spatial hits while preserving declared paint order");
    tree.focus(first)!!;(void)tree.key(input::Key.TAB,true)!!;check(tree.focused()!!.equals(second),"grid placement retains declaration focus order");
    near(tree.scroll_info(tree.find(root_path[..])!!)!!.limit,30,"grid tracks feed real scroll extent");
}
fn void copied_description(gpui::App* app,el::Tree* tree)
{
    ui::dynamic::Registry descriptions;descriptions.init(app)!!;defer descriptions.close()!!;
    ly::GridTrack[2] cols={ly::track_pixels(30),ly::track_fr()};
    el::Element source=cell(2).height(el::px(40)).grid(ly::grid_tracks(cols[..])!!)!!;
    ui::dynamic::AnyElement owned=descriptions.element(source)!!;defer owned.dispose();
    ui::dynamic::AnyElement stale=owned;source.grid_options.columns.entries[0]=ly::track_pixels(90);cols[0]=ly::track_pixels(100);
    tree.@frame({0,0,100,40},cell(1).column(0,0);el::Frame f)
    {
        el::Node grid=owned.attach(f,f.root()!!)!!;el::Node child=f.add(grid,cell(3))!!;(void)f.add(grid,cell(4))!!;f.layout()!!;
        near(f.bounds(child)!!.width,30,"owned Element copies entire checked grid description");f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
    check(@fault_is(stale.info(),ownership::STALE_HANDLE),"attach consumes exactly one checked description lease");
}
fn void run()
{
    values();gpui::App app;app.init()!!;defer app.close()!!;el::Tree tree;tree.init(&app)!!;defer tree.close()!!;geometry(&tree);
    responsive(&tree,350,90,180);responsive(&tree,260,80,100);alignment(&tree);
    auto_flow(&tree,ly::GridFlow.ROW);auto_flow(&tree,ly::GridFlow.ROW_DENSE);auto_flow(&tree,ly::GridFlow.COLUMN);auto_flow(&tree,ly::GridFlow.COLUMN_DENSE);
    placement_and_containing(&tree);mixed_intrinsic_floor(&tree);track_sizing(&app);block_and_input(&tree);copied_description(&app,&tree);
    io::printfn("Grid Element checks passed: copied tracks/refinement/ownership, nested responsive minmax/fit/rem/percent geometry, implicit dense flows, placement/containing blocks, DPI/scroll/hit/focus and atomic failure");
}

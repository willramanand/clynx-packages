module layout_authoring_checks;
import gpui,ui,ui::elements,ui::layout,ui::style,ui::dynamic,ui::layout::measured,ui::views,ui::view,gpui::entity,ownership,std::math,std::io,libc;
alias el=module ui::elements;
alias ly=module ui::layout;
alias st=module ui::style;
fn void check(bool value,String message){if(!value){io::eprintfn("LAYOUT AUTHORING FAILED: %s",message);libc::exit(1);}}
fn void near(float value,float expected,String message){if(math::abs(value-expected)>=0.001f)io::eprintfn("actual %f expected %f",value,expected);check(math::abs(value-expected)<0.001f,message);}
macro bool @fault_is(#expression,fault expected){if(catch err=#expression)return err==expected;return false;}
struct Probe { bool fail;uint calls; }
excuse { EXPECTED_MEASURE_FAILURE }
fn ly::Size? measure_box(Probe* probe,ly::LayoutId id,ly::Measurement input)
{probe.calls++;if(probe.fail)return EXPECTED_MEASURE_FAILURE~;return {20,10};}
fn void engine_metadata(gpui::App* app)
{
    ly::Registry registry;registry.init(app)!!;defer registry.close()!!;
    ly::Engine engine=registry.create()!!;defer engine.release()!!;
    ly::LayoutId leaf=engine.request_measured({.padding_edges={ly::metric_percent(0.1f),ly::metric_rem(0.5f),ly::metric_pixels(3),ly::metric_pixels(4)},.has_padding_edges=true,
        .border={ly::metric_pixels(0.1f),ly::metric_pixels(2),ly::metric_pixels(3),ly::metric_pixels(4)}})!!;
    ly::LayoutId[1] children={leaf};ly::LayoutId root=engine.request({.width=ly::pixels(200),.height=ly::pixels(80)},children[..])!!;
    Probe probe;measured::compute{Probe}(engine,root,{ly::definite(200),ly::definite(80)},&probe,&measure_box)!!;
    ly::BoxInsets before=engine.box_insets(leaf)!!;ly::Bounds bounds=engine.bounds(leaf)!!;
    near(before.content.left,21,"percentage padding uses actual containing width, with snapped minimum stroke");near(before.content.top,10,"native rem padding metadata");
    probe.fail=true;
    check(@fault_is(measured::compute{Probe}(engine,root,{ly::definite(100),ly::definite(40)},&probe,&measure_box),EXPECTED_MEASURE_FAILURE),"native callback failure propagated");
    near(engine.box_insets(leaf)!!.content.left,before.content.left,"failed solve preserves box metadata");near(engine.bounds(leaf)!!.width,bounds.width,"failed solve preserves bounds atomically");
    probe.fail=false;measured::compute{Probe}(engine,root,{ly::definite(200),ly::definite(80)},&probe,&measure_box,{1.5f,10,true})!!;
    near(engine.box_insets(leaf)!!.border.left,1.0f/1.5f,"native snapped border returns logical units at fractional scale");
    near(engine.box_insets(leaf)!!.content.top,10.0f/1.5f,"custom rem base and snap resolve before metadata returns logical units");
    ly::LayoutId stale=leaf;engine.clear()!!;check(@fault_is(engine.box_insets(stale),ly::STALE_LAYOUT_ID),"box metadata uses checked IDs");
}
fn void sizing(el::Tree* tree)
{
    float[2] widths={300,460};
    foreach(width:widths)
    {
    tree.@frame({0,0,width,90},el::box((el::Key)1,0).row(0,0).align(el::Align.START);el::Frame f)
    {
        el::Node first=f.add(f.root()!!,el::box((el::Key)2,20).flex_basis(ly::rem(2)).grow(1))!!;
        el::Node second=f.add(f.root()!!,el::box((el::Key)3,20).flex_basis(ly::pixels(40)).grow(1))!!;
        f.layout()!!;near(f.bounds(first)!!.width,width/2-4,"resizing panels reapplies rem basis and flex growth");near(f.bounds(second)!!.width,width/2+4,"resizing preserves distinct panel basis");f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
    }
    tree.@frame({0,0,200,90},el::box((el::Key)1,0).column(0,0).align(el::Align.START);el::Frame f)
    {
        el::Node first=f.add(f.root()!!,el::box((el::Key)2,50).width(el::percent(0.8f)).min_width(ly::rem(6)).max_width(ly::pixels(110)).min_height(ly::rem(1)).max_height(ly::pixels(22)))!!;
        el::Node second=f.add(f.root()!!,el::box((el::Key)3,0).height(el::content()).width(el::rem(2.5f)).aspect_ratio(2))!!;
        f.layout()!!;near(f.bounds(first)!!.width,110,"independent maximum width");near(f.bounds(first)!!.height,22,"independent min/max height");near(f.bounds(second)!!.height,20,"aspect derives auto height from rem width");f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
}
fn void own_content(el::Tree* tree)
{
    el::Element root=el::box((el::Key)1,0).column(0,0).label("A",1,ui::rgb(0x00ff00))
        .padding_edges({ly::metric_pixels(5),ly::metric_pixels(16),ly::metric_pixels(7),ly::metric_pixels(9)})
        .layout_borders({ly::metric_pixels(1),ly::metric_pixels(2),ly::metric_pixels(3),ly::metric_pixels(4)},ui::rgb(0xffffff))
        .gaps({ly::metric_rem(0.5f),ly::metric_pixels(6)});
    tree.@frame({0,0,100,60},root;el::Frame f)
    {
        el::Node first=f.add(f.root()!!,el::box((el::Key)2,8))!!;el::Node second=f.add(f.root()!!,el::box((el::Key)3,8))!!;f.layout()!!;
        near(f.bounds(first)!!.x,6,"mixed content children use native content box");near(f.bounds(first)!!.y,18,"mixed content top edge");near(f.bounds(second)!!.y,32,"typed gap survives mixed content wrapper");
        f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
    float min_x=1000;float min_y=1000;
    foreach(q:tree.quads()!!){if(q.r==0 && q.g==1 && q.b==0){min_x=math::min(min_x,q.x);min_y=math::min(min_y,q.y);}}
    near(min_x,6,"own text paint shares exact content left");near(min_y,29,"own text centers within asymmetric content height");
    bool border=false;foreach(q:tree.quads()!!)if(q.image_mode==5 && q.u==1 && q.v==2 && q.uw==3 && q.vh==4)border=true;
    check(border,"layout border paints the native resolved asymmetric strokes");
    tree.@frame({0,0,200,80},el::box((el::Key)1,0).column(0,0);el::Frame f)
    {
        el::Node leaf=f.add(f.root()!!,el::box((el::Key)2,40).width(el::px(100)).label("A",1,ui::rgb(0x00ff00))
            .padding_edges({ly::metric_percent(0.1f),{},{},{}}))!!;
        f.layout()!!;near(tree.state.nodes[leaf.index].layout_insets.content.left,20,"Frame carries native percentage padding based on containing width");
        f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
    min_x=1000;foreach(q:tree.quads()!!)if(q.g==1)min_x=math::min(min_x,q.x);
    near(min_x,20,"percentage content inset reaches actual text paint");
}
fn void descriptions(gpui::App* app,el::Tree* tree)
{
    ui::dynamic::Registry registry;registry.init(app)!!;defer registry.close()!!;
    el::Element source=el::box((el::Key)2,30).width(el::rem(5)).column(0,0).padding_edges({ly::metric_pixels(3),ly::metric_pixels(4),ly::metric_pixels(5),ly::metric_pixels(6)})
        .layout_borders({ly::metric_pixels(1),ly::metric_pixels(2),ly::metric_pixels(3),ly::metric_pixels(4)},{});
    ui::dynamic::AnyElement owned=registry.element(source)!!;defer owned.dispose();source.padding_lengths.left=ly::metric_pixels(99);
    tree.@frame({0,0,200,60},el::box((el::Key)1,0).column(0,0);el::Frame f)
    {
        el::Node parent=owned.attach(f,f.root()!!)!!;el::Node child=f.add(parent,el::box((el::Key)3,8))!!;f.layout()!!;
        near(f.bounds(parent)!!.width,80,"erased description preserves rem sizing");near(f.bounds(child)!!.x,4,"erased description owns copied edge+layout border");near(f.bounds(child)!!.y,6,"erased description copies top content inset");f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
}
struct CachedModel {bool fail;}
uint cached_renders;
fn void? cached_render(entity::Context{CachedModel} model,el::ComposeContext context)
{
    cached_renders++;CachedModel state=model.read()!;
    (void)context.add(el::box((el::Key)3,12).width(el::rem(2)).bg(ui::rgb(0x00ff00)))!;
    if(state.fail)return EXPECTED_MEASURE_FAILURE~;
}
fn void? draw_cached(el::Tree* tree,ui::views::CachedView cached,float ancestor_right,float left)
{
    tree.@frame({0,0,150,90},el::box((el::Key)1,0).column(0,0).clip().padding_edges({ly::metric_pixels(3),ly::metric_pixels(4),ly::metric_pixels(ancestor_right),ly::metric_pixels(6)});el::Frame f)
    {
        (void)cached.mount(f,f.root()!,el::box((el::Key)2,40).width(el::px(80)).column(0,0)
            .padding_edges({ly::metric_pixels(left),ly::metric_pixels(3),ly::metric_pixels(4),ly::metric_pixels(5)})
            .layout_borders({ly::metric_pixels(1),ly::metric_pixels(2),ly::metric_pixels(3),ly::metric_pixels(4)},ui::rgb(0xffffff)))!;
        f.finish()!;
    }!;
}
fn float green_x(el::Tree* tree) {foreach(q:tree.quads()!!)if(q.r==0 && q.g==1 && q.b==0)return q.x;return -1;}
fn void cached_geometry()
{
    gpui::App app;app.init()!!;defer app.close()!!;
    entity::Store{CachedModel} store;store.init(&app)!!;defer store.close()!!;
    entity::Entity{CachedModel} model=store.new((CachedModel){})!!;defer model.release()!!;
    ui::view::View{CachedModel} typed=ui::view::clone_entity{CachedModel}(&app,model,&cached_render)!!;
    ui::views::Registry erased;erased.init(&app)!!;defer erased.close()!!;
    ui::views::AnyView erased_view=ui::view::erase{CachedModel}(&erased,&typed)!!;defer erased_view.release()!!;
    ui::views::CacheRegistry registry;registry.init(&app)!!;defer registry.close()!!;
    ui::views::CachedView cached=registry.cache_clone(erased_view)!!;defer cached.release()!!;
    el::Tree tree;tree.init(&app)!!;defer tree.close()!!;
    draw_cached(&tree,cached,5,2)!!;check(cached_renders==1 && cached.info()!!.valid,"typed-layout cache captures actual subtree");
    near(green_x(&tree),6,"cached child uses exact padded border content origin");
    draw_cached(&tree,cached,5,2)!!;check(cached_renders==1 && cached.info()!!.hits==1,"typed-layout cache replays");near(green_x(&tree),6,"replay preserves content geometry");
    draw_cached(&tree,cached,9,2)!!;check(cached_renders==2,"ancestor right inset changes cache identity even with same wrapper bounds");
    draw_cached(&tree,cached,9,6)!!;check(cached_renders==3,"copied typed wrapper style changes cache identity");near(green_x(&tree),10,"changed padding reaches cached child origin");
    sz before=tree.quads()!!.len;
    model.@update(&app;entity::Context{CachedModel} context){context.set((CachedModel){true})!!;}!!;
    check(@fault_is(draw_cached(&tree,cached,9,12),EXPECTED_MEASURE_FAILURE),"failed replacement frame reports callback failure");
    check(tree.quads()!!.len==before && cached.info()!!.valid && !cached.info()!!.busy,"failed replacement preserves committed cache and scene");near(green_x(&tree),10,"failed replacement keeps old content geometry");
}
fn void run()
{
    st::Refinement patch=st::refinement().with_min_width(ly::rem(2)).with_max_height(ly::percent(0.5f)).with_flex_basis(ly::rem(3)).with_aspect_ratio({2,true})
        .with_padding_edges({{ly::metric_rem(1),ly::metric_pixels(2),ly::metric_percent(0.1f),ly::metric_pixels(4)},true})
        .layout_borders({ly::metric_pixels(1),ly::metric_pixels(2),ly::metric_pixels(3),ly::metric_pixels(4)},ui::rgb(0xffffff))
        .with_scrollbar_width(ly::metric_rem(0.5f)).with_gap_lengths({{ly::metric_rem(1),ly::metric_pixels(3)},true});
    check(patch.has(st::Field.MIN_WIDTH)!! && patch.has(st::Field.GAP_LENGTHS)!! && !patch.has(st::Field.WIDTH)!!,"high fields never alias width flags");
    check(!patch.unset(st::Field.MIN_WIDTH)!!.has(st::Field.MIN_WIDTH)!!,"high field unset");
    check(!st::refinement().inherit(patch)!!.has(st::Field.GAP_LENGTHS)!!,"layout is not inherited");
    check(@fault_is(st::refinement().with_aspect_ratio({0,true}).validate(),st::INVALID_REFINEMENT),"present zero aspect rejects before publication");
    check(@fault_is(st::refinement().with_scrollbar_width(ly::metric_percent(0.1f)).validate(),st::INVALID_REFINEMENT),"scrollbar width requires absolute metric");
    check(@fault_is(patch.has(st::Field.RESERVED60),st::INVALID_REFINEMENT),"reserved enum rejects");
    st::Refinement invalid;invalid.extended_fields=1UL<<63;
    check(@fault_is(invalid.merge(patch),st::INVALID_REFINEMENT),"unknown high flags reject");
    el::Element authored=el::box((el::Key)2,0).height(el::content()).row(0,0).refine(patch)!!;
    el::Element copied=el::box((el::Key)3,0).row(0,0).refine(authored.style_values()!!.refinement())!!;
    ly::Style mapped=copied.layout_style()!!;
    check(mapped.min_size.width.kind==ly::DimensionKind.REM && mapped.max_size.height.kind==ly::DimensionKind.PERCENT && mapped.basis.value==3 && mapped.has_aspect_ratio && mapped.padding_edges.right.kind==ly::MetricKind.PERCENT && mapped.border.bottom.value==4 && mapped.scrollbar_width.value==0.5f && mapped.gap_lengths.width.value==1,"snapshot preserves typed layout fields");
    st::Refinement cleared=patch.merge(st::refinement().with_min_width({}).with_aspect_ratio({}).with_padding_edges({}).with_layout_border({}).with_scrollbar_width({}).with_gap_lengths({}))!!;
    ly::Style clear_style=el::box((el::Key)4,0).row(0,0).refine(cleared)!!.layout_style()!!;
    check(clear_style.min_size.width.kind==ly::DimensionKind.AUTO && clear_style.max_size.height.kind==ly::DimensionKind.PERCENT && !clear_style.has_aspect_ratio && !clear_style.has_padding_edges && !clear_style.border.left.value && !clear_style.scrollbar_width.value && !clear_style.has_gap_lengths,"later explicit clears preserve unrelated high fields");
    check(!el::box((el::Key)1,0).border(3,{}).layout_style()!!.border.left.value,"legacy border is paint-only");
    gpui::App app;app.init()!!;defer app.close()!!;el::Tree tree;tree.init(&app)!!;defer tree.close()!!;
    el::Element root=el::box((el::Key)1,0).column(0,0).padding_edges({ly::metric_pixels(5),ly::metric_rem(1),ly::metric_pixels(7),ly::metric_pixels(9)})
        .layout_borders({ly::metric_pixels(1),ly::metric_pixels(2),ly::metric_pixels(3),ly::metric_pixels(4)},ui::rgb(0xffffff)).scroll_xy().scrollbar_width(ly::metric_pixels(10));
    tree.@frame({0,0,200,100},root;el::Frame f)
    {
        el::Node child=f.add(f.root()!!,el::box((el::Key)2,150).width(el::rem(20)))!!;f.layout()!!;
        near(f.bounds(child)!!.x,6,"asymmetric padding+border x");near(f.bounds(child)!!.y,18,"rem padding+border y");
        ly::BoxInsets box=tree.state.nodes[0].layout_insets;
        near(box.content.right,20,"right includes scrollbar");near(box.content.bottom,23,"bottom includes scrollbar");
        near(tree.state.nodes[0].scroll_max,91,"vertical scroll uses content box");near(tree.state.nodes[0].scroll_max_x,146,"horizontal scroll uses content box");
        f.prepaint()!!;f.paint()!!;f.commit()!!;
    }!!;
    sizing(&tree);own_content(&tree);descriptions(&app,&tree);engine_metadata(&app);cached_geometry();
    io::printfn("Layout authoring checks passed");
}

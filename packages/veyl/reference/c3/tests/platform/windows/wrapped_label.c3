module native_wrapped_label_checks;
import ui, ui::elements @public, gpui, text @public, platform::windows::dwrite @public, font_fixture, std::io, libc;
alias el=module ui::elements;
alias dw=module platform::windows::dwrite;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("NATIVE WRAPPED LABEL V146 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn ui::Rect? draw(el::Tree* tree,el::Element description,float width,float expected_height)
{
    ui::Rect result;
    tree.@frame({10,20,width,120},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=frame.add(frame.root()!,description)!;
        el::Node sibling=frame.add(frame.root()!,el::box((el::Key)3,5))!;
        frame.layout()!; result=frame.bounds(node)!;
        io::printfn("Actual responsive label: viewport %.3f, bounds %.3fx%.3f, raster %.3fx%.3f",width,result.width,result.height,frame.tree.state.nodes[node.index].text_run.width,frame.tree.state.nodes[node.index].text_run.height);
        check(result.height==expected_height && frame.bounds(sibling)!.y==result.y+expected_height,"Measured wrapped height controls following sibling flow");
        check(frame.tree.state.staging.atlas.wrapped_count==1 && !frame.tree.state.staging.atlas.count,"Probes publish no raster entries; final bounds prepare one wrapped cache entry");
        frame.prepaint()!; frame.paint()!; frame.commit()!;
    }!;
    return result;
}
fn void run()
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::LIGATURE[..])!!;
    text::Font font=file.select("GPUI-C3-LigatureFont")!!;
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    el::Element description=el::box((el::Key)2,0).height(el::content()).shaped_label("ABAB",20,ui::rgb(0xffffff)).font(font).text_wrap().on_click((ui::Action)1);
    ui::Rect narrow=draw(&tree,description,19,40)!!;
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    check(narrow.width==19 && tree.hit(11,59)!!.id.equals(id) && tree.quads()!!.len==1,"Wrapped geometry reaches committed hit bounds and one glyph quad");
    ui::Rect wide=draw(&tree,description,40,20)!!;
    check(wide.width==40 && tree.find(path[..])!!.equals(id) && tree.state.scene.atlas.wrapped_cache[0].result.plan.count==1,"Resize reflows to one row and retains keyed identity");
    (void)draw(&tree,description.width(el::percent(0.5f)).inset(2).clip(),40,44)!!;
    check(tree.state.scene.atlas.wrapped_cache[0].result.run.width==16 && tree.quads()!![0].x>=10 && tree.quads()!![0].x+tree.quads()!![0].width<=30,"Percentage width and padding use final content width with ordinary node clipping");
    (void)draw(&tree,description.width(el::px(0)),40,40)!!;
    check(tree.state.scene.atlas.wrapped_cache[0].result.run.width==0,"Known zero content width preserves complete clusters");
    el::Element natural=description; natural.self_alignment=el::Align.START; natural.has_self_alignment=true;
    ui::Rect intrinsic=draw(&tree,natural,100,20)!!;
    check(intrinsic.width==36,"Unconstrained natural width retains original single-line advance");
    text::FontFeature[1] off={text::feature("liga",0)!!}; text::Font plain=font.with_features(text::font_features(off[..])!!)!!;
    text::FontRun[2] runs={{2,font},{2,plain}};
    (void)draw(&tree,description.font_runs(runs[..]),19,60)!!;
    check(tree.state.scene.atlas.wrapped_cache[0].result.plan.count==3,"Captured mixed-font/feature ranges share responsive measurement and raster");
    el::Tree sample; sample.init(&app)!!; sample.state.measurement=true;
    sample.@frame({0,0,19,0},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=frame.add(frame.root()!!,description)!!;
        frame.layout()!!;
        check(frame.bounds(node)!!.height==40 && !sample.state.staging.atlas.wrapped_count && !sample.state.staging.atlas.count && !sample.state.nodes[node.index].text_run.pixel_width,"Measurement-only tree computes responsive height without any raster/cache publication");
    }!!;
    sample.close()!!;
    tree.@frame({10,20,50,120},el::box((el::Key)1,0).row(0,0).align(el::Align.START);el::Frame frame)
    {
        el::Node node=frame.add(frame.root()!!,description.width(el::content().between(0,100)).grow(1).shrink(1))!!;
        el::Node fixed=frame.add(frame.root()!!,el::box((el::Key)3,5).width(el::px(20)))!!;
        frame.layout()!!;
        check(frame.bounds(node)!!.width==30 && frame.bounds(node)!!.height==40 && frame.bounds(fixed)!!.x==40,"Flex shrink resolves known text width before final row height");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({10,20,23,120},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node panel=frame.add(frame.root()!!,description.column(2,0))!!;
        (void)frame.add(panel,el::box((el::Key)4,6).width(el::px(10)))!!;
        frame.layout()!!;
        io::printfn("Mixed wrapped panel: %.3fx%.3f",frame.bounds(panel)!!.width,frame.bounds(panel)!!.height);
        check(frame.bounds(panel)!!.height==44 && frame.tree.state.nodes[panel.index].text_run.height==40,"Mixed child/text overlay measures wrapped own content at allocated width");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({10,20,19,25},el::box((el::Key)1,0).column(0,0).scroll_y();el::Frame frame)
    {
        (void)frame.add(frame.root()!!,description)!!; frame.finish()!!;
    }!!;
    el::Key[1] root_path={(el::Key)1};
    check(tree.scroll_info(tree.find(root_path[..])!!)!!.limit==15 && tree.quads()!![0].y+tree.quads()!![0].height<=45,"Wrapped height reaches scroll extent and inherited viewport clip");
    (void)draw(&tree,description.font_runs(runs[..]),19,60)!!;
    sz quads=tree.quads()!!.len;
    tree.@frame({10,20,0,120},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        char[130] long_line; foreach (i,&byte : long_line) *byte=i%2 ? 'B' : 'A';
        (void)frame.add(frame.root()!!,description.shaped_label((String)long_line[..],20,ui::rgb(0xffffff)))!!;
        check(@fault_is(frame.layout(),text::TEXT_FULL),"More than 64 responsive rows rejects honestly");
    }!!;
    check(tree.find(path[..])!!.equals(id) && tree.quads()!!.len==quads && tree.hit(11,79)!!.id.equals(id),"Failed responsive layout preserves committed identity/scene/hit geometry");
    tree.close()!!; app.close()!!; file.release()!!; fonts.close()!!;
    check(dw::live_objects==baseline,"Responsive label native references balance across solve/resize/failure");
    io::printn("Actual responsive V146 labels passed: native measured width/height, resize, percent/padding/zero/natural, font ranges, captured paint/hit and failed Frame rollback");
}

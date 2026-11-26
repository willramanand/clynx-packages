module frame_layout_checks;
import gpui @public, ui, image, ownership, std::io, libc;
import ui::elements @public;
alias el=module ui::elements;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("FRAME LAYOUT V120 CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void mixed_content(gpui::App* app)
{
    uint resources=app.live_resources;
    image::Registry images; images.init()!!;
    char[960] pixels; foreach (&byte : pixels) *byte=255;
    image::Owner picture=image::rgba(&images,20,12,pixels[..])!!;
    el::Tree tree; tree.init(app)!!;
    check(app.live_resources == resources+2,"Tree owns its engine registry and detaches both resources");
    tree.@frame({10,20,100,100},el::box((el::Key)1,0).column(0,0).align(el::Align.START); el::Frame frame)
    {
        el::Node panel=frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content()).column(3.5f,2)
            .label("ABC",1,ui::rgb(0xffffff)).picture(picture).on_click((ui::Action)1))!!;
        el::Node first=frame.add(panel,el::box((el::Key)3,8).width(el::px(30)))!!;
        el::Node second=frame.add(panel,el::box((el::Key)4,9).width(el::px(10)))!!;
        el::Node overlay=frame.add(panel,el::box((el::Key)5,2).width(el::px(2)).absolute().left(el::px(0)).top(el::px(0)))!!;
        frame.layout()!!;
        ui::Rect bounds=frame.bounds(panel)!!;
        check(bounds.x == 10 && bounds.y == 20 && bounds.width == 36 && bounds.height == 25,
            "Own image/text overlay child flow with max natural extent and authored snapped padding");
        check(frame.bounds(first)!!.x == 13 && frame.bounds(first)!!.y == 23 && frame.bounds(second)!!.y == 33,
            "Synthetic content layers preserve child flow and real content origin");
        check(frame.bounds(overlay)!!.x == 10 && frame.bounds(overlay)!!.y == 20,
            "Mixed content preserves original padding-box absolute containing block");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId committed=tree.find(path[..])!!;
    check(tree.hit(11,21)!!.id.equals(committed),"Mixed native geometry reaches committed hit map");
    bool painted=false; foreach (quad : tree.quads()!!) if (quad.image_mode == 1) painted=true;
    check(painted && tree.state.scene.images.count == 1,"Mixed native geometry reaches image paint/cache");
    sz quads=tree.quads()!!.len;
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,20).column(0,0).label("staging",1,ui::rgb(0xff0000)).picture(picture))!!;
        (void)frame.add(frame.root()!!,el::box((el::Key)3,20).width(el::percent(1e38f)))!!;
        check(@fault_is(frame.layout(),el::INVALID_ELEMENT),"Failed native solve rejects before frame phase advancement");
        check(@fault_is(frame.commit(),el::WRONG_PHASE),"Failed native solve cannot commit");
    }!!;
    check(tree.find(path[..])!!.equals(committed) && tree.hit(11,21)!!.id.equals(committed) && tree.quads()!!.len == quads && tree.state.scene.images.count == 1,
        "Failed mixed frame preserves scene, image cache, identity and committed input");
    tree.close()!!;
    check(app.live_resources == resources,"Tree releases native engine registry after aborted frame");
    picture.release()!!; images.close()!!;
}
fn void partial_init(gpui::App* app)
{
    uint resources=app.live_resources;
    app.live_resources=uint::max-1;
    el::Tree tree;
    check(@fault_is(tree.init(app),gpui::CAPACITY) && !tree.anchor && !tree.state && app.live_resources == uint::max-1,
        "Engine registry init failure reverses Tree resource admission without publishing partial Tree");
    app.live_resources=resources;
    tree.init(app)!!; tree.close()!!;
    check(app.live_resources == resources,"Failed-init Tree can subsequently initialize and close");
}
fn void infer_opt_out(gpui::App* app)
{
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!;
    tree.@frame({0,0,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.uniform_list(frame.root()!!,el::box((el::Key)2,0).height(el::content()).shrink(0),{4,20,0,false},handle,{.sizing=el::UniformSizing.INFER})!!;
        frame.layout()!!;
        check(frame.bounds(list)!!.height == 80,"Explicit shrink(0) opts out of inferred viewport flex shrink");
        frame.@uniform_rows(list; uint index, el::Node row) { (void)index; (void)row; }!!;
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.close()!!; handle.release()!!; scrolls.close()!!;
}
fn void snapped_scroll_margin(gpui::App* app)
{
    el::Tree tree; tree.init(app)!!;
    tree.@frame({0,0,50,10},el::box((el::Key)1,0).column(0,0).scroll_y(); el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,20).margin_bottom(el::margin_px(3.5f)))!!;
        frame.finish()!!;
    }!!;
    el::Key[1] path={(el::Key)1};
    check(tree.scroll_info(tree.find(path[..])!!)!!.limit == 13,
        "Scroll envelope uses the same authored snapped pixel margin as native sizing");
    tree.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    mixed_content(&app); partial_init(&app); infer_opt_out(&app); snapped_scroll_margin(&app);
    app.close()!!;
    io::printn("Frame layout V120 checks passed: default native mixed-content flow, snapped padding, absolute containing block, staged rollback, inferred shrink opt-out and engine cleanup");
}

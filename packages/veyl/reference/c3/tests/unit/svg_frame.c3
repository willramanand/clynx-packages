module svg_frame_checks;
import svg, image, gpui, gpu, ui, ui::elements, ui::custom, std::io, libc;
alias el=module ui::elements;
alias custom=module ui::custom;
excuse { PAINT_FAILED }
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("SVG FRAME V136 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
struct Value { image::Owner image; bool fail; }
struct Unit { bool ready; }
fn void Value.dispose(&self) { if (self.image.registry) self.image.release()!!; }
fn custom::Layout{Value,Unit,Unit}? request(Value* value,el::CustomContext context)
{
    check(@fault_is(context.sprite({},{}),el::WRONG_PHASE),"Custom image checks phase before source access");
    return {{20,10},{true}};
}
fn Unit? prepaint(Value* value,Unit* layout,el::CustomContext context) => {true};
fn void? paint(Value* value,Unit* layout,Unit* prepared,el::CustomContext context)
{
    context.sprite(value.image,{1,2,20,10},{0.2,0.4,0.8,0.5})!;
    if (value.fail) return PAINT_FAILED~;
}
fn void? bad_svg(el::Tree* tree,svg::Registry* vectors)
{
    tree.@frame({0,0,80,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)3,20))!;
        (void)svg::parse(vectors,"<svg>")!;
        frame.finish()!;
    }!;
}
fn void large_frames()
{
    svg::Registry vectors; vectors.init()!!;
    image::Registry images; images.init()!!;
    svg::Document document=svg::parse(&vectors,"<svg xmlns='http://www.w3.org/2000/svg' width='4' height='3'><rect width='4' height='3' fill='#804020'/></svg>")!!;
    image::Owner source=document.rasterize(&images,{1024,768})!!; document.release()!!;
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    tree.@frame({0,0,80,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,40).picture(source,el::ImageFit.STRETCH).on_click((ui::Action)1))!!;
        source.release()!!;
        frame.finish()!!;
    }!!;
    gpu::Quad quad=tree.quads()!![0]; image::Page[] pages=tree.image_pages()!!;
    check(quad.image_page == 1 && pages.len == 1 && pages[0].width == 1024 && pages[0].height == 768 && pages[0].pixels[0] == 128 && pages[0].pixels[3] == 255,"Large SVG frame routes exact copied pixels through existing lazy page packets");
    check(tree.hit(2,2)!!.action == (ui::Action)1,"Large SVG page preserves ordinary image hit behavior");
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    check(@fault_is(bad_svg(&tree,&vectors),svg::INVALID_SVG) && tree.find(path[..])!!.equals(id) && tree.quads()!![0].image_page == 1 && tree.image_pages()!![0].pixels.ptr == pages[0].pixels.ptr && tree.image_pages()!![0].pixels[0] == 128,"Failed SVG frame preserves the committed lazy page allocation and element identity");
    tree.@frame({0,0,80,40},el::box((el::Key)1,0);el::Frame frame) { frame.finish()!!; }!!;
    check(!tree.image_pages()!!.len,"A later successful frame retires unreferenced large SVG pages");
    tree.close()!!; app.close()!!; vectors.close()!!; images.close()!!;
}
fn void run()
{
    large_frames();
    svg::Registry vectors; vectors.init()!!;
    image::Registry images; images.init()!!;
    svg::Document document=svg::parse(&vectors,"<svg xmlns='http://www.w3.org/2000/svg' width='20' height='10'><rect width='20' height='10' fill='#804020'/></svg>")!!;
    image::Owner source=document.rasterize(&images,{20,10})!!; document.release()!!; vectors.close()!!;
    image::Owner custom_source=source.clone()!!;
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    tree.@frame({0,0,80,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,40).picture(source,el::ImageFit.CONTAIN).corners({3,4,5,6}).on_click((ui::Action)1))!!;
        source.release()!!;
        frame.finish()!!;
    }!!;
    gpu::Quad quad=tree.quads()!![0];
    check(quad.image_mode == 1 && quad.height == 40 && quad.corner_tl == 3 && tree.image_pixels()!![0] == 128,"Parsed SVG feeds existing image fit/corner packet and copied atlas after document/source release");
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    svg::Registry invalid; invalid.init()!!;
    check(@fault_is(bad_svg(&tree,&invalid),svg::INVALID_SVG) && tree.find(path[..])!!.equals(id) && tree.image_pixels()!![0] == 128,"Failed SVG frame preserves committed image and exact element identity"); invalid.close()!!;
    for (uint fail=0;fail<2;fail++)
    {
        tree.@frame({10,20,50,30},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
        {
            Value value={custom_source.clone()!!,fail != 0};
            (void)custom::adopt{Value,Unit,Unit}(frame,frame.root()!!,el::box((el::Key)2,20),&value,{.request=&request,.prepaint=&prepaint,.paint=&paint})!!;
            check(!value.image.registry,"Explicit custom adoption consumes only after successful admission");
            if (!fail) { frame.finish()!!; }
            else { frame.layout()!!; frame.prepaint()!!; check(@fault_is(frame.paint(),PAINT_FAILED),"Custom image paint fault propagates"); }
        }!!;
        quad=tree.quads()!![0];
        check(quad.x == 11 && quad.y == 22 && quad.r == 0.2f && quad.a == 0.5f && tree.image_pixels()!![0] == 128,"Custom image coordinates translate once and failed frame retains prior tint/pixels");
    }
    tree.close()!!; app.close()!!; custom_source.release()!!; images.close()!!;
    io::printn("SVG frame V136 checks passed: existing image/corner/fit/hit integration, scoped custom sprites, explicit adopted ownership and frame rollback");
}

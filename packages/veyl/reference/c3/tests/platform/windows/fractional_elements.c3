module native_frac_element_checks;
import text @public, ui, ui::elements, ui::dynamic, gpui, platform::windows::dwrite @public, fractional_text_checks, font_fixture, std::io;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
alias checks=module fractional_text_checks;
alias dw=module platform::windows::dwrite;
fn el::ElementId? field(el::Tree* tree)
{ el::Key[2] path={(el::Key)1,(el::Key)2}; return tree.find(path[..]); }
fn void? draw_field(el::Tree* tree,text::Font font,float size)
{
    tree.@frame({10,20,100,60},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,40).text_field((ui::Action)1,"m0",size,{1,1},ui::rgb(0xffffff)).font(font))!;
        frame.finish()!;
    }!;
}
fn void run() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::METRICS[..])!!;
    text::Font font=file.select("GPUI-C3-MetricFont")!!;
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    draw_field(&tree,font,15.5f)!!;
    el::ElementId id=field(&tree)!!; ui::Rect caret=tree.text_caret(id)!!;
    checks::check(checks::near(caret.x,25) && checks::near(caret.height,15.5f),"Committed editor retains authored 15.5px advance and line height, including half-pixel caret centering");
    checks::check(tree.text_hit(id,25.5f,caret.y+caret.height/2)!!.offset==1,"Committed editor hit queries use the same fractional font size");
    ulong pixels=0; foreach (i,byte : tree.text_pixels()!!) pixels+=(ulong)byte*((ulong)i+1);
    float[6] invalid={0,-1,128.0001f,bitcast(0x7fc00000U,float),bitcast(0x7f800000U,float),bitcast(0xff800000U,float)};
    foreach (size : invalid)
    {
        checks::check(checks::@fault_is(draw_field(&tree,font,size),el::INVALID_ELEMENT),"Invalid fractional frame admission faults");
        checks::check(field(&tree)!!.equals(id) && tree.text_caret(id)!!.x==caret.x,"Invalid size preserves committed identity and editor geometry");
        ulong after=0; foreach (i,byte : tree.text_pixels()!!) after+=(ulong)byte*((ulong)i+1);
        checks::check(after==pixels,"Invalid frame preserves committed glyph atlas");
    }
    dynamic::Registry registry; registry.init(&app)!!;
    el::Element source=el::box((el::Key)2,40).text_field((ui::Action)1,"m0",15.5f,{1,1},ui::rgb(0xffffff)).font(font);
    dynamic::AnyElement owned=registry.element(source)!!; source.font_size=31;
    tree.@frame({10,20,100,60},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    { (void)owned.attach(frame,frame.root()!!)!!; frame.finish()!!; }!!;
    checks::check(!owned.registry && checks::near(tree.text_caret(field(&tree)!!)!!.x,25),"Owned AnyElement captures fractional size independently of caller mutation");
    registry.close()!!;
    text::TextRun[1] runs={{.length=3,.font=font,.color=ui::rgb(0xffffff)}};
    bool[2] modes={false,true};
    foreach (rich : modes)
    {
        tree.@frame({0,0,100,60},el::box((el::Key)1,0).column(0,0).align(el::Align.START);el::Frame frame)
        {
            el::Element description=el::box((el::Key)2,0).width(el::content()).height(el::content());
            description=rich ? description.styled_label("m0m",15.5f,runs[..]) : description.shaped_label("m0m",15.5f,ui::rgb(0xffffff)).font(font);
            el::Node node=frame.add(frame.root()!!,description)!!; frame.layout()!!;
            ui::Rect bounds=frame.bounds(node)!!;
            if (bounds.width!=39 || bounds.height!=16) io::printfn("Fractional intrinsic rich=%s: %.6f x %.6f",rich,bounds.width,bounds.height);
            checks::check(bounds.width==39 && bounds.height==16,"Plain and styled intrinsic measurement preserves 38.75px by 15.5px before device-pixel rounding");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
        checks::check(tree.quads()!!.len>0,"Fractional label produces committed actual native glyph paint");
    }
    tree.close()!!; app.close()!!; file.release()!!; fonts.close()!!;
    checks::check(dw::live_objects==baseline,"Fractional element/editor native owners balance");
    io::printn("Fractional elements V196 native passed: authored labels/style measurement, committed editor caret/hit, erased copies and failed-frame preservation");
}

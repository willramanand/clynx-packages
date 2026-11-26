module line_option_checks;
import text @public, ui, ui::elements @public, gpui, std::io, libc;
alias el=module ui::elements;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("LINE OPTIONS V142 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn void run()
{
    text::LineOptions natural=text::line_options()!!;
    check(!natural.height && !natural.tracking && text::line_options(1024,-128)!!.valid() && text::line_options(0,128)!!.valid(),"Natural defaults and inclusive option bounds validate");
    text::LineOptions[8] invalid={{-1,0},{1025,0},{0,-129},{0,129},
        {bitcast(0x7fc00000U,float),0},{bitcast(0x7f800000U,float),0},
        {0,bitcast(0x7fc00000U,float)},{0,bitcast(0x7f800000U,float)}};
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    foreach (option : invalid)
    {
        check(@fault_is(option.canonical(),text::INVALID_TEXT) && @fault_is(atlas.prepare("",20,{},option),text::INVALID_TEXT) && @fault_is(atlas.prepare_styled("",20,{},option),text::INVALID_TEXT) && !atlas.count && !atlas.styled_count,"Bad options reject before empty/native/cache publication");
    }
    text::LineOptions selected=text::line_options(40,3)!!;
    check(atlas.prepare("",20,{},selected)!!.height == 40 && atlas.prepare_styled("",20,{},selected)!!.height == 40,"Explicit empty line retains requested line height without raster work");
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    tree.@frame({0,0,100,50},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Element description=el::box((el::Key)2,0).shaped_label("AB",20,ui::rgb(0xffffff)).line_height(40).letter_spacing(3);
        el::Node node=frame.add(frame.root()!!,description)!!;
        description.text_options={};
        check(frame.tree.state.nodes[node.index].style.text_options.height == 40 && frame.tree.state.nodes[node.index].style.text_options.tracking == 3,"Frame owns copied line options after caller mutation");
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)3,0).shaped_label("AB",20,ui::rgb(0xffffff)).line_height(-1)),el::INVALID_ELEMENT),"Malformed line option rejects Frame admission");
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)3,0).label("AB",1,ui::rgb(0xffffff)).line_height(40)),el::INVALID_ELEMENT),"Bitmap labels reject unsupported line options instead of silently ignoring them");
    }!!;
    tree.close()!!; app.close()!!;
    io::printn("Line option V142 values passed: copied bounded natural/explicit heights, signed tracking, early empty/Frame rejection and captured options");
}

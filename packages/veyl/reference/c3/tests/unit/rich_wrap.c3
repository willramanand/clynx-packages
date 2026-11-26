module rich_wrap_checks;
import text @public, ui, ui::elements @public, gpui, std::io, libc;
alias el=module ui::elements;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("RICH WRAP V147 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn void run()
{
    check(text::row_alignment_offset(18,10,text::TextAlignment.CENTER)!!==-4 && text::row_alignment_offset(18,10,text::TextAlignment.END)!!==-8,"Oversized row alignment retains source negative offsets");
    check(text::row_alignment_offset(12,33,text::TextAlignment.CENTER)!!==10.5f && text::row_alignment_offset(12,33)!!==0,"Fractional and default alignment use exact row widths");
    text::TextAlignment invalid; *(uint*)&invalid=3;
    check(@fault_is(text::row_alignment_offset(1,10,invalid),text::INVALID_TEXT) && @fault_is(text::row_alignment_offset(-1,10),text::INVALID_TEXT),"Malformed alignment/row width rejects");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    check(@fault_is(atlas.prepare_wrapped_styled("",20,10,{},{},0,invalid),text::INVALID_TEXT) && !atlas.wrapped_styled_count,"Invalid rich alignment rejects even empty before publication");
    text::TextRun[2] styles={{.length=1,.color=ui::rgb(0xffffff)},{.length=1,.color=ui::rgb(0xff0000)}};
    el::Element description=el::box((el::Key)2,0).height(el::content()).styled_label("AB",20,styles[..]).text_wrap();
    description.text_alignment=el::TextAlign.END;
    check(el::valid_element(description),"Rich wrapped END alignment admits");
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    tree.@frame({0,0,20,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=frame.add(frame.root()!!,description)!!;
        styles[0].color=ui::rgb(0x000000); description.text_alignment=el::TextAlign.START;
        check(frame.tree.state.nodes[node.index].style.text_alignment==el::TextAlign.END && frame.tree.state.nodes[node.index].styled_runs.entries[0].color.r==1,"Frame owns styles and alignment before caller mutation");
    }!!;
    tree.close()!!; app.close()!!;
    io::printn("Rich wrap V147 values passed: exact signed/fractional row offsets, guarded alignment and copied rich Frame values");
}

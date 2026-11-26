module text_overflow_checks;
import text @public, ui, ui::elements @public, gpui, truncation_checks, std::io;
alias el=module ui::elements;
alias checks=module truncation_checks;
fn void run()
{
    char[2] affix={'A','B'};
    text::TextOverflow copied=text::text_overflow(text::TruncateFrom.MIDDLE,(String)affix[..])!!;
    affix[0]='C';
    checks::check(copied.enabled && copied.length==2 && copied.bytes[0]=='A' && copied.from==text::TruncateFrom.MIDDLE,"Descriptor affix/direction are copied values");
    checks::check(text::text_overflow(text::TruncateFrom.START,"")!!.enabled && text::text_overflow()!!.length==3,"Empty and default UTF8 affixes remain explicit");
    char[129] oversized; foreach (&byte : oversized) *byte='x';
    checks::check(checks::@fault_is(text::text_overflow(text::TruncateFrom.END,(String)oversized[..]),text::INVALID_TEXT) && checks::@fault_is(text::text_overflow(text::TruncateFrom.END,"\n"),text::INVALID_TEXT),"Descriptor affix capacity and controls reject");
    text::TextOverflow bad=copied; bad.length=129;
    checks::check(!bad.valid() && checks::@fault_is(bad.canonical(),text::INVALID_TEXT),"Forged copied overflow cannot bypass runtime admission");
    text::PhysicalLines lines=text::physical_lines("\nA\nB\n",2)!!;
    checks::check(lines.count==2 && lines.total==4 && lines.clamped && lines.lines[1].start==1,"Explicit physical prefix tracks total source lines without storing hidden rows");
    char[65] blanks; foreach (&byte : blanks) *byte='\n';
    lines=text::physical_lines((String)blanks[..],2)!!;
    checks::check(lines.count==2 && lines.total==66 && lines.clamped && checks::@fault_is(text::physical_lines((String)blanks[..]),text::TEXT_FULL),"Global clamp bounds many blank source lines; unlimited bounded contract unchanged");
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Element description=el::box((el::Key)2,0).shaped_label("AB",20,ui::rgb(0xffffff)).text_overflow(copied).line_clamp(2);
        el::Node node=frame.add(frame.root()!!,description)!!;
        description.overflow.bytes[0]='D'; description.max_text_lines=3;
        checks::check(tree.state.nodes[node.index].style.overflow.bytes[0]=='A' && tree.state.nodes[node.index].style.max_text_lines==2,"Frame admits copied overflow values and line budget");
        checks::check(checks::@fault_is(frame.add(frame.root()!!,el::box((el::Key)3,0).label("AB",1,ui::rgb(0xffffff)).text_overflow(copied)),el::INVALID_ELEMENT),"Bitmap labels reject unsupported overflow");
        checks::check(checks::@fault_is(frame.add(frame.root()!!,el::box((el::Key)3,0).shaped_label("AB",20,ui::rgb(0xffffff)).line_clamp(65)),el::INVALID_ELEMENT),"Unbounded descriptor line count rejects before layout");
        checks::check(checks::@fault_is(frame.add(frame.root()!!,description.text_overflow(bad)),el::INVALID_ELEMENT),"Forged affix rejects before capture");
        el::Element reset=description.label("AB",1,ui::rgb(0xffffff));
        checks::check(!reset.overflow.enabled && !reset.max_text_lines,"Bitmap label factory clears previous static overflow/clamp metadata");
        description.editable=true; description.accepts_focus=true; description.action=(ui::Action)1; description.rich=false;
        checks::check(!el::valid_element(description),"Editable text rejects static overflow/clamp controls");
    }!!;
    tree.close()!!; app.close()!!;
    io::printn("Text overflow V152 values passed: copied bounded affix/direction, global source prefix/total and strict static Frame admission");
}

module styled_text_checks;
import text @public, text::backend @public, gpui, ui, ui::elements @public, ui::dynamic @public, std::io, libc;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("STYLED TEXT V141 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn text::TextRun[2] styles(text::Font font)
{
    return {{.length=1,.font=font,.color=ui::rgb(0xff0000),.background=ui::rgb(0x0000ff),.has_background=true},
            {.length=1,.font=font,.color=ui::rgb(0x00ff00),.underline=text::decoration()!!,.strikethrough=text::decoration(2)!!.tint(ui::rgb(0xffffff))!!}};
}
fn void values()
{
    text::Font font=text::font()!!; text::TextRun[2] entries=styles(font);
    text::TextRuns copied=text::text_runs("AB",entries[..])!!;
    entries[0].color=ui::rgb(0xffffff);
    check(copied.entries[0].color.r == 1 && !copied.entries[0].color.g && copied.count == 2,"Paint run values copy foreground/background/decoration inputs");
    entries[1]=entries[0]; entries[0].background=ui::rgb(0x333333); entries[1].has_background=true;
    copied=text::text_runs("AB",entries[..])!!;
    check(copied.count == 2 && text::glyph_groups(copied).count == 1,"Background-only change keeps one glyph/shaping group");
    entries[0]=entries[1]; check(text::text_runs("AB",entries[..])!!.count == 1,"Identical adjacent paint runs coalesce");
    entries=styles(font); entries[0].color.a=-1;
    check(@fault_is(text::text_runs("AB",entries[..]),text::INVALID_TEXT),"Invalid foreground rejects");
    entries=styles(font); entries[0].background.r=2;
    check(@fault_is(text::text_runs("AB",entries[..]),text::INVALID_TEXT),"Invalid active background rejects");
    entries[0].has_background=false; entries[0].underline={.thickness=-1,.color={2,2,2,2}};
    copied=text::text_runs("AB",entries[..])!!;
    check(copied.entries[0].background.r == 0 && copied.entries[0].underline.thickness == 0,"Inactive paint storage canonicalizes without becoming style identity");
    entries[0].underline.enabled=true;
    check(@fault_is(text::text_runs("AB",entries[..]),text::INVALID_TEXT),"Malformed active decoration rejects");
    check(@fault_is(text::decoration(0),text::INVALID_TEXT) && @fault_is(text::decoration(129),text::INVALID_TEXT),"Decoration thickness has finite positive bounds");
    copied.count=17; check(@fault_is(copied.canonical("AB"),text::INVALID_TEXT),"Forged rich count rejects before slicing");
    text::TextRun[17] oversized;
    check(@fault_is(text::text_runs("AB",oversized[..]),text::INVALID_TEXT),"Oversized rich inputs reject before copy");
    entries=styles(font);
    check(@fault_is(text::text_runs("\u00e9",entries[..]),text::INVALID_TEXT),"Rich scalar split rejects");
    entries[0].font.features.count=17;
    check(@fault_is(text::text_runs("AB",entries[..]),text::INVALID_TEXT),"Forged nested feature count rejects");
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; dynamic::Registry registry; registry.init(&app)!!;
    entries=styles(font);
    dynamic::AnyElement erased=registry.element(el::box((el::Key)3,20).styled_label("AB",20,entries[..]))!!;
    entries[0].color=ui::rgb(0xffffff);
    tree.@frame({0,0,100,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=frame.add(frame.root()!!,el::box((el::Key)2,20).styled_label("AB",20,entries[..]))!!;
        entries[0].color=ui::rgb(0x000000);
        check(frame.tree.state.nodes[node.index].styled_runs.entries[0].color.r == 1 && !frame.tree.state.nodes[node.index].style.styled_runs.len,"Frame captures style values and clears caller slice");
        node=erased.attach(frame,frame.root()!!)!!;
        check(frame.tree.state.nodes[node.index].styled_runs.entries[0].color.r == 1 && frame.tree.state.nodes[node.index].styled_runs.entries[0].color.g == 0,"Erased description captures styles before later attachment");
        entries[0].color.a=-1;
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)4,20).styled_label("AB",20,entries[..])),text::INVALID_TEXT),"Bad rich style rejects before Frame admission");
    }!!;
    tree.close()!!; registry.close()!!; app.close()!!;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::StyledLine line={.count=1,.rectangle_count=2,.width=20,.height=20};
    line.layers[0]={{.x=1,.y=1,.pixel_width=10,.pixel_height=10},ui::rgb(0xff0000)};
    line.rectangles[0]={{0,0,20,20},ui::rgb(0x0000ff),false,false};
    line.rectangles[1]={{0,16,20,1},ui::rgb(0x00ff00),true,false};
    scene.styled_run(line,10,20)!!;
    check(scene.count == 3 && scene.quads[0].b == 1 && scene.quads[1].r == 1 && scene.quads[2].g == 1,"Scene paints backgrounds then glyphs then decorations");
    scene.count=scene.quads.len-1;
    check(@fault_is(scene.styled_run(line,10,20),ui::SCENE_FULL) && scene.count == scene.quads.len-1,"Failed layered Scene paint restores previous count");
    line.count=17; check(@fault_is(scene.styled_run(line,0,0),text::INVALID_TEXT),"Forged prepared layer count rejects");
}
fn void run()
{
    values();
    io::printn("Styled text V141 values passed: copied canonical paints, background-independent glyph groups, Frame/erased capture and transactional Scene order/capacity");
}

module font_run_checks;
import text @public, text::unicode, gpui, ui, ui::elements @public, ui::dynamic @public, std::io, libc;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("FONT RUN V140 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn void run()
{
    text::Font normal=text::font()!!; text::Font bold=text::font("Segoe UI",700)!!;
    text::FontRun[3] entries={{1,normal},{2,normal},{4,bold}};
    text::FontRuns copied=text::font_runs("A\u00e9\U0001f600",entries[..])!!;
    entries[0].font.weight=200;
    check(copied.count == 2 && copied.entries[0].length == 3 && copied.entries[0].font.weight == 400 && copied.entries[1].length == 4,"Copied scalar spans coalesce adjacent identical fonts");
    text::FontRun[1] bad={{1,normal}};
    check(@fault_is(text::font_runs("\u00e9",bad[..]),text::INVALID_TEXT),"Scalar split rejects");
    bad[0].length=3; check(@fault_is(text::font_runs("AB",bad[..]),text::INVALID_TEXT),"Overrun rejects before slicing");
    bad[0].length=0; check(@fault_is(text::font_runs("",bad[..]),text::INVALID_TEXT),"Zero-length entries reject");
    check(@fault_is(text::font_runs("A",{}),text::INVALID_TEXT) && !text::font_runs("",{})!!.count,"Exact coverage required; empty line has no spans");
    text::FontRun[17] excessive;
    foreach (i,&entry : excessive) *entry={1,i%2 ? normal : bold};
    check(@fault_is(text::font_runs("abcdefghijklmnopq",excessive[..]),text::INVALID_TEXT),"Input span limit rejects before copy");
    text::FontRuns maximum=text::font_runs("abcdefghijklmnop",excessive[:16])!!;
    check(maximum.count == 16,"Inclusive sixteen-span limit admits distinct fonts");
    text::FontRun[2] output={{99,normal},{99,normal}};
    check(@fault_is(copied.copy_entries("A\u00e9\U0001f600",output[:1]),text::TEXT_FULL) && output[0].length == 99,"Short output remains unchanged");
    copied.entries[15].length=uint::max;
    check(copied.canonical("A\u00e9\U0001f600")!!.entries[15].length == 0,"Unused storage canonicalizes");
    copied.count=17; check(@fault_is(copied.canonical("AB"),text::INVALID_TEXT),"Forged count rejects before slice");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    check(@fault_is(atlas.prepare_runs("AB",20,bad[..]),text::INVALID_TEXT) && !atlas.count,"Bad coverage rejects before native work/publication");
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    dynamic::Registry registry; registry.init(&app)!!;
    text::FontRun[2] styles={{1,normal},{1,bold}};
    dynamic::AnyElement erased=registry.element(el::box((el::Key)3,20).shaped_label("AB",20,ui::rgb(0xffffff)).font_runs(styles[..]))!!;
    styles[1].font.weight=900;
    tree.@frame({0,0,100,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node root=frame.root()!!;
        check(@fault_is(frame.add(root,el::box((el::Key)2,20).shaped_label("AB",20,ui::rgb(0xffffff)).font_runs(bad[..])),text::INVALID_TEXT),"Malformed runs reject node admission");
        check(@fault_is(frame.add(root,el::box((el::Key)2,20).text_field((ui::Action)1,"AB",20,{0,0},ui::rgb(0xffffff)).font_runs(styles[..])),el::INVALID_ELEMENT),"Run formatting is static-label-only");
        el::Node node=frame.add(root,el::box((el::Key)2,20).shaped_label("AB",20,ui::rgb(0xffffff)).font_runs(styles[..]))!!;
        styles[1].font.weight=100;
        check(frame.tree.state.nodes[node.index].font_runs.entries[1].font.weight == 900 && !frame.tree.state.nodes[node.index].style.run_styles.len,"Frame owns run values and clears caller slice");
        el::Node owned=erased.attach(frame,root)!!;
        check(frame.tree.state.nodes[owned.index].font_runs.entries[1].font.weight == 700,"Erased description captures borrowed runs before later attachment");
    }!!;
    check(!erased.registry,"Successful attachment consumes erased owner");
    registry.close()!!; tree.close()!!; app.close()!!;
    io::printn("Font run V140 values passed: bounded copied UTF8 coverage, scalar boundaries, coalescing, canonical fonts and static/erased Frame capture");
}

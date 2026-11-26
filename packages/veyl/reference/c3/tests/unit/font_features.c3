module font_feature_checks;
import text @public, gpui, ui, ui::elements @public, std::io, libc;
alias el=module ui::elements;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("FONT FEATURE V139 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn void run()
{
    text::FontFeatures empty;
    check(@fault_is(empty.calt_enabled(),text::FEATURE_ABSENT),"Absent feature remains distinct from explicitly disabled");
    text::FontFeatures disabled=text::disable_ligatures();
    check(!disabled.calt_enabled()!! && @fault_is(disabled.value("liga"),text::FEATURE_ABSENT),"Pinned disable_ligatures helper disables calt only");
    char[4] tag={'s','s','0','1'};
    text::FontFeature copied=text::feature((String)tag[..],uint::max)!!; tag[0]='X';
    text::FontFeature[3] entries={text::feature("calt",1)!!,text::feature("calt",0)!!,copied};
    text::FontFeatures selected=text::font_features(entries[..])!!; entries[0].value=0;
    check(selected.calt_enabled()!! && selected.count == 3 && selected.value("ss01")!! == uint::max,"Copied ordered pairs preserve duplicate/first lookup and full u32 values");
    text::FontFeature[3] output;
    check(selected.copy_entries(output[..])!! == 3 && output[0].value == 1 && output[1].value == 0 && output[2].tag[0] == 's',"Feature output values copy active tags in order");
    output[0]=text::feature("kern",7)!!;
    check(@fault_is(selected.copy_entries(output[:1]),text::TEXT_FULL) && output[0].value == 7,"Short output keeps caller data unchanged");
    String[6] invalid={"","abc","abcde","ab c","a-bc","ab\x00c"};
    foreach (name : invalid) check(@fault_is(text::feature(name),text::INVALID_TEXT),"Invalid four-byte feature tags reject");
    text::FontFeature[17] too_many;
    foreach (&entry : too_many) *entry=text::feature("ss01")!!;
    check(@fault_is(text::font_features(too_many[..]),text::INVALID_TEXT),"Feature count is bounded before copy");
    selected=disabled; selected.entries[15].tag[0]=255;
    check(text::same_features(selected.canonical()!!,disabled),"Unused storage does not alter canonical feature identity");
    text::Font base=text::font()!!; text::Font featured=base.with_features(disabled)!!;
    check(!text::same_font(base,featured) && text::same_font(featured,featured.canonical()!!),"Feature pairs participate in canonical font identity");
    selected.count=17;
    check(@fault_is(base.with_features(selected),text::INVALID_TEXT),"Forged count rejects before feature slicing");
    selected=disabled; selected.entries[0].tag[0]=' ';
    check(@fault_is(base.with_features(selected),text::INVALID_TEXT),"Forged active tag rejects");
    text::Font invalid_font=base; invalid_font.features=selected;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    check(@fault_is(atlas.prepare("",20,invalid_font),text::INVALID_TEXT) && !atlas.count,"Feature validation precedes empty-run culling and atlas publication");
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    tree.@frame({0,0,100,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)2,20).shaped_label("AB",20,ui::rgb(0xffffff)).font(invalid_font)),text::INVALID_TEXT),"Malformed feature values reject before node admission");
        el::Node node=frame.add(frame.root()!!,el::box((el::Key)2,20).shaped_label("AB",20,ui::rgb(0xffffff)).font(featured))!!;
        featured.features.entries[0].value=1;
        check(!frame.tree.state.nodes[node.index].style.font_face.features.calt_enabled()!!,"Frame owns copied feature settings after caller mutation");
    }!!;
    tree.close()!!; app.close()!!;
    io::printn("Font feature V139 values passed: copied bounded tags/parameters, ordered duplicate lookup, calt helper, canonical font identity and atomic Frame admission");
}

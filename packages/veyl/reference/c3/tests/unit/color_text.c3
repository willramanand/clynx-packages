module color_text_checks;
import text @public, ui, ui::elements @public, gpui, truncation_checks, std::io;
alias checks=module truncation_checks;
alias el=module ui::elements;
fn void run()
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::ColorRun none;
    checks::check(checks::@fault_is(atlas.color_snapshot(none),text::STALE_COLOR_RUN),"Unissued color handle fails before indexing private cache");
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    tree.@frame({0,0,100,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Element description=el::box((el::Key)2,0).shaped_label("AB",20,ui::rgb(0xffffff)).color_glyphs(true,1);
        el::Node node=frame.add(frame.root()!!,description)!!;
        description.color_palette=0; description.colored_text=false;
        checks::check(tree.state.nodes[node.index].style.colored_text && tree.state.nodes[node.index].style.color_palette==1,"Static color/palette options are copied at Frame admission");
        checks::check(checks::@fault_is(frame.add(frame.root()!!,description.color_glyphs(true,65536)),el::INVALID_ELEMENT),"Unbounded palette rejects before capture");
        checks::check(checks::@fault_is(frame.add(frame.root()!!,el::box((el::Key)3,0).label("AB",1,ui::rgb(0xffffff)).color_glyphs()),el::INVALID_ELEMENT),"Bitmap labels reject native color glyph controls");
        description.editable=true; description.accepts_focus=true; description.action=(ui::Action)1;
        checks::check(!el::valid_element(description.color_glyphs()),"Editable text rejects static color glyph option");
        description=description.label("AB",1,ui::rgb(0xffffff));
        checks::check(!description.colored_text && !description.color_palette,"Label factory clears previous native color metadata");
    }!!;
    tree.close()!!; app.close()!!;
    io::printn("Color text V153 values passed: unissued typed handles, copied static palette and strict Frame admission");
}

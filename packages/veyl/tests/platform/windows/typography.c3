// Independent authored font advances and private SDK getter checks. Headless:
// no native windows, desktop input, shell or preferences access.
module native_typography_checks;
import ui::typography @public,ui,ui::elements @public,ui::dynamic @public,text @public,text::backend @public,platform::windows::dwrite @public,font_fixture,gpui,ownership,std::math,std::io,libc;
alias typo=module ui::typography;alias el=module ui::elements;alias dyn=module ui::dynamic;alias dw=module platform::windows::dwrite;
fn void check(bool value,String message){if(!value){io::eprintfn("NATIVE TYPOGRAPHY V232 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void? draw(el::Tree* tree,typo::TextStyle* style,String value="A",float width=120)
{
    el::Element description=el::box((el::Key)2,60).width(el::px(width)).shaped_label(value,20,ui::rgb(0xffffff)).typography(style)!;
    tree.@frame({0,0,160,100},el::box((el::Key)1,100).column(0,0);el::Frame frame){(void)frame.add(frame.root()!,description)!;frame.finish()!;}!;
}
fn el::NodeData* node(el::Tree* tree)=>&tree.state.nodes[1];
fn typo::TextStyle style(text::Font font)=>typo::text_refinement().font(font).text_size(typo::rems(1.25f)).line_height(typo::relative(1.5f)).whitespace_nowrap().text_color(ui::rgb(0xffffff)).resolve()!!;
fn void font_components_and_paint()
{
 uint initial=dw::live_objects;text::FontRegistry fonts;fonts.init()!!;
 text::FontFile regular=text::font_bytes(&fonts,font_fixture::NARROW[..])!!;text::FontFile heavy=text::font_bytes(&fonts,font_fixture::BOLD[..])!!;
 text::FontFile[2] files={regular,heavy};text::FontSet collection=text::font_set(&fonts,files[..])!!;
 text::Font selected=collection.select("GPUI-C3-TestFont")!!;
 typo::TextStyle normal=style(selected);typo::TextStyle bold=normal.refine(typo::text_refinement().font_weight(700).italic().text_bg(ui::rgb(0x203040)).underline().line_through())!!;
 ushort[1] wide={'A'};dw::Layout layout;check(layout.open_font(wide[..],20,bold.font()!!)&&layout.font_weight()==700&&layout.font_slant()==2,"Independent DirectWrite format getters receive authored weight/italic after component refinement");layout.close();
 gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;
 draw(&tree,&normal)!!;check(math::abs(node(&tree).text_run.width-12)<0.01f&&node(&tree).text_run.height==30&&!node(&tree).style.rich,"Original regular600/1000-em advance and explicit rounded relative height reach committed plain frame");
 draw(&tree,&bold)!!;check(math::abs(node(&tree).text_run.width-18)<0.01f&&node(&tree).text_run.height==30&&node(&tree).styled_line.rectangle_count==3,"Original bold900/1000-em advance paints inherited background/underline/strike through actual rich engine");
 check(node(&tree).styled_runs.entries[0].font.weight==700&&node(&tree).styled_runs.entries[0].font.slant==text::Slant.ITALIC&&!node(&tree).style.typography_paint,"Copied admitted run retains authored components without borrowed paint storage");
 bold=bold.refine(typo::text_refinement().text_decoration_none())!!;draw(&tree,&bold)!!;check(node(&tree).styled_line.rectangle_count==2&&!node(&tree).styled_runs.entries[0].underline.enabled&&node(&tree).styled_runs.entries[0].strikethrough.enabled,"Source decoration-none removes underline only while strike/background remain");
 typo::TextStyle zero=normal.refine(typo::text_refinement().text_decoration_color(ui::rgb(0xff0000)).text_decoration_wavy().text_decoration_0())!!;
 draw(&tree,&zero)!!;check(!node(&tree).style.rich&&!node(&tree).style.typography_paint&&!node(&tree).styled_runs.count,"Author-preserved zero stroke takes actual no-paint plain fast path");
 tree.close()!!;app.close()!!;collection.release()!!;heavy.release()!!;regular.release()!!;fonts.close()!!;check(dw::live_objects==initial,"Native scoped formats/collections/Atlas owners release exactly to baseline");
}
fn void features_fallback_and_truncation()
{
 uint initial=dw::live_objects;text::FontRegistry fonts;fonts.init()!!;
 text::FontFile feature=text::font_bytes(&fonts,font_fixture::FEATURES[..])!!;text::Font selected=feature.select("GPUI-C3-FeatureFont")!!;
 typo::TextStyle current=style(selected);gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;
 draw(&tree,&current,"AB")!!;check(math::abs(node(&tree).text_run.width-30)<0.01f,"Independent authored GSUB default advances survive typography scalar mapping");
 text::FontFeature[1] entries={text::feature("calt",0)!!};current=current.refine(typo::text_refinement().font_features(text::font_features(entries[..])!!))!!;
 draw(&tree,&current,"AB")!!;check(math::abs(node(&tree).text_run.width-24)<0.01f&&node(&tree).style.font_face.features.value("calt")!!==0,"Font-feature-only refinement disables contextual alternate without dropping source/family");
 current=current.refine(typo::text_refinement().text_bg(ui::rgb(0x304050)).underline().text_decoration_wavy())!!;
 draw(&tree,&current,"AB")!!;check(math::abs(node(&tree).text_run.width-24)<0.01f&&node(&tree).styled_line.rectangle_count==2&&node(&tree).styled_runs.entries[0].underline.wavy,"Same selected feature geometry paints background plus source wavy underline");
 current=current.highlight(typo::highlight_style(typo::text_refinement().text_color({0,0,1,0.5f}),0.25f,true))!!;draw(&tree,&current,"AB")!!;
 check(math::abs(node(&tree).styled_line.layers[0].color.r-0.21404114f)<0.00001f&&node(&tree).styled_line.layers[0].color.b==1&&node(&tree).styled_line.layers[0].color.a==0.75f,"Source encoded-color highlight and fade reach actual committed native glyph layer paint");
 current=current.refine(typo::text_refinement().truncate())!!;draw(&tree,&current,"ABABAB",30)!!;
 check(node(&tree).style.clips&&!node(&tree).style.wrap_text&&node(&tree).style.overflow.enabled&&node(&tree).text_run.width<=30.01f&&node(&tree).text_length==6,"Typography truncate delegates constrained rendering while preserving original copied source");
 text::FontFile a=text::font_bytes(&fonts,font_fixture::ONLY_A[..])!!;text::FontFile b=text::font_bytes(&fonts,font_fixture::ONLY_B[..])!!;
 text::Font primary=a.select("GPUI-C3-OnlyA")!!;text::Font fallback_font=b.select("GPUI-C3-OnlyB")!!;
 text::Font[1] fallback_fonts={fallback_font};text::FontFallbacks fallback=text::font_fallback_sources(&fonts,fallback_fonts[..])!!;
 current=style(primary).refine(typo::text_refinement().font_fallbacks(fallback.downgrade()!!))!!;
 draw(&tree,&current,"B")!!;check(math::abs(node(&tree).text_run.width-18)<0.01f,"Fallback-only refinement transports authored900/1000-em missing-primary B source");
 tree.close()!!;app.close()!!;fallback.release()!!;a.release()!!;b.release()!!;feature.release()!!;fonts.close()!!;check(dw::live_objects==initial,"Feature/fallback/truncation work releases every native owner");
}
fn void borrowed_source_lifetime()
{
 uint initial=dw::live_objects;text::FontRegistry fonts;fonts.init()!!;text::FontFile file=text::font_bytes(&fonts,font_fixture::NARROW[..])!!;
 typo::TextStyle authored=style(file.select("GPUI-C3-TestFont")!!).refine(typo::text_refinement().text_bg(ui::rgb(0x304050)).underline())!!;
 gpui::App app;app.init()!!;dyn::Registry registry;registry.init(&app)!!;el::Tree tree;tree.init(&app)!!;
 el::Element description=el::box((el::Key)2,40).shaped_label("A",20,ui::rgb(0xffffff)).typography(&authored)!!;
 dyn::AnyElement owner=registry.element(description)!!;file.release()!!;
 check(@fault_is(authored.resolve(),ownership::STALE_HANDLE),"Copied TextStyle does not retain borrowed font source after explicit release");
 tree.@frame({0,0,140,80},el::box((el::Key)1,80).column(0,0);el::Frame frame){
  check(@fault_is(owner.attach(frame,frame.root()!!),ownership::STALE_HANDLE)&&owner.registry&&owner.info()!!.state==dyn::ElementState.PREPARED,"Owned paint copy still checks borrowed source before transfer and preserves caller owner on failed attachment");
 }!!;
 owner.release()!!;tree.close()!!;registry.close()!!;app.close()!!;fonts.close()!!;check(dw::live_objects==initial,"Borrowed-font admission failure has no hidden native ownership leak");
}
fn void run(){font_components_and_paint();features_fallback_and_truncation();borrowed_source_lifetime();io::printn("Native typography V232 passed: original weight/GSUB/fallback advances, SDK properties, paint and borrowed-source lifetime");}

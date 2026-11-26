// Copied typography authoring plus real retained CPU frame/owned admission.
module typography_checks;
import ui::typography @public,ui,ui::style @public,ui::elements @public,ui::dynamic @public,text @public,text::backend @public,gpui,ownership,input,std::io,std::math,libc;
alias typo=module ui::typography;alias el=module ui::elements;alias dyn=module ui::dynamic;alias st=module ui::style;
fn void check(bool value,String message){if(!value){io::eprintfn("TYPOGRAPHY V232 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn text::Font usable_font()
{backend::Layout probe;bool native=probe.open_font("A",20,{});probe.close();return native?(text::Font){}:text::font("GPUI-C3-RichProbe")!!;}
fn bool native_text(){backend::Layout probe;bool native=probe.open_font("A",20,{});probe.close();return native;}
fn text::Font plain_font()=>native_text()?(text::Font){}:text::font("GPUI-C3-MetricsProbe")!!;
fn typo::TextStyle style(text::Font font={})=>typo::text_refinement().font(font).text_size(typo::pixels(20)).line_height(typo::relative(1.2f)).whitespace_nowrap().text_color(ui::rgb(0xffffff)).resolve()!!;
fn el::Element label(uint key,String text="AB")=>el::box((el::Key)key,40).shaped_label(text,20,ui::rgb(0xffffff));
fn void values_and_refinement()
{
 check(st::LOW_FIELD_COUNT==60&&(uint)st::Field.FONT==41&&(uint)st::Field.TEXT_RENDERING==59&&st::ALL_FIELDS==((1UL<<60)-1),"Typography preserves its existing field positions and low Style mask as other styles are appended");
 typo::TextStyle defaults=typo::text_style();check(defaults.size.unit==typo::SizeUnit.REMS&&defaults.size.value==1&&defaults.white_space==typo::WhiteSpace.NORMAL&&defaults.line_height_in_pixels(16)!!==26,"Source default1rem/phi/normal whitespace rounds after resolution");
 check(typo::text_refinement().text_xs().resolve()!!.resolve(16)!!.size==12&&typo::text_refinement().text_sm().resolve()!!.resolve(16)!!.size==14&&typo::text_refinement().text_3xl().resolve()!!.resolve(16)!!.size==30,"Source typography scale remains rem-based under explicit caller rem size");
 check(typo::text_refinement().text_2xl().resolve()!!.resolve(20)!!.size==30,"Changing rem basis changes authored rem size without hidden global state");
 typo::TextStyle height=typo::text_refinement().text_size(typo::pixels(11.25f)).line_height(typo::relative(1.5f)).resolve()!!;
 check(height.line_height_in_pixels(16)!!==17,"Relative height uses font size then source rounds pixels");
 height.line_height=typo::line_rems(1.25f);check(height.line_height_in_pixels(20)!!==25,"Absolute rem height uses rem basis independently of font size");
 height.line_height=typo::line_pixels(0.49f);check(height.line_height_in_pixels()!!==0&&@fault_is(label(2).typography(&height),typo::INVALID_TYPOGRAPHY),"Rounded zero is exposed without substituting native-default line spacing");
 typo::TextRefinement parent=typo::text_refinement().font_weight(700).italic().text_bg(ui::rgb(0x203040)).underline().line_through().text_size(typo::rems(1.25f)).with_clip(true);
 typo::TextRefinement child=typo::text_refinement().not_italic().text_decoration_none().clear_text_bg();typo::TextStyle merged=child.inherit(parent)!!.resolve()!!;
 check(merged.font_face.weight==700&&merged.font_face.slant==text::Slant.NORMAL&&!merged.paint.has_background&&!merged.paint.underline.enabled&&merged.paint.strikethrough.enabled&&!merged.clip,"Explicit caller inheritance keeps local clear/normal and never inherits generic clip");
 typo::TextRefinement later=typo::text_refinement().font(text::font("Second",400)!!);
 merged=parent.merge(later)!!.resolve()!!;check(merged.font_face.weight==400&&merged.font_face.slant==text::Slant.NORMAL,"Later full-font replacement overrides earlier individual components");
 merged=later.merge(parent)!!.resolve()!!;check(merged.font_face.weight==700&&merged.font_face.slant==text::Slant.ITALIC&&(String)merged.font_face.storage[:merged.font_face.length]=="Second","Later font components preserve existing family/features/source selector");
 typo::TextRefinement family=typo::text_refinement().font_family("Third")!!;merged=parent.merge(family)!!.resolve()!!;check((String)merged.font_face.storage[:merged.font_face.length]=="Third"&&merged.font_face.weight==700,"Family-only refinement cannot reset weight/style");
 typo::TextStyle zero=typo::text_refinement().text_decoration_color(ui::rgb(0xff0000)).text_decoration_wavy().resolve()!!;
 check(zero.paint.underline.enabled&&zero.paint.underline.thickness==0&&zero.paint.underline.wavy&&!zero.to_run(2)!!.underline.enabled,"Source get-or-default decoration helpers preserve authored zero and emit no physical stroke");
 zero=typo::text_refinement().text_decoration_color(ui::rgb(0xff0000)).text_decoration_wavy().text_decoration_2().resolve()!!;check(zero.to_run(2)!!.underline.thickness==2&&zero.to_run(2)!!.underline.colored,"Thickness helper keeps earlier decoration color/style");
 typo::TextStyle truncated=typo::text_refinement().truncate().resolve()!!;check(truncated.clip&&truncated.white_space==typo::WhiteSpace.NOWRAP&&truncated.overflow.enabled&&truncated.overflow.from==text::TruncateFrom.END,"truncate includes clipping, nowrap and end ellipsis");
 check(typo::text_refinement().text_ellipsis_start().resolve()!!.overflow.from==text::TruncateFrom.START&&typo::text_refinement().text_ellipsis_middle().resolve()!!.overflow.from==text::TruncateFrom.MIDDLE,"Source start/middle ellipsis select existing truncation engines");
 typo::TextStyle clamp=typo::text_refinement().line_clamp(0).resolve()!!;check(clamp.clamp.present&&!clamp.clamp.lines&&clamp.clip&&@fault_is(label(2).typography(&clamp),typo::INVALID_TYPOGRAPHY),"Explicit zero clamp preserves presence but cannot silently become unlimited");
 clamp=clamp.refine(typo::text_refinement().clear_line_clamp())!!;check(!clamp.clamp.present,"Explicit clear/unlimited clamp remains separate from zero");
 typo::TextRefinement bad;bad.fields=1U<<31;check(@fault_is(bad.resolve(),typo::INVALID_TYPOGRAPHY),"Unknown independent typography mask rejects");
 check(@fault_is(typo::text_refinement().font_weight(1000).resolve(),text::INVALID_TEXT)&&@fault_is(defaults.resolve(0),typo::INVALID_TYPOGRAPHY),"Existing integer weight bounds and invalid rem basis remain checked");
 typo::TextRefinement masked=typo::text_refinement().font_weight(700).italic();check(masked.has(typo::TextField.WEIGHT)!!&&!masked.unset(typo::TextField.WEIGHT)!!.has(typo::TextField.WEIGHT)!!,"Independent typed mask queries/unset preserve other components");
 typo::TextStyle invalid_color=typo::text_style();invalid_color.color.r=bitcast(0x7fc00000U,float);check(@fault_is(invalid_color.resolve(),typo::INVALID_TYPOGRAPHY),"Nonfinite authored color rejects before scalar publication");
 typo::TextStyle invalid_size=typo::text_style();invalid_size.size.value=bitcast(0x7fc00000U,float);check(@fault_is(label(2).typography(&invalid_size),typo::INVALID_TYPOGRAPHY),"Nonfinite authored rem size rejects atomically");
 defaults.size=typo::pixels(129);check(@fault_is(defaults.resolve(),typo::INVALID_TYPOGRAPHY),"Font render size retains existing128 logical-pixel bound");
}
fn void highlights()
{
 typo::TextStyle base=typo::text_style();base.color={0,0,0,0.8f};
 typo::TextRefinement patch=typo::text_refinement().text_color({1,1,1,0.5f}).font_weight(700).italic().text_bg(ui::rgb(0x00ff00)).underline();
 typo::TextStyle result=base.highlight(typo::highlight_style(patch,0.25f,true))!!;
 check(math::abs(result.color.r-0.21404114f)<0.00001f&&math::abs(result.color.g-0.21404114f)<0.00001f&&math::abs(result.color.b-0.21404114f)<0.00001f&&math::abs(result.color.a-0.6f)<0.00001f,"Independent encoded RGB midpoint decodes to0.214041; source retains base alpha then fades");
 check(result.font_face.weight==700&&result.font_face.slant==text::Slant.ITALIC&&result.paint.has_background&&result.paint.underline.enabled,"Highlight selects source font/color/background/decoration fields");
 result=base.highlight(typo::highlight_style(typo::text_refinement().text_color({1,0,0,0})))!!;check(!result.color.r&&result.color.a==0.8f,"Transparent highlight preserves base including alpha");
 result=base.highlight(typo::highlight_style(typo::text_refinement().text_color({0,0,1,1}),-10,true))!!;check(result.color.b==1&&result.color.a==1,"Opaque highlight replaces color/alpha and negative fade source-clamps to unchanged");
 result=base.highlight(typo::highlight_style({},10,true))!!;check(!result.color.a,"Fade above1source-clamps to complete alpha fade");
 check(@fault_is(base.highlight(typo::highlight_style(typo::text_refinement().text_size(typo::pixels(20)))),typo::INVALID_TYPOGRAPHY),"Highlight rejects fields outside source subset");
 check(@fault_is(base.highlight(typo::highlight_style({},bitcast(0x7fc00000U,float),true)),typo::INVALID_TYPOGRAPHY)&&base.color.a==0.8f&&!base.color.r,"Invalid fade rejects without mutating caller TextStyle");
}
fn void? draw(el::Tree* tree,el::Element element)
{tree.@frame({0,0,140,80},el::box((el::Key)1,80).column(0,0);el::Frame frame){(void)frame.add(frame.root()!,element)!;frame.finish()!;}!;}
fn el::NodeData* last(el::Tree* tree)=>&tree.state.nodes[1];
fn void admission_and_precedence()
{
 gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;text::Font font=usable_font();
 typo::TextStyle painted=style(font).refine(typo::text_refinement().text_bg(ui::rgb(0x203040)).underline().line_through())!!;
 el::Element description=label(2).typography(&painted)!!;
 tree.@frame({0,0,140,80},el::box((el::Key)1,80).column(0,0);el::Frame frame){
   (void)frame.add(frame.root()!!,description)!!;painted.paint.background=ui::rgb(0xff0000);painted.paint.underline.thickness=8;frame.finish()!!;
 }!!;
 el::NodeData* node=last(&tree);check(!node.style.typography_paint&&node.styled_runs.count==1&&node.styled_runs.entries[0].background.g>0&&node.styled_runs.entries[0].background.r<0.2f&&node.styled_runs.entries[0].underline.thickness==1,"Frame admission deep-copies optional paint before caller mutation");
 check(tree.quads()!!.len>=4&&node.styled_line.rectangle_count>=3,"Actual committed frame paints uniform background, underline and strike through existing rich engine");
 painted=style(plain_font());description=label(2,"A").typography(&painted)!!.refine(st::refinement().with_font_size(17).with_line_height(25).with_text_color(ui::rgb(0x00ff00)))!!;
 draw(&tree,description)!!;node=last(&tree);check(!node.style.rich&&!node.style.typography_paint&&node.style.font_size==17&&node.style.text_options.height==25&&node.style.foreground.g==1,"Absent paint stays plain; later legacy Style calls retain scalar precedence");
 check(!description.typography_paint,"Empty optional paint creates no borrowed pointer or rich table");
 el::Element editor=el::box((el::Key)3,30).text_field((ui::Action)1,"A",20,{0,0},ui::rgb(0xffffff));
 check(@fault_is(editor.typography(&painted),typo::INVALID_TYPOGRAPHY)&&editor.editable&&!editor.typography_paint,"Static-label typography does not silently claim editable rich styling");
 description=description.font(plain_font());draw(&tree,description)!!;check(!last(&tree).style.rich,"Legacy font setter remains compatible with optional typography metadata");
 painted=style(font).refine(typo::text_refinement().text_bg(ui::rgb(0x203040)).underline())!!;
 text::Font bold=font;bold.weight=700;text::FontRun[2] fonts={{1,font},{1,bold}};
 draw(&tree,label(2).font_runs(fonts[..]).typography(&painted)!!)!!;node=last(&tree);
 check(node.style.rich&&!node.font_runs.count&&node.styled_runs.count==2&&node.styled_runs.entries[0].font.weight==400&&node.styled_runs.entries[1].font.weight==700&&node.styled_runs.entries[1].has_background,"FontRun labels gain common paint while retaining explicit per-run fonts");
 text::TextRun[2] spans={{.length=1,.font=bold,.color=ui::rgb(0xff0000)},{.length=1,.font=font,.color=ui::rgb(0x00ff00)}};
 draw(&tree,el::box((el::Key)2,40).styled_label("AB",20,spans[..]).typography(&painted)!!)!!;node=last(&tree);
 check(node.styled_runs.count==2&&!node.styled_runs.entries[0].has_background&&!node.styled_runs.entries[0].underline.enabled&&node.styled_runs.entries[0].font.weight==700&&node.styled_runs.entries[1].color.g==1,"Complete explicit rich spans stay authoritative over base typography paint/font/color");
 painted=style(font).refine(typo::text_refinement().text_bg(ui::rgb(0x203040)).whitespace_normal())!!;
 description=label(2,"A  B\nC").typography(&painted)!!;
 if(native_text()){draw(&tree,description)!!;}else{tree.@frame({0,0,140,80},el::box((el::Key)1,80).column(0,0);el::Frame frame){(void)frame.add(frame.root()!!,description)!!;check(last(&tree).style.hard_text&&last(&tree).text_length==6,"Portable admission preserves LF bytes without inventing native support");}!!;}
 if(native_text()){
 check(last(&tree).style.hard_text&&last(&tree).style.wrap_text&&last(&tree).text_length==6&&(String)tree.state.text[last(&tree).text_offset:6]=="A  B\nC","Normal whitespace preserves repeated spaces, LF and copied source bytes");
 painted=painted.refine(typo::text_refinement().whitespace_nowrap())!!;draw(&tree,label(2,"A  B\nC").typography(&painted)!!)!!;check(last(&tree).style.hard_text&&!last(&tree).style.wrap_text,"Nowrap disables soft wrapping without erasing physical LF lines");}
 draw(&tree,label(2,"A").font(plain_font()))!!;
 ulong epoch=tree.state.committed_epoch;sz quads=tree.quads()!!.len;el::ElementId id=tree.find({(el::Key)1,(el::Key)2})!!;
 description=label(2).typography(&painted)!!;painted.paint.underline={.thickness=-1,.enabled=true};
 check(@fault_is(draw(&tree,description),el::INVALID_ELEMENT)&&tree.state.committed_epoch==epoch&&tree.quads()!!.len==quads&&tree.find({(el::Key)1,(el::Key)2})!!.equals(id),"Late invalid borrowed paint aborts without replacing committed output or identity");
 painted=style(font).refine(typo::text_refinement().text_bg(ui::rgb(0x203040)).underline())!!;
 el::Element root_label=label(1).typography(&painted)!!;
 tree.@frame({0,0,140,80},root_label;el::Frame frame){frame.finish()!!;}!!;
 check(tree.state.nodes[0].style.rich&&!tree.state.nodes[0].style.typography_paint&&tree.state.nodes[0].styled_runs.entries[0].has_background,"Root Frame admission normalizes the same copied optional paint");
 draw(&tree,label(2,"").typography(&painted)!!)!!;check(!last(&tree).text_length&&!last(&tree).styled_runs.count,"Empty typed label has no fabricated byte span or paint rectangle");
 tree.close()!!;app.close()!!;
}
fn dyn::AnyElement owned_description(dyn::Registry* registry,text::Font font)
{
 typo::TextStyle local=style(font).refine(typo::text_refinement().text_bg(ui::rgb(0x203040)).underline())!!;
 return registry.element(label(2).typography(&local)!!)!!;
}
fn void owned_capture()
{
 gpui::App app;app.init()!!;dyn::Registry registry;registry.init(&app)!!;el::Tree tree;tree.init(&app)!!;
 dyn::AnyElement owner=owned_description(&registry,usable_font());dyn::Data* data=dyn::access(owner)!!;
 check(!data.description.value.typography_paint&&data.description.styled.count==1&&data.description.styled.entries[0].underline.enabled,"Owned description removes all borrowed typography pointers before local authoring storage expires");
 tree.@frame({0,0,140,80},el::box((el::Key)1,80).column(0,0);el::Frame frame){(void)owner.attach(frame,frame.root()!!)!!;frame.finish()!!;}!!;
 check(!owner.registry&&tree.quads()!!.len>1&&last(&tree).styled_runs.entries[0].has_background,"Real erased attachment paints copied typography after source storage returned");
 typo::TextStyle invalid=style(usable_font());invalid.paint.underline={.enabled=true,.thickness=-1};
 el::Element bad=label(3);bad.typography_paint=&invalid.paint;
 check(@fault_is(registry.element(bad),el::INVALID_ELEMENT),"Invalid optional owned-description admission publishes no owner");
 tree.close()!!;registry.close()!!;app.close()!!;
}
fn void run(){values_and_refinement();highlights();admission_and_precedence();owned_capture();io::printn("Typography V232 authoring/refinement/admission passed; no implicit cascade");}

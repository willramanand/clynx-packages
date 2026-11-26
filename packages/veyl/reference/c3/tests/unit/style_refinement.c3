module style_refinement_checks;
import ui @public,ui::style,ui::elements @public,gpui,text,ownership,gpu,std::math,std::io,libc;
alias style=module ui::style;
alias el=module ui::elements;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("STYLE REFINEMENT V205 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) { if (err!=expected) io::eprintfn("Style fault got %s expected %s",err,expected); return err==expected; } return false; }
fn void values() @noinline
{
    style::Refinement base=style::refinement().row(8,6).bg(ui::rgb(0x113355)).border(3,ui::rgb(0xffffff)).rounded(10).hover_bg(ui::rgb(0xff0000)).with_text_color(ui::rgb(0x00ffff)).with_font_size(18);
    style::Refinement variant=style::refinement().with_gap(0).with_border_left(0).with_corner_top_right(0).clear_hover().with_text_wrap(false);
    style::Refinement merged=base.merge(variant)!!;
    el::Element source=el::box((el::Key)2,30).label("Custom",1,ui::rgb(0xff0000)).on_click((ui::Action)17);
    el::Element result=source.refine(merged)!!;
    check(result.is_container && result.is_row && result.padding==8 && result.gap==0 && result.has_background && result.background.b>0,"Composed design-system row maps layout/fill onto the actual Element");
    check(result.has_border_sides && result.border_sides.left==0 && result.border_sides.top==3 && result.has_corners && result.corner_radii.top_right==0 && result.corner_radii.bottom_right==10,"Later zero edge/corner overrides preserve every unspecified sibling value");
    check(!result.has_hover && result.key==source.key && result.action==source.action && result.text==source.text && result.scale==source.scale && result.accepts_focus==source.accepts_focus && !result.shaped,"Refinement preserves content, actions, keys and original text kind while clearing optional paint");
    style::Refinement transparent=style::refinement().bg({0,0,0,0});
    check(source.refine(transparent)!!.has_background && !source.refine(transparent)!!.background.a && !result.refine(style::refinement().clear_background())!!.has_background,"Transparent present fill and explicit absent fill are distinct overrides");
    style::Refinement child=style::refinement().with_text_color(ui::rgb(0xff0000)).bg(ui::rgb(0x112233)).inherit(base)!!;
    check(!child.has(style::Field.CONTAINER)!! && !child.has(style::Field.PADDING)!! && child.has(style::Field.FONT_SIZE)!! && child.values.font_size==18 && child.values.text_color.r==1 && child.values.fill.color.b>0,"Inheritance imports only typography; child color/fill overrides retain their own presence");
    style::Refinement without=merged.unset(style::Field.GAP)!!;
    check(!without.has(style::Field.GAP)!! && base.values.gap==6 && merged.values.gap==0,"Unset removes authoring presence without mutating the copied parent or merged value");
    style::Style resolved=base.resolve()!!; resolved=resolved.refine(variant)!!;
    check(resolved.gap==0 && resolved.padding==8 && resolved.border_left==0 && resolved.corner_top_right==0,"Resolved copied Style refines with the same optional-field precedence");
    style::Style captured=result.style_values()!!;
    el::Element reapplied=source.refine(captured.refinement())!!;
    check(reapplied.padding==result.padding && reapplied.border_sides.top==3 && reapplied.corner_radii.top_right==0 && reapplied.text==source.text && reapplied.action==source.action,"Style snapshot reapplies presentation without capturing non-style Element payloads");
    el::Element shifted=source.refine(style::refinement().with_inset_left({el::px(-3),true}))!!;
    check(shifted.placement==el::Placement.RELATIVE && shifted.insets.left.length.value==-3,"Inset refinement preserves existing signed-offset/relative positioning semantics");
    shifted=shifted.refine(style::refinement().with_inset_left({}))!!;
    check(!shifted.insets.left.present,"Explicit unset inset clears previous positioning value");
    text::TextRun[1] runs={{.length=2,.color=ui::rgb(0xff0000)}};
    el::Element rich=el::box((el::Key)3,30).styled_label("AB",20,runs[..]);
    el::Element rich_result=rich.refine(style::refinement().with_font_size(22).with_font(text::font("Segoe UI")!!).with_text_color(ui::rgb(0x00ff00)))!!;
    check(rich_result.rich && rich_result.styled_runs.ptr==&runs[0] && rich_result.styled_runs.len==1 && rich_result.styled_runs[0].color.r==1 && rich_result.text=="AB" && rich_result.font_size==22,"Base font/color refinement preserves explicit rich span content and metadata");
}
fn void invalid_values() @noinline
{
    el::Element source=el::box((el::Key)1,20).label("Untouched",1,ui::rgb(0xffffff)).bg(ui::rgb(0xabcdef));
    style::Refinement invalid=style::refinement(); invalid.fields=1UL<<63;
    check(@fault_is(source.refine(invalid),style::INVALID_REFINEMENT) && source.text=="Untouched" && source.has_background,"Unknown refinement mask rejects before caller publication");
    check(@fault_is(invalid.merge(style::refinement()),style::INVALID_REFINEMENT) && @fault_is(style::refinement().has(bitcast((uint)99,style::Field)),style::INVALID_REFINEMENT),"Unknown merge/field query masks fail explicitly");
    check(@fault_is(invalid.has(style::Field.GAP),style::INVALID_REFINEMENT) && @fault_is(invalid.unset(style::Field.GAP),style::INVALID_REFINEMENT),"Copied invalid masks reject queries/unset before publishing a value");
    float[4] numbers={-1,bitcast(0x7fc00000U,float),bitcast(0x7f800000U,float),bitcast(0xff800000U,float)};
    foreach (number : numbers)
    {
        check(@fault_is(source.refine(style::refinement().with_padding(number)),style::INVALID_REFINEMENT),"Negative/nonfinite spacing rejects before Element/frame changes");
        check(@fault_is(style::refinement().with_font_size(number).resolve(),style::INVALID_REFINEMENT),"Invalid font size rejects resolved copied style publication");
    }
    check(@fault_is(source.refine(style::refinement().with_container(bitcast((uint)99,style::Container))),style::INVALID_REFINEMENT) && @fault_is(source.refine(style::refinement().with_wrap(bitcast((uint)99,style::Wrap))),style::INVALID_REFINEMENT),"Invalid style container/wrap enums reject");
    check(@fault_is(source.refine(style::refinement().with_align_self({bitcast((uint)99,el::Align),false})),style::INVALID_REFINEMENT),"Invalid optional alignment enum cannot hide behind disabled presence");
    check(@fault_is(source.refine(style::refinement().with_text_wrap(true)),el::INVALID_ELEMENT),"Context-dependent text wrapping cannot turn a legacy bitmap description into shaped text");
    style::Style malformed=style::style(); malformed.padding=bitcast(0x7fc00000U,float);
    check(@fault_is(malformed.refine(style::refinement().with_gap(2)),style::INVALID_REFINEMENT),"Unchanged invalid base fields reject before resolved Style publication");
    check(source.padding==0 && source.text=="Untouched" && source.action==(ui::Action)0,"Every failed value-return leaves the original Element untouched");
    text::FontRegistry fonts; fonts.init()!!; String[1] names={"Segoe UI"};
    text::FontFallbacks fallback=text::font_fallbacks(&fonts,names[..])!!;
    text::Font font=text::font()!!.with_fallbacks(fallback)!!;
    style::Refinement borrowed=style::refinement().with_font(font); borrowed.validate()!!;
    fallback.release()!!;
    check(@fault_is(source.refine(borrowed),ownership::STALE_HANDLE),"Copied style Font borrows checked source authority and never retains a fallback owner implicitly");
    fonts.close()!!;
}
fn void frame() @noinline
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    style::Refinement theme=style::refinement().column(8,6).bg(ui::rgb(0x113355)).rounded(8).border(2,ui::rgb(0xffffff)).with_text_color(ui::rgb(0x00ffff));
    style::Refinement card=style::refinement().with_width(el::px(100)).with_margin_left(el::margin_px(5)).bg(ui::rgb(0x334455)).inherit(theme)!!;
    tree.@frame({0,0,200,120},el::box((el::Key)1,0).refine(theme)!!;el::Frame frame)
    {
        el::Node first=frame.add(frame.root()!!,el::box((el::Key)2,30).label("Card",1,{}).refine(card)!!)!!;
        el::Node second=frame.add(frame.root()!!,el::box((el::Key)3,20).width(el::px(60)).bg(ui::rgb(0x556677)))!!;
        frame.layout()!!;
        ui::Rect bounds=frame.bounds(first)!!; ui::Rect following=frame.bounds(second)!!;
        check(bounds.x==13 && bounds.y==8 && bounds.width==100 && bounds.height==30 && following.y==44,"Actual Taffy frame uses composed padding/gap/edge margins and preserves declaration flow");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    bool background=false; bool text=false; bool border=false;
    foreach (q : tree.quads()!!)
    {
        if (q.r==ui::rgb(0x113355).r && q.g==ui::rgb(0x113355).g && q.corner_tl==8) background=true;
        if (q.r==0 && q.g==1 && q.b==1 && q.a==1) text=true;
        if (q.image_mode==5 && q.u==2 && q.v==2 && q.uw==2 && q.vh==2) border=true;
    }
    check(background && text && border,"Custom design-system refinement reaches real committed background/corners/border and inherited glyph paint");
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    uint count=(uint)tree.quads()!!.len;
    check(@fault_is(el::box((el::Key)2,30).refine(style::refinement().with_corner_top_left(-1)),style::INVALID_REFINEMENT) && tree.find(path[..])!!.equals(id) && tree.quads()!!.len==count,"Late invalid refinement preserves committed frame identity and paint");
    tree.close()!!; app.close()!!;
}
fn void run() @noinline
{
    values(); invalid_values(); frame();
    io::printn("Style refinement V205 passed:50copied fields, explicit optional zero/clear overrides, edge/corner merge, text-only inheritance, rich/non-style preservation, invalid/source-lifetime admission and actual custom-design layout/paint");
}

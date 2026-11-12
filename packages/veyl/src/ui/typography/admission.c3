// Selected GPUI TextStyle/Styled behavior, Zed Industries, Apache-2.0.
// Source pin and bounded C3 ownership adaptations: values.c3 and README.md.
// Empty/absent paint returns before the noinline rich path. Destinations are
// existing caller staging tables; no large new stack table or value return.
module ui::elements;
import ui::typography @public,text;
alias typo=module ui::typography;
fn void? normalize_typography_rich(Element* element,text::FontRuns* fonts,text::TextRuns* styles) @noinline @private
{
    typo::TextPaint paint=element.typography_paint.canonical()!;
    if(element.rich)return; // Explicit full TextRun spans stay authoritative.
    if(element.editable)return typo::INVALID_TYPOGRAPHY~;
    text::Decoration underline=paint.underline; text::Decoration strike=paint.strikethrough;
    if(!underline.thickness)underline={};if(!strike.thickness)strike={};
    styles.count=0;
    if(element.text.len)
    {
        if(fonts.count)
        {
            foreach(entry:fonts.entries[:fonts.count])styles.entries[styles.count++]={.length=entry.length,.font=entry.font,.color=element.foreground,.background=paint.background,.underline=underline,.strikethrough=strike,.has_background=paint.has_background};
        }
        else {styles.count=1;styles.entries[0]={.length=(uint)element.text.len,.font=element.font_face,.color=element.foreground,.background=paint.background,.underline=underline,.strikethrough=strike,.has_background=paint.has_background};}
    }
    element.rich=true;element.run_styles={};element.styled_runs=styles.entries[:styles.count];fonts.count=0;
}
fn void? normalize_typography(Element* element,text::FontRuns* fonts,text::TextRuns* styles) @private
{
    if(!element.typography_paint)return;
    if(!element.typography_paint.valid())return typo::INVALID_TYPOGRAPHY~;
    if(element.typography_paint.visible())normalize_typography_rich(element,fonts,styles)!;
    element.typography_paint=null;
}

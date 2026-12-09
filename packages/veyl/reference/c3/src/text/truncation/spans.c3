module text;
import std::math;
fn void? truncation_append(TextRuns* output,TextRun entry,uint length) @private
{
    if (!length) return;
    if (output.count && same_text_run(output.entries[output.count-1],entry)) { output.entries[output.count-1].length+=length; return; }
    if (output.count==FONT_RUN_LIMIT) return TEXT_FULL~;
    entry.length=length; output.entries[output.count++]=entry;
}
fn void? truncation_copy_spans(TextRuns* output,TextRuns original,uint first,uint last) @private
{
    uint start=0;
    foreach (entry : original.entries[:original.count])
    {
        uint end=start+entry.length;
        uint a=math::max(first,start); uint b=math::min(last,end);
        if (a<b) truncation_append(output,entry,b-a)!;
        start=end;
    }
}
fn TextRun truncation_affix_style(TextRuns original,TruncationPlan plan) @private
{
    uint position=plan.from==TruncateFrom.START ? plan.suffix_start-1 : plan.prefix_end;
    uint end=0;
    foreach (entry : original.entries[:original.count])
    { end+=entry.length; if (position<end) return entry; }
    return original.entries[original.count-1];
}
fn TruncatedStyled? truncation_styles(TruncationPlan self,String value,TextRuns styles,String affix,bool paragraph) @private
{
    if (paragraph) { styles=styles.canonical_paragraph(value)!; } else { styles=styles.canonical(value)!; }
    TruncatedStyled result={.text=truncation_apply(self,value,affix,paragraph)!};
    if (!self.truncated) { result.styles=styles; return result; }
    truncation_copy_spans(&result.styles,styles,0,self.prefix_end)!;
    if (affix.len) truncation_append(&result.styles,truncation_affix_style(styles,self),(uint)affix.len)!;
    truncation_copy_spans(&result.styles,styles,self.suffix_start,(uint)value.len)!;
    if (paragraph) { result.styles=result.styles.canonical_paragraph(result.text.value()!)!; }
    else { result.styles=result.styles.canonical(result.text.value()!)!; }
    return result;
}
fn TruncatedRuns? truncation_fonts(TruncationPlan self,String value,FontRuns fonts,String affix,bool paragraph) @private
{
    if (paragraph) { fonts=fonts.canonical_paragraph(value)!; } else { fonts=fonts.canonical(value)!; }
    TextRuns styles={.count=fonts.count};
    foreach (i,entry : fonts.entries[:fonts.count]) styles.entries[i]={.length=entry.length,.font=entry.font,.color={1,1,1,1}};
    TruncatedStyled selected=truncation_styles(self,value,styles,affix,paragraph)!;
    TruncatedRuns result={.text=selected.text,.fonts={.count=selected.styles.count}};
    foreach (i,entry : selected.styles.entries[:selected.styles.count]) result.fonts.entries[i]={entry.length,entry.font};
    return result;
}
fn TruncatedStyled? TruncationPlan.apply_styles(self,String value,TextRuns styles,String affix="\u2026") => truncation_styles(self,value,styles,affix,false);
fn TruncatedRuns? TruncationPlan.apply_fonts(self,String value,FontRuns fonts,String affix="\u2026") => truncation_fonts(self,value,fonts,affix,false);
fn TruncatedStyled? TruncationPlan.apply_paragraph_styles(self,String value,TextRuns styles,String affix="\u2026") => truncation_styles(self,value,styles,affix,true);
fn TruncatedRuns? TruncationPlan.apply_paragraph_fonts(self,String value,FontRuns fonts,String affix="\u2026") => truncation_fonts(self,value,fonts,affix,true);

// Selected TextRun/decoration values and background-independent glyph grouping
// follow pinned GPUI text_system.rs, line.rs and style.rs; Zed, Apache-2.0.
module text;
import render::color, text::geometry, std::math;
struct Decoration { float thickness; color::Linear color; bool enabled,colored,wavy; }
struct TextRun
{
    uint length; Font font; color::Linear color,background;
    Decoration underline,strikethrough; bool has_background;
}
struct TextRuns { TextRun[FONT_RUN_LIMIT] entries; uint count; }
struct GlyphLayer { Run run; color::Linear color; }
struct PaintRect { geometry::Rect bounds; color::Linear color; bool decoration,wavy; }
const RICH_RECT_LIMIT=128;
struct StyledLine
{
    GlyphLayer[FONT_RUN_LIMIT] layers; PaintRect[RICH_RECT_LIMIT] rectangles;
    uint count,rectangle_count; float width,height;
}
struct StyledCache @private { StyledLine line; TextRuns styles; sz offset,length; float size; LineOptions options; }
fn Decoration? decoration(float thickness=1,bool wavy=false)
{
    if (!math::is_finite(thickness) || thickness<=0 || thickness>128) return INVALID_TEXT~;
    return {.thickness=thickness,.enabled=true,.wavy=wavy};
}
fn Decoration? Decoration.tint(self,color::Linear color)
{ if (!color.bounded()) return INVALID_TEXT~; self.color=color; self.colored=true; return self; }
fn Decoration? canonical_decoration(Decoration value) @private
{
    if (!value.enabled) return {};
    Decoration result=decoration(value.thickness,value.wavy)!;
    if (value.colored) result=result.tint(value.color)!;
    return result;
}
fn Decoration? Decoration.canonical(self) => canonical_decoration(self);
fn bool same_color(color::Linear a,color::Linear b) @private => a.r == b.r && a.g == b.g && a.b == b.b && a.a == b.a;
fn bool same_decoration(Decoration a,Decoration b) @private
    => a.enabled == b.enabled && a.colored == b.colored && a.wavy == b.wavy && a.thickness == b.thickness && same_color(a.color,b.color);
fn bool same_text_run(TextRun a,TextRun b) @private
    => same_font(a.font,b.font) && same_color(a.color,b.color) && a.has_background == b.has_background && same_color(a.background,b.background) && same_decoration(a.underline,b.underline) && same_decoration(a.strikethrough,b.strikethrough);
fn TextRuns? text_runs_value(String value,TextRun[] entries,bool paragraph) @private
{
    if (entries.len>FONT_RUN_LIMIT) return INVALID_TEXT~;
    FontRun[FONT_RUN_LIMIT] fonts;
    foreach (i,entry : entries) fonts[i]={entry.length,entry.font};
    (void)font_runs_value(value,fonts[:entries.len],paragraph)!;
    TextRuns result;
    foreach (entry : entries)
    {
        entry.font=canonical_font(entry.font)!;
        if (!entry.color.bounded() || (entry.has_background && !entry.background.bounded())) return INVALID_TEXT~;
        if (!entry.has_background) entry.background={};
        entry.underline=canonical_decoration(entry.underline)!;
        entry.strikethrough=canonical_decoration(entry.strikethrough)!;
        if (entry.strikethrough.wavy) return INVALID_TEXT~;
        if (result.count && same_text_run(result.entries[result.count-1],entry)) { result.entries[result.count-1].length+=entry.length; }
        else { result.entries[result.count++]=entry; }
    }
    return result;
}
fn TextRuns? text_runs(String value,TextRun[] entries) => text_runs_value(value,entries,false);
fn TextRuns? paragraph_styles(String value,TextRun[] entries) => text_runs_value(value,entries,true);
fn TextRuns? TextRuns.canonical_paragraph(self,String value)
{ if (self.count>FONT_RUN_LIMIT) return INVALID_TEXT~; return paragraph_styles(value,self.entries[:self.count]); }
fn TextRuns? TextRuns.canonical(self,String value)
{ if (self.count>FONT_RUN_LIMIT) return INVALID_TEXT~; return text_runs(value,self.entries[:self.count]); }
fn FontRuns font_runs_for_styles(TextRuns self) @private
{
    FontRuns result={.count=self.count};
    foreach (i,entry : self.entries[:self.count]) result.entries[i]={entry.length,entry.font};
    return result;
}
fn TextRuns glyph_groups(TextRuns self) @private
{
    TextRuns result;
    foreach (entry : self.entries[:self.count])
    {
        entry.has_background=false; entry.background={};
        if (result.count && same_text_run(result.entries[result.count-1],entry)) { result.entries[result.count-1].length+=entry.length; }
        else { result.entries[result.count++]=entry; }
    }
    return result;
}
fn bool same_text_runs(TextRuns a,TextRuns b) @private
{
    if (a.count != b.count) return false;
    foreach (i,entry : a.entries[:a.count]) if (entry.length != b.entries[i].length || !same_text_run(entry,b.entries[i])) return false;
    return true;
}

fn bool same_text_runs_ref(TextRuns* a,TextRuns* b) @noinline @private
{
    if(a.count!=b.count)return false;
    foreach(i,&entry:a.entries[:a.count])if(entry.length!=b.entries[i].length || !same_text_run(*entry,b.entries[i]))return false;
    return true;
}

// Internal destinations are distinct fresh private staging buffers. Source
// runs were already canonicalized by the enclosing checked atlas request.
fn void glyph_groups_into(TextRuns* source,TextRuns* output) @private
{
    mem::clear(output,TextRuns::size);
    foreach(entry:source.entries[:source.count])
    {
        entry.has_background=false;entry.background={};
        if(output.count && same_text_run(output.entries[output.count-1],entry)){output.entries[output.count-1].length+=entry.length;}
        else {output.entries[output.count++]=entry;}
    }
}

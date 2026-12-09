// Source split_at algorithms: GPUI line.rs/line_layout.rs, Zed Industries,
// Apache-2.0. Original checked C3 admission and atomic two-owner publication.
module text;
import text::backend @public, std::math;
struct StoredSplitWork @private
{
    GlyphQueryData input;
    backend::ShapeRun[SHAPED_RUN_LIMIT] left_runs,right_runs;
    ShapedGlyph[SHAPED_GLYPH_LIMIT] left_glyphs,right_glyphs;
    uint left_count,right_count,left_used,right_used;
}
fn float stored_x(GlyphQueryData* input,uint at) @private
{
    foreach (run : input.runs[:input.counts.runs])
        foreach (glyph : input.glyphs[run.first:run.count]) if (glyph.index>=at) return glyph.position.x;
    return input.width;
}
fn TextLineSplit? TextLine.split_at(self,uint at) @noinline
{
    TextLineData* data=line_resource(self)!; stored_boundary(data,at)!;
    uint length=self.length()!; if (at>length) return INVALID_TEXT~;
    StoredSplitWork* work=mem::new(StoredSplitWork); defer mem::free(work);
    glyph_query_data(self,&work.input)!;
    float x=stored_x(&work.input,at);
    foreach (run : work.input.runs[:work.input.counts.runs])
    {
        ShapedGlyph[] glyphs=work.input.glyphs[run.first:run.count]; uint cut=glyph_partition(glyphs,at);
        if (cut)
        {
            work.left_runs[work.left_count++]={run.font.index,work.left_used,cut,run.font_size,run.rtl,run.color_font};
            foreach (glyph : glyphs[:cut])
            { if (glyph.index>=at) return TEXT_FAILED~; work.left_glyphs[work.left_used++]=glyph; }
        }
        if (cut<run.count)
        {
            work.right_runs[work.right_count++]={run.font.index,work.right_used,run.count-cut,run.font_size,run.rtl,run.color_font};
            foreach (glyph : glyphs[cut:run.count-cut])
            {
                if (glyph.index<at) return TEXT_FAILED~;
                glyph.index-=at; glyph.position.x-=x; work.right_glyphs[work.right_used++]=glyph;
            }
        }
    }
    TextLineSplit result; bool published=false;
    defer { if (!published) result.dispose(); }
    result.prefix=retain_stored_line(self,0,at,x,work.left_runs[:work.left_count],work.left_glyphs[:work.left_used],work.input.counts.fonts)!;
    result.suffix=retain_stored_line(self,at,data.length,work.input.width-x,work.right_runs[:work.right_count],work.right_glyphs[:work.right_used],work.input.counts.fonts)!;
    if (length!=data.length)
    { TextLineData* right=line_resource(result.suffix)!; right.adjusted_length=true; right.reported_length=length-at; }
    published=true; return result;
}
fn StyledTextLine? retain_stored_style(TextLine* original,TextRuns styles,DecorationRuns decorations) @private
{
    StyledTextLineResource resource={mem::new(StyledTextLineData)}; bool published=false;
    defer { if (!published) resource.dispose(); }
    TextSystem* system=original.system;
    resource.data.original=original.take(); resource.data.styles=styles; resource.data.decorations=decorations;
    StyledTextLineOwner token=system.state.styled_lines.new(resource)!; published=true;
    return {system,token};
}
fn void split_decorations(DecorationRuns input,uint at,DecorationRuns* left,DecorationRuns* right) @private
{
    uint offset=0;
    foreach (entry : input.entries[:input.count])
    {
        uint end=offset+entry.length;
        if (end<=at) { left.entries[left.count++]=entry; }
        else if (offset>=at) { right.entries[right.count++]=entry; }
        else
        {
            DecorationRun suffix=entry; suffix.length=end-at; entry.length=at-offset;
            left.entries[left.count++]=entry; right.entries[right.count++]=suffix;
        }
        offset=end;
    }
}
fn void split_styles(TextRuns input,uint at,TextRuns* left,TextRuns* right) @private
{
    uint offset=0;
    foreach (entry : input.entries[:input.count])
    {
        uint end=offset+entry.length;
        if (end<=at) { left.entries[left.count++]=entry; }
        else if (offset>=at) { right.entries[right.count++]=entry; }
        else
        {
            TextRun suffix=entry; suffix.length=end-at; entry.length=at-offset;
            left.entries[left.count++]=entry; right.entries[right.count++]=suffix;
        }
        offset=end;
    }
}
fn StyledTextLineSplit? StyledTextLine.split_at(self,uint at) @noinline
{
    StyledTextLineData* data=styled_text_line_resource(self)!;
    TextLineSplit raw=data.original.split_at(at)!; defer raw.dispose();
    TextRuns left_styles,right_styles; DecorationRuns left_decorations,right_decorations;
    split_styles(data.styles,at,&left_styles,&right_styles);
    split_decorations(data.decorations,at,&left_decorations,&right_decorations);
    StyledTextLineSplit result; bool published=false;
    defer { if (!published) result.dispose(); }
    result.prefix=retain_stored_style(&raw.prefix,left_styles,left_decorations)!;
    result.suffix=retain_stored_style(&raw.suffix,right_styles,right_decorations)!;
    published=true; return result;
}

// Stored split/cursor contracts: GPUI line.rs/line_layout.rs, Zed Industries,
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0. Explicit root pins,
// finite storage and checked C3 owners are original integration policy.
module text;
import text::backend @public, text::unicode, std::math;
excuse { STORED_LINE_GEOMETRY_UNAVAILABLE, ADJUSTED_LINE_CURSOR }
struct StoredLineData @private
{
    backend::ShapeRun[] runs; ShapedGlyph[] glyphs; uint fonts;
}
fn void StoredLineData.dispose(&self)
{ mem::free(self.runs); mem::free(self.glyphs); mem::free(self); }
struct TextLineSplit { TextLine prefix,suffix; }
fn void TextLineSplit.dispose(&self) { self.suffix.dispose(); self.prefix.dispose(); }
struct StyledTextLineSplit { StyledTextLine prefix,suffix; }
fn void StyledTextLineSplit.dispose(&self) { self.suffix.dispose(); self.prefix.dispose(); }
fn TextLine? physical_line_root(TextLine line) @private
{
    TextLineData* data=line_resource(line)!;
    while (data.source.system) { line=data.source; data=line_resource(line)!; }
    return line;
}
fn TextLineData*? physical_line_data(TextLineData* data) @private
{
    while (data.source.system) data=line_resource(data.source)!;
    return data;
}
fn void? stored_boundary(TextLineData* data,uint at) @private
{
    if (at>data.length || (at<data.length && (data.storage[at]&0xc0)==0x80)) return INVALID_TEXT~;
}
fn uint glyph_partition(ShapedGlyph[] glyphs,uint at) @private
{
    // Rust slice::partition_point's binary predicate search, per source run.
    uint first=0; uint count=(uint)glyphs.len;
    while (count)
    {
        uint step=count/2; uint middle=first+step;
        if (glyphs[middle].index<at) { first=middle+1; count-=step+1; }
        else { count=step; }
    }
    return first;
}
fn FontRuns fragment_fonts(FontRuns input,uint start,uint end) @private
{
    FontRuns result; uint offset=0;
    foreach (entry : input.entries[:input.count])
    {
        uint next=offset+entry.length; uint left=math::max(start,offset); uint right=math::min(end,next);
        if (left<right) { entry.length=right-left; result.entries[result.count++]=entry; }
        offset=next;
    }
    return result;
}
fn TextLine? retain_stored_line(TextLine source,uint start,uint end,float width,
    backend::ShapeRun[] runs,ShapedGlyph[] glyphs,uint fonts) @private
{
    TextLineData* original=line_resource(source)!;
    stored_boundary(original,start)!; stored_boundary(original,end)!;
    if (start>end || !math::is_finite(width) || runs.len>SHAPED_RUN_LIMIT || glyphs.len>SHAPED_GLYPH_LIMIT || fonts>SHAPED_FONT_LIMIT) return INVALID_TEXT~;
    LineResource resource={mem::new(TextLineData)}; bool published=false;
    defer { if (!published) resource.dispose(); }
    TextLineData* data=resource.data;
    data.source=physical_line_root(source)!.clone()!;
    data.layout=original.layout; data.layout.metrics.trailing_width=width;
    data.size=original.size; data.primary=original.primary; data.options=original.options;
    data.fonts=fragment_fonts(original.fonts,start,end);
    if (data.fonts.count) data.primary=data.fonts.entries[0].font;
    data.length=end-start; data.force_option=original.force_option;
    foreach (i,byte : original.storage[start:end-start]) data.storage[i]=byte;
    data.stored=mem::new(StoredLineData); data.stored.fonts=fonts;
    data.stored.runs=mem::new_array(backend::ShapeRun,runs.len);
    data.stored.glyphs=mem::new_array(ShapedGlyph,glyphs.len);
    foreach (i,run : runs) data.stored.runs[i]=run;
    foreach (i,glyph : glyphs) data.stored.glyphs[i]=glyph;
    LineOwner token=source.system.state.lines.new(resource)!; published=true;
    return {source.system,token};
}

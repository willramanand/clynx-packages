// GPUI line.rs ShapedLineCursor::take_until, Zed Industries, Apache-2.0.
// Ordered traversal advances runs/glyphs/decorations once; unordered traversal
// uses sequential source splits. C3 commits progress only after publication.
module text;
import text::backend @public, std::math;
struct StoredPieceWork @private
{
    backend::ShapeRun[SHAPED_RUN_LIMIT] runs;
    ShapedGlyph[SHAPED_GLYPH_LIMIT] glyphs;
    uint count,used;
}
fn TextRuns cursor_styles(TextRuns input,uint start,uint end) @private
{
    TextRuns result; uint offset=0;
    foreach (entry : input.entries[:input.count])
    {
        uint next=offset+entry.length; uint first=math::max(start,offset); uint last=math::min(end,next);
        if (first<last) { entry.length=last-first; result.entries[result.count++]=entry; }
        offset=next;
    }
    return result;
}
fn StyledTextLine? StyledLineCursor.take_until(self,uint at) @noinline
{
    StyledLineCursorData* data=styled_line_cursor_resource(self)!;
    StyledTextLineData* original=styled_text_line_resource(data.original)!;
    TextLineData* raw=line_resource(original.original)!;
    if (at<data.byte_index) return INVALID_TEXT~;
    stored_boundary(raw,at)!;
    if (!data.ordered)
    {
        StyledTextLineSplit split=data.remainder.split_at(at-data.byte_index)!; defer split.dispose();
        StyledTextLine old=data.remainder.take(); data.remainder=split.suffix.take();
        data.byte_index=at; data.x_offset=stored_x(data.input,at); old.dispose();
        return split.prefix.take();
    }
    StoredPieceWork* work=mem::new(StoredPieceWork); defer mem::free(work);
    uint run_index=data.run_index; uint glyph_index=data.glyph_index; float next_x=data.input.width;
    while (run_index<data.input.counts.runs)
    {
        ShapedRun run=data.input.runs[run_index]; uint first=work.used;
        while (glyph_index<run.count && data.input.glyphs[run.first+glyph_index].index<at)
        {
            ShapedGlyph glyph=data.input.glyphs[run.first+glyph_index++];
            if (glyph.index<data.byte_index) return TEXT_FAILED~;
            glyph.index-=data.byte_index; glyph.position.x-=data.x_offset;
            work.glyphs[work.used++]=glyph;
        }
        if (work.used>first) work.runs[work.count++]={run.font.index,first,work.used-first,run.font_size,run.rtl,run.color_font};
        if (glyph_index<run.count) { next_x=data.input.glyphs[run.first+glyph_index].position.x; break; }
        run_index++; glyph_index=0;
    }
    DecorationRuns decorations;
    uint decoration_index=data.decoration_index; uint decoration_offset=data.decoration_offset;
    while (decoration_index<original.decorations.count)
    {
        DecorationRun entry=original.decorations.entries[decoration_index]; uint length=entry.length;
        if (!(decoration_offset<at || (!length && decoration_offset==at))) break;
        uint end=decoration_offset+length; uint start=math::max(decoration_offset,data.byte_index);
        entry.length=math::min(end,at)-start;
        if (entry.length || !length) decorations.entries[decorations.count++]=entry;
        if (end<=at) { decoration_index++; decoration_offset=end; }
        else { break; }
    }
    TextLine piece=retain_stored_line(original.original,data.byte_index,at,next_x-data.x_offset,
        work.runs[:work.count],work.glyphs[:work.used],data.input.counts.fonts)!;
    defer piece.dispose();
    StyledTextLine result=retain_stored_style(&piece,cursor_styles(original.styles,data.byte_index,at),decorations)!;
    data.byte_index=at; data.x_offset=next_x; data.run_index=run_index; data.glyph_index=glyph_index;
    data.decoration_index=decoration_index; data.decoration_offset=decoration_offset;
    return result;
}

// Forward stored-line cursor ownership adapts GPUI ShapedLineCursor, Zed
// Industries, Apache-2.0. Explicit checked shared C3 leases replace borrowing.
module text;
import ownership, ownership::lease @public;
struct StyledLineCursorData @private
{
    StyledTextLine original,remainder; GlyphQueryData* input;
    uint byte_index,run_index,glyph_index,decoration_index,decoration_offset;
    float x_offset; bool ordered;
}
struct StyledLineCursorResource @private { StyledLineCursorData* data; }
fn void StyledLineCursorResource.dispose(&self)
{
    if (self.data)
    { self.data.remainder.dispose(); self.data.original.dispose(); mem::free(self.data.input); mem::free(self.data); }
    *self={};
}
alias StyledLineCursorLeases=lease::Registry{StyledLineCursorResource};
alias StyledLineCursorOwner=lease::Owner{StyledLineCursorResource};
alias StyledLineCursorToken=lease::Weak{StyledLineCursorResource};
struct StyledLineCursor { TextSystem* system; StyledLineCursorOwner token; }
struct WeakStyledLineCursor { TextSystem* system; StyledLineCursorToken token; }
fn StyledLineCursorData*? styled_line_cursor_resource(StyledLineCursor cursor) @private
{
    if (!cursor.system) return ownership::STALE_HANDLE~;
    text_system_ok(cursor.system)!;
    if (cursor.token.registry!=&cursor.system.state.cursors) return ownership::STALE_HANDLE~;
    StyledLineCursorResource* resource=lease::access{StyledLineCursorResource}(cursor.token)!;
    if (!resource.data || !resource.data.input) return ownership::STALE_HANDLE~;
    (void)styled_text_line_resource(resource.data.original)!;
    return resource.data;
}
fn StyledLineCursor? StyledTextLine.cursor(self) @noinline
{
    StyledTextLineData* styled=styled_text_line_resource(self)!;
    TextLineData* original=line_resource(styled.original)!;
    if (styled.original.length()! != original.length) return ADJUSTED_LINE_CURSOR~;
    StyledLineCursorResource resource={mem::new(StyledLineCursorData)}; bool published=false;
    defer { if (!published) resource.dispose(); }
    StyledLineCursorData* data=resource.data;
    data.original=self.clone()!; data.input=mem::new(GlyphQueryData);
    glyph_query_data(styled.original,data.input)!;
    data.ordered=true; bool first=true; uint previous=0;
    foreach (run : data.input.runs[:data.input.counts.runs]) foreach (glyph : data.input.glyphs[run.first:run.count])
    { if (!first && glyph.index<previous) data.ordered=false; previous=glyph.index; first=false; }
    if (!data.ordered) data.remainder=self.clone()!;
    StyledLineCursorOwner token=self.system.state.cursors.new(resource)!; published=true;
    return {self.system,token};
}
// Explicit clones share one forward position; they do not fork traversal.
fn StyledLineCursor? StyledLineCursor.clone(self)
{ (void)styled_line_cursor_resource(self)!; return {self.system,self.token.clone()!}; }
fn StyledLineCursor StyledLineCursor.take(&self) { StyledLineCursor result=*self; *self={}; return result; }
fn void? StyledLineCursor.release(&self)
{ (void)styled_line_cursor_resource(*self)!; self.token.release()!; *self={}; }
fn void StyledLineCursor.dispose(&self) { if (self.system) self.release()!!; }
fn float? StyledLineCursor.x_offset(self) => styled_line_cursor_resource(self)!.x_offset;
fn WeakStyledLineCursor? StyledLineCursor.downgrade(self)
{ (void)styled_line_cursor_resource(self)!; return {self.system,self.token.downgrade()!}; }
fn StyledLineCursor? WeakStyledLineCursor.upgrade(self)
{
    if (!self.system) return ownership::STALE_HANDLE~;
    text_system_ok(self.system)!;
    if (self.token.registry!=&self.system.state.cursors) return ownership::STALE_HANDLE~;
    return {self.system,self.token.upgrade()!};
}

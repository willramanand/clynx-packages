// Retained ShapedLine decoration ownership adapts pinned GPUI line.rs,
// Zed Industries, Apache-2.0. Checked C3 registries replace implicit Arc/Drop.
module text;
import ownership, ownership::bounded_lease @public, render::color, std::math;
struct DecorationRun
{
    uint length; color::Linear color,background;
    Decoration underline,strikethrough; bool has_background;
}
struct DecorationRuns { DecorationRun[FONT_RUN_LIMIT] entries; uint count; }
struct StyledTextLineData @private { TextLine original; TextRuns styles; DecorationRuns decorations; }
struct StyledTextLineResource @private { StyledTextLineData* data; }
fn void StyledTextLineResource.dispose(&self)
{ if (self.data) { self.data.original.dispose(); mem::free(self.data); } *self={}; }
alias StyledTextLineLeases=bounded_lease::Registry{StyledTextLineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY};
alias StyledTextLineOwner=bounded_lease::Owner{StyledTextLineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY};
alias StyledTextLineToken=bounded_lease::Weak{StyledTextLineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY};
struct StyledTextLine { TextSystem* system; StyledTextLineOwner token; }
struct WeakStyledTextLine { TextSystem* system; StyledTextLineToken token; }
fn StyledTextLineData*? styled_text_line_resource(StyledTextLine value) @private
{
    if (!value.system) return ownership::STALE_HANDLE~;
    text_system_ok(value.system)!;
    if (value.token.registry!=&value.system.state.styled_lines) return ownership::STALE_HANDLE~;
    StyledTextLineResource* resource=bounded_lease::access{StyledTextLineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY}(value.token)!;
    if (!resource.data || resource.data.decorations.count>FONT_RUN_LIMIT) return INVALID_TEXT~;
    (void)line_resource(resource.data.original)!;
    return resource.data;
}
fn StyledTextLine? StyledTextLine.clone(self)
{ (void)styled_text_line_resource(self)!; return {self.system,self.token.clone()!}; }
fn StyledTextLine StyledTextLine.take(&self) { StyledTextLine result=*self; *self={}; return result; }
fn void? StyledTextLine.release(&self)
{ (void)styled_text_line_resource(*self)!; self.token.release()!; *self={}; }
fn void StyledTextLine.dispose(&self) { if (self.system) self.release()!!; }
fn WeakStyledTextLine? StyledTextLine.downgrade(self)
{ (void)styled_text_line_resource(self)!; return {self.system,self.token.downgrade()!}; }
fn StyledTextLine? WeakStyledTextLine.upgrade(self)
{
    if (!self.system) return ownership::STALE_HANDLE~;
    text_system_ok(self.system)!;
    if (self.token.registry!=&self.system.state.styled_lines) return ownership::STALE_HANDLE~;
    return {self.system,self.token.upgrade()!};
}
fn TextLine? StyledTextLine.layout(self) => styled_text_line_resource(self)!.original.clone();
fn uint? StyledTextLine.length(self) => styled_text_line_resource(self)!.original.length();
fn StyledTextLine? StyledTextLine.with_len(self,uint length)
{
    StyledTextLineData* data=styled_text_line_resource(self)!;
    StyledTextLineResource resource={mem::new(StyledTextLineData)}; bool published=false;
    defer { if (!published) resource.dispose(); }
    resource.data.original=data.original.with_len(length)!;
    resource.data.styles=data.styles; resource.data.decorations=data.decorations;
    StyledTextLineOwner token=self.system.state.styled_lines.new(resource)!; published=true;
    return {self.system,token};
}
fn LineMeasurements? StyledTextLine.measurements(self) => styled_text_line_resource(self)!.original.measurements();
fn uint? StyledTextLine.decoration_count(self) => styled_text_line_resource(self)!.decorations.count;
fn uint? StyledTextLine.copy_decorations(self,uint start,DecorationRun[] output)
{
    StyledTextLineData* data=styled_text_line_resource(self)!;
    if (start>data.decorations.count) return INVALID_TEXT~;
    uint count=(uint)math::min(output.len,(sz)(data.decorations.count-start));
    foreach (i,&entry : output[:count]) *entry=data.decorations.entries[start+i];
    return count;
}
fn uint? StyledTextLine.copy_text(self,char[] output) => styled_text_line_resource(self)!.original.copy_text(output);

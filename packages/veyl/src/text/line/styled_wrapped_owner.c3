// Retained WrappedLine ownership/decorations adapt pinned GPUI line.rs,
// Zed Industries, Apache-2.0. C3 leases replace implicit Arc/Drop.
module text;
import ownership, ownership::bounded_lease @public, text::geometry, std::math;
struct StyledWrappedLineData @private { WrappedLine original; TextRuns styles; DecorationRuns decorations; }
struct StyledWrappedLineResource @private { StyledWrappedLineData* data; }
fn void StyledWrappedLineResource.dispose(&self)
{ if (self.data) { self.data.original.dispose(); mem::free(self.data); } *self={}; }
alias StyledWrappedLineLeases=bounded_lease::Registry{StyledWrappedLineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY};
alias StyledWrappedLineOwner=bounded_lease::Owner{StyledWrappedLineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY};
alias StyledWrappedLineToken=bounded_lease::Weak{StyledWrappedLineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY};
struct StyledWrappedLine { TextSystem* system; StyledWrappedLineOwner token; }
struct WeakStyledWrappedLine { TextSystem* system; StyledWrappedLineToken token; }
fn StyledWrappedLineData*? styled_wrapped_line_resource(StyledWrappedLine value) @private
{
    if (!value.system) return ownership::STALE_HANDLE~;
    text_system_ok(value.system)!;
    if (value.token.registry!=&value.system.state.styled_wrapped_lines) return ownership::STALE_HANDLE~;
    StyledWrappedLineResource* resource=bounded_lease::access{StyledWrappedLineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY}(value.token)!;
    if (!resource.data || resource.data.styles.count>FONT_RUN_LIMIT || resource.data.decorations.count>FONT_RUN_LIMIT) return INVALID_TEXT~;
    (void)wrapped_line_resource(resource.data.original)!;
    return resource.data;
}
fn StyledWrappedLine? StyledWrappedLine.clone(self)
{ (void)styled_wrapped_line_resource(self)!; return {self.system,self.token.clone()!}; }
fn StyledWrappedLine StyledWrappedLine.take(&self) { StyledWrappedLine result=*self; *self={}; return result; }
fn void? StyledWrappedLine.release(&self)
{ (void)styled_wrapped_line_resource(*self)!; self.token.release()!; *self={}; }
fn void StyledWrappedLine.dispose(&self) { if (self.system) self.release()!!; }
fn WeakStyledWrappedLine? StyledWrappedLine.downgrade(self)
{ (void)styled_wrapped_line_resource(self)!; return {self.system,self.token.downgrade()!}; }
fn StyledWrappedLine? WeakStyledWrappedLine.upgrade(self)
{
    if (!self.system) return ownership::STALE_HANDLE~;
    text_system_ok(self.system)!;
    if (self.token.registry!=&self.system.state.styled_wrapped_lines) return ownership::STALE_HANDLE~;
    return {self.system,self.token.upgrade()!};
}
fn WrappedLine? StyledWrappedLine.layout(self) => styled_wrapped_line_resource(self)!.original.clone();
fn WrapPlan? StyledWrappedLine.plan(self) => styled_wrapped_line_resource(self)!.original.plan();
fn uint? StyledWrappedLine.length(self) => styled_wrapped_line_resource(self)!.original.length();
fn uint? StyledWrappedLine.copy_text(self,char[] output) => styled_wrapped_line_resource(self)!.original.copy_text(output);
fn geometry::Size? StyledWrappedLine.size(self,float line_height=0) => styled_wrapped_line_resource(self)!.original.size(line_height);
fn float? StyledWrappedLine.font_size(self) => styled_wrapped_line_resource(self)!.original.font_size();
fn uint? StyledWrappedLine.decoration_count(self) => styled_wrapped_line_resource(self)!.decorations.count;
fn uint? StyledWrappedLine.copy_decorations(self,uint start,DecorationRun[] output)
{
    StyledWrappedLineData* data=styled_wrapped_line_resource(self)!;
    if (start>data.decorations.count) return INVALID_TEXT~;
    uint count=(uint)math::min(output.len,(sz)(data.decorations.count-start));
    foreach (i,&entry : output[:count]) *entry=data.decorations.entries[start+i];
    return count;
}
fn Caret? StyledWrappedLine.caret(self,uint offset,CaretAffinity affinity=CaretAffinity.UPSTREAM,TextAlignment alignment=TextAlignment.START)
    => styled_wrapped_line_resource(self)!.original.caret(offset,affinity,alignment);
fn TextHit? StyledWrappedLine.hit_text(self,float x,float y,TextAlignment alignment=TextAlignment.START)
    => styled_wrapped_line_resource(self)!.original.hit_text(x,y,alignment);
fn Regions? StyledWrappedLine.selection_regions(self,uint start,uint end,TextAlignment alignment=TextAlignment.START)
    => styled_wrapped_line_resource(self)!.original.selection_regions(start,end,alignment);

module text;
import text::geometry, std::math;
fn WrapPlan? WrappedLine.plan(self) => wrapped_line_resource(self)!.plan;
fn LineWrapOptions? WrappedLine.options(self) => wrapped_line_resource(self)!.options;
fn float? WrappedLine.width(self) => wrapped_line_resource(self)!.width;
fn TextLine? WrappedLine.unwrapped(self) => wrapped_line_resource(self)!.original.clone();
fn uint? WrappedLine.copy_text(self,char[] output) => wrapped_line_resource(self)!.original.copy_text(output);
fn float? WrappedLine.font_size(self)
{ return line_resource(wrapped_line_resource(self)!.original)!.size; }
fn uint? WrappedLine.length(self)
{ return line_resource(wrapped_line_resource(self)!.original)!.length; }
fn geometry::Size? WrappedLine.size(self,float line_height=0)
{
    WrappedLineData* data=wrapped_line_resource(self)!;
    if (!math::is_finite(line_height) || line_height<0 || line_height>1024) return INVALID_TEXT~;
    float height=line_height ? line_height : data.original.measurements()!.height;
    return {data.width,height*(float)data.plan.count};
}
fn float? WrappedLine.ascent(self) => wrapped_line_resource(self)!.original.measurements()!.ascent;
fn float? WrappedLine.descent(self) => wrapped_line_resource(self)!.original.measurements()!.descent;

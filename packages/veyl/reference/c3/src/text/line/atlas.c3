// Original checked C3 integration of retained native layouts with the existing
// atlas. GPUI line-layout/paint contracts: Zed Industries, Apache-2.0.
module text;
import platform;
fn Font retained_font_key(TextLineData* data) @private
{ return data.fonts.count>1 ? (Font){} : data.primary; }
fn FontRuns retained_runs_key(TextLineData* data) @private
{ return data.fonts.count>1 ? data.fonts : (FontRuns){}; }
fn Run? Atlas.prepare_line(&self,TextLine line) @noinline
{
    TextLineData* data=line_resource(line)!;
    if (data.stored) return STORED_LINE_GEOMETRY_UNAVAILABLE~;
    if (data.force_option.enabled) return FORCE_WIDTH_UNSUPPORTED~;
    if (self.thread!=platform::thread_id()) return WRONG_THREAD~;
    if (!data.length) return {.width=data.layout.metrics.trailing_width,.height=data.layout.metrics.height};
    return prepare(self,(String)data.storage[:data.length],data.size,0,0,false,retained_font_key(data),retained_runs_key(data),data.options,&data.layout,data.boundaries);
}
fn Run? Atlas.prepare_line_region(&self,TextLine line,uint start,uint span) @noinline
{
    TextLineData* data=line_resource(line)!;
    if (data.stored) return STORED_LINE_GEOMETRY_UNAVAILABLE~;
    if (data.force_option.enabled) return FORCE_WIDTH_UNSUPPORTED~;
    if (!span) return INVALID_TEXT~;
    if (self.thread!=platform::thread_id()) return WRONG_THREAD~;
    if (!data.length)
    { if (start) return INVALID_TEXT~; return {.width=data.layout.metrics.trailing_width,.height=data.layout.metrics.height}; }
    return prepare(self,(String)data.storage[:data.length],data.size,start,span,true,retained_font_key(data),retained_runs_key(data),data.options,&data.layout,data.boundaries);
}
fn WrappedRun? Atlas.prepare_wrapped_line(&self,WrappedLine line,TextAlignment alignment=TextAlignment.START,float phase_y=0) @noinline
{
    WrappedLineData* data=wrapped_line_resource(line)!;
    TextLineData* original=line_resource(data.original)!;
    float width=data.options.enabled ? data.options.width : original.snapshot.width;
    return wrapped(self,(String)original.storage[:original.length],original.size,width,data.options.max_lines,
        retained_font_key(original),retained_runs_key(original),original.options,true,alignment,data.options.enabled,phase_y,
        &original.layout,&original.snapshot,&data.plan,original.boundaries);
}

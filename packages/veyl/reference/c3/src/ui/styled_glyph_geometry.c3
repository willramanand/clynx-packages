// Source glyph-index decoration state follows pinned GPUI line.rs paint_line /
// paint_line_background; Zed Industries, Apache-2.0. Explicit copied packets and
// bounded temporary staging are original C3 integration policy.
module ui;
import text @public, std::math;
struct PreparedStyledSegment @private
{
    float x,y; Color color; text::Decoration style;
    uint start,end; bool active;
}
struct PreparedStyledWork @private
{
    GlyphLineWork base;
    StyledGlyphInstance[text::SHAPED_GLYPH_LIMIT] instances;
    StyledGlyphOp[STYLED_GLYPH_OP_LIMIT] operations;
    text::ShapedCounts counts; text::LineMeasurements metrics;
    uint instance_count,operation_count;
    float x,y,height,scale,aligned,baseline,underline_y,strike_y,font_size;
}
fn bool prepared_styled_rect(Rect r) @private
    => r.valid() && math::abs(r.x)<=1000000 && math::abs(r.y)<=1000000 &&
        r.width<=1000000 && r.height<=1000000 && math::abs(r.x+r.width)<=1000000 && math::abs(r.y+r.height)<=1000000;
fn void? prepared_styled_append(PreparedStyledWork* work,StyledGlyphOp op) @private
{
    if (work.operation_count==STYLED_GLYPH_OP_LIMIT) return text::TEXT_FULL~;
    if (op.kind!=StyledGlyphOpKind.GLYPH && (!prepared_styled_rect(op.bounds) || !op.color.bounded() || op.start>op.end || op.end>text::MAX_TEXT)) return text::INVALID_TEXT~;
    work.operations[work.operation_count++]=op;
}
fn void? prepared_styled_background(PreparedStyledWork* work,PreparedStyledSegment segment,float raw_width) @private
{
    // Preserve source endpoint arithmetic before Window::snap_bounds rounds
    // near/far independently and clamps reversed far edges to the near edge.
    float left=underline_snap(segment.x*work.scale); float top=underline_snap(segment.y*work.scale);
    float right=math::max(left,underline_snap((segment.x+raw_width)*work.scale));
    float bottom=math::max(top,underline_snap((segment.y+work.height)*work.scale));
    Rect bounds={left,top,right-left,bottom-top};
    if (!prepared_styled_rect(bounds)) return text::INVALID_TEXT~;
    if (!bounds.width || !bounds.height) return;
    prepared_styled_append(work,{.kind=StyledGlyphOpKind.BACKGROUND,.bounds=bounds,.color=segment.color,.start=segment.start,.end=segment.end})!;
}
fn void? prepared_styled_decoration(PreparedStyledWork* work,PreparedStyledSegment segment,float end,float box_width,StyledGlyphOpKind kind) @private
{
    if (end==segment.x) segment.x-=box_width/2;
    float raw=end-segment.x;
    // Source round_stroke_to_device_pixel maps any nonzero negative width to1.
    float width=raw<0 ? 1 : raw*work.scale;
    text::Decoration style=segment.style;
    style.thickness*=work.scale; style=style.canonical()!;
    Rect bounds={segment.x*work.scale,segment.y*work.scale,width,style.thickness*(style.wavy ? 3.0f : 1.0f)};
    // Preflight the same stroke geometry execution will use, without emitting.
    (void)underline_geometry(bounds.x,bounds.y,bounds.width,style)!;
    prepared_styled_append(work,{.kind=kind,.bounds=bounds,.color=segment.color,.decoration=style,.start=segment.start,.end=segment.end})!;
}
fn float? prepared_styled_box(text::TextLine line,text::ShapedRun run,float size) @private
    => line.shaped_font(run.font)!.metrics.at_size(size)!.bounding_box.width;
fn bool prepared_styled_next(text::DecorationRuns* spans,uint glyph,uint* cursor,uint* end,text::DecorationRun* output,uint* start) @private
{
    while (*cursor<spans.count)
    {
        text::DecorationRun candidate=spans.entries[(*cursor)++];
        if (glyph < *end + candidate.length) { *output=candidate; *start=*end; *end+=candidate.length; return true; }
        *end+=candidate.length;
    }
    return false;
}
fn PreparedStyledSegment prepared_styled_segment(PreparedStyledWork* work,float x,text::Decoration style,Color foreground,uint start,uint end,bool strike) @private
{
    Color color=style.colored ? style.color : foreground;
    style.color=color; style.colored=true;
    return {x,strike ? work.strike_y : work.underline_y,color,style,start,end,true};
}
fn void? prepared_styled_backgrounds(PreparedStyledWork* work,text::TextLine line,text::DecorationRuns* spans) @private
{
    uint cursor=0; uint end=0; float box_width=0;
    PreparedStyledSegment active;
    foreach (run : work.base.runs[:work.counts.runs])
    {
        box_width=prepared_styled_box(line,run,work.font_size)!;
        for (uint i=run.first;i<run.first+run.count;i++)
        {
            text::ShapedGlyph glyph=work.base.glyphs[i]; float x=work.aligned+glyph.position.x;
            if (glyph.index<end) continue;
            text::DecorationRun span; uint start;
            bool found=prepared_styled_next(spans,glyph.index,&cursor,&end,&span,&start);
            PreparedStyledSegment finished;
            if (found)
            {
                if (active.active && (!span.has_background || !text::same_color(span.background,active.color))) { finished=active; active={}; }
                if (span.has_background && !active.active) { active={.x=x,.y=work.y,.color=span.background,.start=start,.end=end,.active=true}; }
                else if (active.active) { active.end=end; }
            }
            else { end=(uint)text::line_resource(line)!.length; finished=active; active={}; }
            if (finished.active)
            {
                // Pinned source computes width BEFORE shifting a zero-width
                // background origin. Such a transition stays zero and culls.
                float width=x-finished.x;
                if (finished.x==x) finished.x-=box_width/2;
                prepared_styled_background(work,finished,width)!;
            }
        }
    }
    if (active.active)
    {
        // Pinned source intentionally uses unaligned origin+original width.
        float last=work.x+work.metrics.width;
        if (last==active.x) active.x-=box_width/2;
        prepared_styled_background(work,active,last-active.x)!;
    }
}
fn void? prepared_styled_foreground(PreparedStyledWork* work,text::TextLine line,text::DecorationRuns* spans) @private
{
    uint cursor=0; uint end=0; float box_width=0; float first=work.x; bool first_glyph=true;
    Color color={0,0,0,1}; PreparedStyledSegment underline,strike;
    foreach (run : work.base.runs[:work.counts.runs])
    {
        box_width=prepared_styled_box(line,run,work.font_size)!;
        for (uint i=run.first;i<run.first+run.count;i++)
        {
            text::ShapedGlyph glyph=work.base.glyphs[i]; float x=work.aligned+glyph.position.x;
            if (first_glyph) { first=x; first_glyph=false; }
            PreparedStyledSegment finished_underline,finished_strike;
            if (glyph.index>=end)
            {
                text::DecorationRun span; uint start;
                if (prepared_styled_next(spans,glyph.index,&cursor,&end,&span,&start))
                {
                    // Match the pinned comparison against the current resolved
                    // style, including its now-explicit color field.
                    if (underline.active)
                    {
                        if (!text::same_decoration(span.underline,underline.style)) { finished_underline=underline; underline={}; }
                        else { underline.end=end; }
                    }
                    if (span.underline.enabled && !underline.active) underline=prepared_styled_segment(work,x,span.underline,span.color,start,end,false);
                    if (strike.active)
                    {
                        if (!text::same_decoration(span.strikethrough,strike.style)) { finished_strike=strike; strike={}; }
                        else { strike.end=end; }
                    }
                    if (span.strikethrough.enabled && !strike.active) strike=prepared_styled_segment(work,x,span.strikethrough,span.color,start,end,true);
                    color=span.color;
                }
                else { end=(uint)text::line_resource(line)!.length; finished_underline=underline; underline={}; finished_strike=strike; strike={}; }
            }
            if (finished_underline.active) prepared_styled_decoration(work,finished_underline,x,box_width,StyledGlyphOpKind.UNDERLINE)!;
            if (finished_strike.active) prepared_styled_decoration(work,finished_strike,x,box_width,StyledGlyphOpKind.STRIKETHROUGH)!;
            uint ordinal=work.instance_count++;
            GlyphPlacement placement=glyph_placement(x,work.y+work.baseline+glyph.position.y,work.scale)!;
            work.base.placements[ordinal]=placement;
            work.instances[ordinal].foreground=color;
            prepared_styled_append(work,{.kind=StyledGlyphOpKind.GLYPH,.glyph=ordinal})!;
        }
    }
    float last=first+work.metrics.width;
    if (underline.active) prepared_styled_decoration(work,underline,last,box_width,StyledGlyphOpKind.UNDERLINE)!;
    if (strike.active) prepared_styled_decoration(work,strike,last,box_width,StyledGlyphOpKind.STRIKETHROUGH)!;
}

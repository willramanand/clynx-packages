// Retained styled wrapped paint follows pinned GPUI line.rs, Zed Industries,
// Apache-2.0. Original C3 transactional row-mask/paint packet integration.
module text;
import platform, std::math;
fn WrappedStyledLine? Atlas.prepare_styled_wrapped_line(&self,StyledWrappedLine line,TextAlignment alignment=TextAlignment.START,float phase_y=0,LinePaintWidth paint_width={}) @noinline
{
    StyledWrappedLineData* styled=styled_wrapped_line_resource(line)!;
    WrappedLineData* wrapped=wrapped_line_resource(styled.original)!;
    TextLineData* original=line_resource(wrapped.original)!;
    if (self.thread!=platform::thread_id()) return WRONG_THREAD~;
    if (!math::is_finite(phase_y) || phase_y<0 || phase_y>=1) return INVALID_TEXT~;
    paint_width=paint_width.canonical()!;
    float width=paint_width.enabled ? paint_width.width : (wrapped.options.enabled ? wrapped.options.width : original.snapshot.width);
    (void)row_alignment_offset(0,width,alignment)!;
    WrappedStyledLine result={.line={.width=wrapped.width,.height=original.snapshot.height*(float)wrapped.plan.count},.plan=wrapped.plan};
    if (!original.length) return result;
    String value=(String)original.storage[:original.length];
    // Native effect ordinals follow source shaping segments, including a
    // background-only change. Keep those mask layers even if colors coincide.
    TextRuns* groups=&styled.styles; result.line.count=groups.count;
    float density=self.raster_scale();
    WrappedBitmapBounds bounds=wrapped_bounds(&original.layout,value,&original.snapshot,&wrapped.plan,width,alignment,phase_y,density)!;
    uint w=bounds.width; uint h=bounds.height;
    uint x=self.x; uint y=self.y; uint shelf=self.shelf_height;
    foreach (i,group : groups.entries[:groups.count])
    {
        if (x+w>WIDTH) { x=0; y+=shelf; shelf=0; }
        if (y+h>HEIGHT) return TEXT_FULL~;
        result.line.layers[i]={{result.line.width,result.line.height,x,y,w,h,bounds.left,bounds.top+phase_y,0,density},group.color};
        x+=w; shelf=math::max(shelf,h);
    }
    wrapped_paints(&original.layout,value,&original.snapshot,&wrapped.plan,styled.styles,width,alignment,&result.line)!;
    usz area=(usz)w*h;
    char[] pixels=mem::new_array(char,(sz)(area*(usz)groups.count)); defer mem::free(pixels);
    foreach (i,group : groups.entries[:groups.count])
    {
        char[] bitmap=pixels[(sz)(area*(usz)i):(sz)area];
        foreach (j,row : wrapped.plan.rows[:wrapped.plan.count])
        {
            float shift=row_alignment_offset(row.width,width,alignment)!;
            uint layer=groups.count>1 ? (uint)i : uint::max;
            if (!original.layout.raster_row(bitmap,w,h,bounds.left+shift,bounds.top+phase_y+(float)j*original.snapshot.height,
                value,original.snapshot.clusters[:original.snapshot.count],original.snapshot.visual[:original.snapshot.count],row.first,row.last,layer,density,row.origin)) return TEXT_FAILED~;
        }
    }
    // All geometry and masks succeeded; publication cannot fail.
    foreach (i,layer : result.line.layers[:result.line.count])
    {
        for (uint row=0;row<h;row++) for (uint col=0;col<w;col++)
        { self.pixels[(layer.run.y+row)*WIDTH+layer.run.x+col]=pixels[area*(usz)i+(usz)row*w+col]; }
    }
    self.x=x; self.y=y; self.shelf_height=shelf; return result;
}

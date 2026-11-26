// Original bounded row raster/cache over whole-line shaped clusters.
module text;
import text::backend @public, text::geometry, platform, std::math;
struct WrappedRun { Run run; WrapPlan plan; }
struct WrappedCache @private
{
    WrappedRun result; Font font; FontRuns runs; LineOptions options;
    sz offset,length; float size; uint max_lines; float wrap_width,phase_y; TextAlignment alignment; bool soft_wrap; LineBoundaries boundaries;
}
fn WrappedRun? wrapped(Atlas* atlas,String value,float size,float width,uint max_lines,Font font,FontRuns runs,LineOptions options,bool paint,TextAlignment alignment,bool soft_wrap=true,float phase_y=0,backend::Layout* retained=null,ShapedLine* original=null,WrapPlan* original_plan=null,LineBoundaries boundaries={}) @private
{
    if ((retained!=null)!=(original!=null) || (retained!=null)!=(original_plan!=null)) return INVALID_TEXT~;
    valid(value,size)!; options=options.canonical()!; font=canonical_font(font)!;
    valid_boundaries(value,boundaries)!;
    if (boundaries.count && !retained) return INVALID_TEXT~;
    if (runs.count) runs=runs.canonical(value)!;
    if (!math::is_finite(width) || width<0 || width>1000000 || max_lines>WRAP_ROW_LIMIT) return INVALID_TEXT~;
    (void)row_alignment_offset(0,width,alignment)!;
    if (!math::is_finite(phase_y) || phase_y<0 || phase_y>=1) return INVALID_TEXT~;
    if (atlas.thread!=platform::thread_id()) return WRONG_THREAD~;
    sz string_offset=-1;
    if (paint && value.len)
    {
        foreach (entry : atlas.cache[:atlas.count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) { string_offset=entry.offset; break; }
        foreach (entry : atlas.styled_cache[:atlas.styled_count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) { string_offset=entry.offset; break; }
        foreach (entry : atlas.wrapped_cache[:atlas.wrapped_count])
        {
            if (entry.length!=value.len || (String)atlas.strings[entry.offset:entry.length]!=value) continue;
            string_offset=entry.offset;
            if (entry.size==size && entry.wrap_width==width && entry.max_lines==max_lines && entry.phase_y==phase_y && entry.soft_wrap==soft_wrap && entry.alignment==alignment && same_font(entry.font,font) && same_runs(entry.runs,runs) && same_options(entry.options,options) && same_boundaries(entry.boundaries,boundaries)) return entry.result;
        }
        if (atlas.wrapped_count==atlas.wrapped_cache.len || (string_offset<0 && value.len>atlas.strings.len-atlas.string_count)) return TEXT_FULL~;
    }
    backend::Layout owned; defer owned.close();
    backend::Layout* layout=retained ? retained : &owned;
    if (!retained)
    {
        if (runs.count ? !layout.open_runs(value,size,runs) : !layout.open_font(value,size,font)) return TEXT_FAILED~;
        if (!layout.configure(value,options)) return TEXT_FAILED~;
    }
    ShapedLine* line=original ? original : mem::new(ShapedLine);
    defer { if (!original) mem::free(line); }
    if (!original) *line=shape_snapshot(layout,value)!;
    WrapPlan plan=original_plan ? *original_plan : line.wrap_plan(soft_wrap ? width : line.width,max_lines)!;
    WrappedRun result={.run={.width=soft_wrap ? math::min(width,line.width) : line.width,.height=line.height*(float)plan.count},.plan=plan};
    if (!math::is_finite(result.run.height) || result.run.height>1000000) return TEXT_FULL~;
    if (!paint || !value.len) return result;
    float density=atlas.raster_scale();
    WrappedBitmapBounds bounds=wrapped_bounds(layout,value,line,&plan,width,alignment,phase_y,density)!;
    float left=bounds.left; float top=bounds.top;
    uint pixels_w=bounds.width; uint pixels_h=bounds.height;
    uint x=atlas.x; uint y=atlas.y; uint shelf=atlas.shelf_height;
    if (x+pixels_w>WIDTH) { x=0; y+=shelf; shelf=0; }
    if (y+pixels_h>HEIGHT) return TEXT_FULL~;
    char[] bitmap=mem::new_array(char,(sz)(pixels_w*pixels_h)); defer mem::free(bitmap);
    foreach (i,row : plan.rows[:plan.count])
    {
        if (!layout.raster_row(bitmap,pixels_w,pixels_h,left+row_alignment_offset(row.width,width,alignment)!,top+phase_y+(float)i*line.height,value,line.clusters[:line.count],line.visual[:line.count],row.first,row.last,uint::max,density,row.origin)) return TEXT_FAILED~;
    }
    result.run.x=x; result.run.y=y; result.run.pixel_width=pixels_w; result.run.pixel_height=pixels_h;
    result.run.offset_x=left; result.run.offset_y=top+phase_y;
    result.run.raster_scale=density;
    // No mutation until every native row and all admission/capacity checks finish.
    for (uint row=0;row<pixels_h;row++) for (uint col=0;col<pixels_w;col++) atlas.pixels[(y+row)*WIDTH+x+col]=bitmap[row*pixels_w+col];
    if (string_offset<0)
    {
        string_offset=atlas.string_count;
        foreach (i,byte : value) atlas.strings[atlas.string_count+i]=byte;
        atlas.string_count+=value.len;
    }
    atlas.wrapped_cache[atlas.wrapped_count++]={result,font,runs,options,string_offset,value.len,size,max_lines,width,phase_y,alignment,soft_wrap,boundaries};
    atlas.x=x+pixels_w; atlas.y=y; atlas.shelf_height=math::max(shelf,pixels_h);
    return result;
}
fn WrappedRun? Atlas.prepare_wrapped(&self,String value,float size,float width,Font font={},LineOptions options={},uint max_lines=0,TextAlignment alignment=TextAlignment.START)
    => wrapped(self,value,size,width,max_lines,font,{},options,true,alignment);
fn WrappedRun? Atlas.prepare_wrapped_runs(&self,String value,float size,float width,FontRun[] runs,LineOptions options={},uint max_lines=0,TextAlignment alignment=TextAlignment.START)
    => wrapped(self,value,size,width,max_lines,{},font_runs(value,runs)!,options,true,alignment);
fn WrappedRun? Atlas.measure_wrapped(&self,String value,float size,float width,Font font={},LineOptions options={},uint max_lines=0,TextAlignment alignment=TextAlignment.START)
    => wrapped(self,value,size,width,max_lines,font,{},options,false,alignment);
fn WrappedRun? Atlas.measure_wrapped_runs(&self,String value,float size,float width,FontRun[] runs,LineOptions options={},uint max_lines=0,TextAlignment alignment=TextAlignment.START)
    => wrapped(self,value,size,width,max_lines,{},font_runs(value,runs)!,options,false,alignment);
struct WrappedBitmapBounds @private { float left,top; uint width,height; }
fn WrappedBitmapBounds? wrapped_bounds(backend::Layout* layout,String value,ShapedLine* line,WrapPlan* plan,float width,TextAlignment alignment,float phase_y=0,float scale=1) @private
{
    float min_x=0; float min_y=0; float max_x=0; float max_y=line.height*(float)plan.count+phase_y;
    foreach (i,row : plan.rows[:plan.count])
    {
        float shift=row_alignment_offset(row.width,width,alignment)!;
        min_x=math::min(min_x,shift); max_x=math::max(max_x,shift+row.width);
        geometry::Rect ink;
        if (!layout.row_bounds(shift,phase_y+(float)i*line.height,value,line.clusters[:line.count],line.visual[:line.count],row.first,row.last,&ink,scale,row.origin)) return TEXT_FAILED~;
        if (!math::is_finite(ink.x) || !math::is_finite(ink.y) || !math::is_finite(ink.width) || !math::is_finite(ink.height) || ink.width<0 || ink.height<0 || !math::is_finite(ink.x+ink.width) || !math::is_finite(ink.y+ink.height)) return TEXT_FAILED~;
        if (!ink.width || !ink.height) continue;
        min_x=math::min(min_x,ink.x); min_y=math::min(min_y,ink.y); max_x=math::max(max_x,ink.x+ink.width); max_y=math::max(max_y,ink.y+ink.height);
    }
    float left=(math::ceil(-min_x*scale)+1)/scale; float top=(math::ceil(-min_y*scale)+1)/scale;
    float rw=math::ceil((max_x+left)*scale+1); float rh=math::ceil((max_y+top)*scale+1);
    if (!math::is_finite(rw) || !math::is_finite(rh) || rw<1 || rh<1 || rw>WIDTH || rh>HEIGHT) return TEXT_FULL~;
    return {left,top,(uint)rw,(uint)rh};
}

// Original bounded row raster/cache over whole-line shaped clusters.
module text;
import text::backend @public, text::geometry, platform, std::math;
struct WrappedRun { Run run; WrapPlan plan; }
struct WrappedCache @private
{
    WrappedRun result; Font font; FontRuns runs; LineOptions options;
    sz offset,length; uint size,max_lines; float wrap_width;
}
fn WrappedRun? wrapped(Atlas* atlas,String value,uint size,float width,uint max_lines,Font font,FontRuns runs,LineOptions options,bool paint) @private
{
    valid(value,size)!; options=options.canonical()!; font=canonical_font(font)!;
    if (runs.count) runs=runs.canonical(value)!;
    if (!math::is_finite(width) || width<0 || width>1000000 || max_lines>WRAP_ROW_LIMIT) return INVALID_TEXT~;
    if (atlas.thread!=platform::thread_id()) return WRONG_THREAD~;
    sz string_offset=-1;
    if (paint)
    {
        foreach (entry : atlas.cache[:atlas.count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) { string_offset=entry.offset; break; }
        foreach (entry : atlas.styled_cache[:atlas.styled_count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) { string_offset=entry.offset; break; }
        foreach (entry : atlas.wrapped_cache[:atlas.wrapped_count])
        {
            if (entry.length!=value.len || (String)atlas.strings[entry.offset:entry.length]!=value) continue;
            string_offset=entry.offset;
            if (entry.size==size && entry.wrap_width==width && entry.max_lines==max_lines && same_font(entry.font,font) && same_runs(entry.runs,runs) && same_options(entry.options,options)) return entry.result;
        }
        if (atlas.wrapped_count==atlas.wrapped_cache.len || (string_offset<0 && value.len>atlas.strings.len-atlas.string_count)) return TEXT_FULL~;
    }
    backend::Layout layout; defer layout.close();
    if (runs.count ? !layout.open_runs(value,size,runs) : !layout.open_font(value,size,font)) return TEXT_FAILED~;
    if (!layout.configure(value,options)) return TEXT_FAILED~;
    ShapedLine line=shape_snapshot(&layout,value)!;
    WrapPlan plan=line.wrap_plan(width,max_lines)!;
    WrappedRun result={.run={.width=math::min(width,line.width),.height=line.height*(float)plan.count},.plan=plan};
    if (!math::is_finite(result.run.height) || result.run.height>1000000) return TEXT_FULL~;
    if (!paint || !value.len) return result;
    float extent=0;
    foreach (row : plan.rows[:plan.count]) extent=math::max(extent,row.width);
    float min_x=0; float min_y=0; float max_x=extent; float max_y=result.run.height;
    foreach (i,row : plan.rows[:plan.count])
    {
        geometry::Rect ink;
        if (!layout.row_bounds(-row.origin,(float)i*line.height,value,line.clusters[:line.count],line.visual[:line.count],row.first,row.last,&ink)) return TEXT_FAILED~;
        if (!math::is_finite(ink.x) || !math::is_finite(ink.y) || !math::is_finite(ink.width) || !math::is_finite(ink.height) || ink.width<0 || ink.height<0 || !math::is_finite(ink.x+ink.width) || !math::is_finite(ink.y+ink.height)) return TEXT_FAILED~;
        if (!ink.width || !ink.height) continue;
        min_x=math::min(min_x,ink.x); min_y=math::min(min_y,ink.y); max_x=math::max(max_x,ink.x+ink.width); max_y=math::max(max_y,ink.y+ink.height);
    }
    float left=math::ceil(-min_x)+1; float top=math::ceil(-min_y)+1;
    float rw=math::ceil(max_x+left+1); float rh=math::ceil(max_y+top+1);
    if (!math::is_finite(rw) || !math::is_finite(rh) || rw<1 || rh<1 || rw>WIDTH || rh>HEIGHT) return TEXT_FULL~;
    uint pixels_w=(uint)rw; uint pixels_h=(uint)rh;
    uint x=atlas.x; uint y=atlas.y; uint shelf=atlas.shelf_height;
    if (x+pixels_w>WIDTH) { x=0; y+=shelf; shelf=0; }
    if (y+pixels_h>HEIGHT) return TEXT_FULL~;
    char[] bitmap=mem::new_array(char,(sz)(pixels_w*pixels_h)); defer mem::free(bitmap);
    foreach (i,row : plan.rows[:plan.count])
    {
        if (!layout.raster_row(bitmap,pixels_w,pixels_h,left-row.origin,top+(float)i*line.height,value,line.clusters[:line.count],line.visual[:line.count],row.first,row.last)) return TEXT_FAILED~;
    }
    result.run.x=x; result.run.y=y; result.run.pixel_width=pixels_w; result.run.pixel_height=pixels_h;
    result.run.offset_x=left; result.run.offset_y=top;
    // No mutation until every native row and all admission/capacity checks finish.
    for (uint row=0;row<pixels_h;row++) for (uint col=0;col<pixels_w;col++) atlas.pixels[(y+row)*WIDTH+x+col]=bitmap[row*pixels_w+col];
    if (string_offset<0)
    {
        string_offset=atlas.string_count;
        foreach (i,byte : value) atlas.strings[atlas.string_count+i]=byte;
        atlas.string_count+=value.len;
    }
    atlas.wrapped_cache[atlas.wrapped_count++]={result,font,runs,options,string_offset,value.len,size,max_lines,width};
    atlas.x=x+pixels_w; atlas.y=y; atlas.shelf_height=math::max(shelf,pixels_h);
    return result;
}
fn WrappedRun? Atlas.prepare_wrapped(&self,String value,uint size,float width,Font font={},LineOptions options={},uint max_lines=0)
    => wrapped(self,value,size,width,max_lines,font,{},options,true);
fn WrappedRun? Atlas.prepare_wrapped_runs(&self,String value,uint size,float width,FontRun[] runs,LineOptions options={},uint max_lines=0)
    => wrapped(self,value,size,width,max_lines,{},font_runs(value,runs)!,options,true);
fn WrappedRun? Atlas.measure_wrapped(&self,String value,uint size,float width,Font font={},LineOptions options={},uint max_lines=0)
    => wrapped(self,value,size,width,max_lines,font,{},options,false);
fn WrappedRun? Atlas.measure_wrapped_runs(&self,String value,uint size,float width,FontRun[] runs,LineOptions options={},uint max_lines=0)
    => wrapped(self,value,size,width,max_lines,{},font_runs(value,runs)!,options,false);

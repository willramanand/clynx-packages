// Original row-aware styled atlas over shared whole-line shaping.
module text;
import text::backend @public, text::geometry, platform, std::math;
struct WrappedStyledLine { StyledLine line; WrapPlan plan; }
struct WrappedStyledCache @private
{
    WrappedStyledLine result; TextRuns styles; LineOptions options;
    sz offset,length; float size; uint max_lines; float width,phase_y; TextAlignment alignment; bool soft_wrap;
}
fn void? wrapped_paints(backend::Layout* layout,String value,ShapedLine* source,WrapPlan* plan,TextRuns styles,float width,TextAlignment alignment,StyledLine* output) @private
{
    foreach (i,row : plan.rows[:plan.count])
    {
        float shift=row_alignment_offset(row.width,width,alignment)!; float y=(float)i*source.height;
        uint offset=0;
        foreach (j,entry : styles.entries[:styles.count])
        {
            if (entry.underline.enabled && entry.underline.wavy && (!j || !same_wave_style(styles.entries[j-1],entry)))
            {
                uint end=offset;
                for (uint k=(uint)j;k<styles.count && same_wave_style(entry,styles.entries[k]);k++) end+=styles.entries[k].length;
                geometry::Regions wave=wrapped_regions(layout,value,source,row,offset,end,shift,y)!;
                append_wave_regions(output,wave,y+layout.metrics.baseline+layout.descent*0.618f,entry)!;
            }
            if (entry.has_background || (entry.underline.enabled && !entry.underline.wavy) || entry.strikethrough.enabled)
            {
                geometry::Regions regions=wrapped_regions(layout,value,source,row,offset,offset+entry.length,shift,y)!;
                foreach (region : regions.storage[:regions.count])
                {
                    if (entry.has_background) add_paint(output,region,entry.background,false)!;
                    if (entry.underline.enabled && !entry.underline.wavy) add_paint(output,{region.x,y+layout.metrics.baseline+layout.descent*0.618f,region.width,entry.underline.thickness},entry.underline.colored ? entry.underline.color : entry.color,true)!;
                    if (entry.strikethrough.enabled) add_paint(output,{region.x,y+layout.ascent*0.25f+layout.metrics.baseline*0.5f,region.width,entry.strikethrough.thickness},entry.strikethrough.colored ? entry.strikethrough.color : entry.color,true)!;
                }
            }
            offset+=entry.length;
        }
    }
}
// Scoped heap workspace replaces the existing shaped-snapshot allocation.
// Large copied plans/styles remain off the nested Element measurement stack.
struct WrappedStyledWork @private
{
    backend::Layout layout; ShapedLine source;
    TextRuns styles,groups; WrappedStyledLine result;
}
fn WrappedStyledLine? wrapped_styled(Atlas* atlas,String value,float size,float width,TextRuns styles,LineOptions options,uint max_lines,TextAlignment alignment,bool paint,bool soft_wrap=true,float phase_y=0,backend::Layout* retained=null,ShapedLine* original=null,WrapPlan* original_plan=null) @private
{
    if ((retained!=null)!=(original!=null) || (retained!=null)!=(original_plan!=null)) return INVALID_TEXT~;
    valid(value,size)!; options=options.canonical()!;
    WrappedStyledWork* work=mem::new(WrappedStyledWork); defer {work.layout.close();mem::free(work);}
    work.styles=styles.canonical(value)!;
    (void)row_alignment_offset(0,width,alignment)!;
    if (!math::is_finite(phase_y) || phase_y<0 || phase_y>=1) return INVALID_TEXT~;
    if (max_lines>WRAP_ROW_LIMIT) return INVALID_TEXT~;
    if (atlas.thread!=platform::thread_id()) return WRONG_THREAD~;
    sz string_offset=-1;
    if (paint && value.len)
    {
        foreach (&entry : atlas.cache[:atlas.count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) { string_offset=entry.offset; break; }
        foreach (&entry : atlas.styled_cache[:atlas.styled_count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) { string_offset=entry.offset; break; }
        foreach (&entry : atlas.wrapped_cache[:atlas.wrapped_count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) { string_offset=entry.offset; break; }
        foreach (&entry : atlas.wrapped_styled_cache[:atlas.wrapped_styled_count])
        {
            if (entry.length!=value.len || (String)atlas.strings[entry.offset:entry.length]!=value) continue;
            string_offset=entry.offset;
            if (entry.size==size && entry.width==width && entry.max_lines==max_lines && entry.phase_y==phase_y && entry.soft_wrap==soft_wrap && entry.alignment==alignment && same_options(entry.options,options) && same_text_runs_ref(&entry.styles,&work.styles)) return entry.result;
        }
        if (atlas.wrapped_styled_count==atlas.wrapped_styled_cache.len || (string_offset<0 && value.len>atlas.strings.len-atlas.string_count)) return TEXT_FULL~;
    }
    backend::Layout* layout=retained ? retained : &work.layout;
    if (!retained && (!layout.open_styled(value,size,work.styles) || !layout.configure(value,options))) return TEXT_FAILED~;
    ShapedLine* source=original ? original : &work.source;
    if (!original) shape_snapshot_into(layout,value,source)!;
    work.result.plan=original_plan ? *original_plan : source.wrap_plan(soft_wrap ? width : source.width,max_lines)!;
    WrapPlan* plan=&work.result.plan;
    WrappedStyledLine* result=&work.result;
    result.line={.width=soft_wrap ? math::min(width,source.width) : source.width,.height=source.height*(float)plan.count};
    if (!math::is_finite(result.line.height) || result.line.height>1000000) return TEXT_FULL~;
    if (!paint || !value.len) return *result;
    glyph_groups_into(&work.styles,&work.groups); TextRuns* groups=&work.groups; result.line.count=groups.count;
    float density=atlas.raster_scale();
    WrappedBitmapBounds bounds=wrapped_bounds(layout,value,source,plan,width,alignment,phase_y,density)!;
    uint w=bounds.width; uint h=bounds.height;
    uint x=atlas.x; uint y=atlas.y; uint shelf=atlas.shelf_height;
    foreach (i,group : groups.entries[:groups.count])
    {
        if (x+w>WIDTH) { x=0; y+=shelf; shelf=0; }
        if (y+h>HEIGHT) return TEXT_FULL~;
        result.line.layers[i]={{result.line.width,result.line.height,x,y,w,h,bounds.left,bounds.top+phase_y,0,density},group.color};
        x+=w; shelf=math::max(shelf,h);
    }
    wrapped_paints(layout,value,source,plan,work.styles,width,alignment,&result.line)!;
    usz area=(usz)w*h;
    char[] pixels=mem::new_array(char,(sz)(area*(usz)groups.count)); defer mem::free(pixels);
    foreach (i,group : groups.entries[:groups.count])
    {
        char[] bitmap=pixels[(sz)(area*(usz)i):(sz)area];
        foreach (j,row : plan.rows[:plan.count])
        {
            float shift=row_alignment_offset(row.width,width,alignment)!;
            if (!layout.raster_row(bitmap,w,h,bounds.left+shift-row.origin,bounds.top+phase_y+(float)j*source.height,value,source.clusters[:source.count],source.visual[:source.count],row.first,row.last,(uint)i,density)) return TEXT_FAILED~;
        }
    }
    // Every row/layer/geometry has succeeded; publish together.
    foreach (i,layer : result.line.layers[:result.line.count])
    {
        for (uint row=0;row<h;row++) for (uint col=0;col<w;col++) atlas.pixels[(layer.run.y+row)*WIDTH+layer.run.x+col]=pixels[area*(usz)i+(usz)row*w+col];
    }
    if (string_offset<0)
    {
        string_offset=atlas.string_count;
        foreach (i,byte : value) atlas.strings[atlas.string_count+i]=byte;
        atlas.string_count+=value.len;
    }
    WrappedStyledCache* entry=&atlas.wrapped_styled_cache[atlas.wrapped_styled_count];
    entry.result=*result;entry.styles=work.styles;entry.options=options;entry.offset=string_offset;entry.length=value.len;
    entry.size=size;entry.max_lines=max_lines;entry.width=width;entry.phase_y=phase_y;entry.alignment=alignment;entry.soft_wrap=soft_wrap;atlas.wrapped_styled_count++;
    atlas.x=x; atlas.y=y; atlas.shelf_height=shelf; return *result;
}
fn WrappedStyledLine? Atlas.prepare_wrapped_styled(&self,String value,float size,float width,TextRun[] styles,LineOptions options={},uint max_lines=0,TextAlignment alignment=TextAlignment.START)
    => wrapped_styled(self,value,size,width,text_runs(value,styles)!,options,max_lines,alignment,true);
fn WrappedStyledLine? Atlas.measure_wrapped_styled(&self,String value,float size,float width,TextRun[] styles,LineOptions options={},uint max_lines=0,TextAlignment alignment=TextAlignment.START)
    => wrapped_styled(self,value,size,width,text_runs(value,styles)!,options,max_lines,alignment,false);

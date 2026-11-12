// Original transactional layered atlas; native text still shapes one whole line.
module text;
import text::backend @public, text::geometry, render::color, platform, std::math;
fn void? add_paint(StyledLine* line,geometry::Rect bounds,color::Linear color,bool decoration,bool wavy=false) @private
{
    if (!math::is_finite(bounds.x) || !math::is_finite(bounds.y) || !math::is_finite(bounds.width) || !math::is_finite(bounds.height) || bounds.width<0 || bounds.height<0 || !math::is_finite(bounds.x+bounds.width) || !math::is_finite(bounds.y+bounds.height)) return TEXT_FAILED~;
    if (!bounds.width || !bounds.height) return;
    if (line.rectangle_count == RICH_RECT_LIMIT) return TEXT_FULL~;
    line.rectangles[line.rectangle_count++]={bounds,color,decoration,wavy};
}
fn bool same_wave_style(TextRun a,TextRun b) @private
{
    if (!a.underline.enabled || !a.underline.wavy || !b.underline.enabled || !b.underline.wavy || a.underline.thickness != b.underline.thickness) return false;
    return same_color(a.underline.colored ? a.underline.color : a.color,b.underline.colored ? b.underline.color : b.color);
}
fn void? append_wave_group(StyledLine* line,backend::Layout* layout,String value,uint start,uint end,TextRun style) @private
{
    geometry::Regions regions;
    if (!layout.regions(value,start,end,&regions) || regions.count>regions.storage.len) return TEXT_FAILED~;
    append_wave_regions(line,regions,layout.metrics.baseline+layout.descent*0.618f,style)!;
}
fn void? append_wave_regions(StyledLine* line,geometry::Regions regions,float y,TextRun style) @private
{
    foreach (region : regions.storage[:regions.count])
    {
        if (!math::is_finite(region.x) || !math::is_finite(region.width) || region.width<0 || !math::is_finite(region.x+region.width)) return TEXT_FAILED~;
    }
    for (uint i=1;i<regions.count;i++)
    {
        geometry::Rect next=regions.storage[i]; uint j=i;
        while (j && regions.storage[j-1].x>next.x) { regions.storage[j]=regions.storage[j-1]; j--; }
        regions.storage[j]=next;
    }
    float first=0; float last=0; bool active=false;
    color::Linear color=style.underline.colored ? style.underline.color : style.color;
    foreach (region : regions.storage[:regions.count])
    {
        if (!region.width) continue;
        if (active && region.x<=last) { last=math::max(last,region.x+region.width); continue; }
        if (active) add_paint(line,{first,y,last-first,style.underline.thickness*3},color,true,true)!;
        first=region.x; last=region.x+region.width; active=true;
    }
    if (active) add_paint(line,{first,y,last-first,style.underline.thickness*3},color,true,true)!;
}
fn StyledLine? prepare_styled_layout(Atlas* self,String value,float size,TextRun[] runs,LineOptions options,backend::Layout* retained=null,ShapedLine* original=null) @private @noinline
{
    valid(value,size)!; options=options.canonical()!; TextRuns selected=text_runs(value,runs)!;
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
    if ((retained!=null)!=(original!=null)) return INVALID_TEXT~;
    if (!value.len) return {.height=retained ? retained.metrics.height : options.height};
    sz string_offset=-1;
    foreach (entry : self.cache[:self.count]) if (entry.length == value.len && (String)self.strings[entry.offset:entry.length] == value) { string_offset=entry.offset; break; }
    foreach (entry : self.styled_cache[:self.styled_count])
    {
        if (entry.length != value.len || (String)self.strings[entry.offset:entry.length] != value) continue;
        string_offset=entry.offset;
        if (entry.size == size && same_options(entry.options,options) && same_text_runs(entry.styles,selected)) return entry.line;
    }
    if (self.styled_count == self.styled_cache.len || (string_offset<0 && value.len>self.strings.len-self.string_count)) return TEXT_FULL~;
    backend::Layout owned; defer owned.close();
    backend::Layout* layout=retained ? retained : &owned;
    if (!retained && (!layout.open_styled(value,size,selected) || !layout.configure(value,options))) return TEXT_FAILED~;
    ShapedLine* source=original;
    ShapedLine* owned_source;
    defer mem::free(owned_source);
    if (!source)
    {
        owned_source=mem::new(ShapedLine);
        *owned_source=shape_snapshot(layout,value)!;
        source=owned_source;
    }
    TextRuns groups=text::glyph_groups(selected); StyledLine line={.count=groups.count,.width=layout.metrics.trailing_width,.height=layout.metrics.height};
    float density=self.raster_scale();
    float left=(math::ceil(math::max(0.0f,layout.overhang.left)*density)+1)/density;
    float top=(math::ceil(math::max(0.0f,layout.overhang.top)*density)+1)/density;
    float rw=math::ceil((line.width+left)*density+math::ceil(math::max(0.0f,layout.overhang.right)*density)+1);
    float rh=math::ceil((line.height+top)*density+math::ceil(math::max(0.0f,layout.overhang.bottom)*density)+1);
    if (!math::is_finite(rw) || !math::is_finite(rh) || rw<1 || rh<1 || rw>WIDTH || rh>HEIGHT) return TEXT_FULL~;
    uint width=(uint)rw; uint height=(uint)rh;
    uint x=self.x; uint y=self.y; uint shelf=self.shelf_height;
    foreach (i,entry : groups.entries[:groups.count])
    {
        if (x+width>WIDTH) { x=0; y+=shelf; shelf=0; }
        if (y+height>HEIGHT) return TEXT_FULL~;
        line.layers[i]={{line.width,line.height,x,y,width,height,left,top,0,density},entry.color};
        x+=width; shelf=math::max(shelf,height);
    }
    // Geometry and every mask finish in temporary storage before atlas mutation.
    uint offset=0;
    foreach (i,entry : selected.entries[:selected.count])
    {
        if (entry.underline.enabled && entry.underline.wavy && (!i || !same_wave_style(selected.entries[i-1],entry)))
        {
            uint end=offset;
            for (uint j=(uint)i;j<selected.count && same_wave_style(entry,selected.entries[j]);j++) end+=selected.entries[j].length;
            append_wave_group(&line,layout,value,offset,end,entry)!;
        }
        geometry::Regions regions=wrapped_regions(layout,value,source,{0,source.count,0,source.width},offset,offset+entry.length,0,0)!;
        offset+=entry.length;
        foreach (region : regions.storage[:regions.count])
        {
            if (entry.has_background) add_paint(&line,{region.x,0,region.width,line.height},entry.background,false)!;
            if (entry.underline.enabled && !entry.underline.wavy) add_paint(&line,{region.x,layout.metrics.baseline+layout.descent*0.618f,region.width,entry.underline.thickness},entry.underline.colored ? entry.underline.color : entry.color,true)!;
            if (entry.strikethrough.enabled) add_paint(&line,{region.x,layout.ascent*0.25f+layout.metrics.baseline*0.5f,region.width,entry.strikethrough.thickness},entry.strikethrough.colored ? entry.strikethrough.color : entry.color,true)!;
        }
    }
    usz area=(usz)width*height;
    char[] bitmaps=mem::new_array(char,(sz)(area*(usz)groups.count)); defer mem::free(bitmaps);
    foreach (i,entry : groups.entries[:groups.count])
    {
        char[] bitmap=bitmaps[(sz)(area*(usz)i):(sz)area];
        bool complete=retained && groups.count==1 ? layout.raster(bitmap,width,height,left,top,density) : layout.raster_layer(bitmap,width,height,left,top,(uint)i,density);
        if (!complete) return TEXT_FAILED~;
    }
    foreach (i,layer : line.layers[:line.count])
    {
        for (uint row=0;row<height;row++) for (uint col=0;col<width;col++) self.pixels[(layer.run.y+row)*WIDTH+layer.run.x+col]=bitmaps[area*(usz)i+(usz)row*width+col];
    }
    if (string_offset<0)
    {
        string_offset=self.string_count;
        foreach (i,byte : value) self.strings[self.string_count+i]=byte;
        self.string_count+=value.len;
    }
    self.styled_cache[self.styled_count++]={line,selected,string_offset,value.len,size,options};
    self.x=x; self.y=y; self.shelf_height=shelf;
    return line;
}

fn StyledLine? Atlas.prepare_styled(&self,String value,float size,TextRun[] runs,LineOptions options={})
    => prepare_styled_layout(self,value,size,runs,options);
fn StyledLine? Atlas.prepare_styled_line(&self,StyledTextLine line) @noinline
{
    StyledTextLineData* styled=styled_text_line_resource(line)!;
    TextLineData* original=line_resource(styled.original)!;
    if (original.stored) return STORED_LINE_GEOMETRY_UNAVAILABLE~;
    if (original.force_option.enabled) return FORCE_WIDTH_UNSUPPORTED~;
    return prepare_styled_layout(self,(String)original.storage[:original.length],original.size,
        styled.styles.entries[:styled.styles.count],original.options,&original.layout,&original.snapshot);
}

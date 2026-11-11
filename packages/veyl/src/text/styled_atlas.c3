// Original transactional layered atlas; native text still shapes one whole line.
module text;
import text::backend @public, text::geometry, render::color, platform, std::math;
fn void? add_paint(StyledLine* line,geometry::Rect bounds,color::Linear color,bool decoration) @private
{
    if (!math::is_finite(bounds.x) || !math::is_finite(bounds.y) || !math::is_finite(bounds.width) || !math::is_finite(bounds.height) || bounds.width<0 || bounds.height<0 || !math::is_finite(bounds.x+bounds.width) || !math::is_finite(bounds.y+bounds.height)) return TEXT_FAILED~;
    if (!bounds.width || !bounds.height) return;
    if (line.rectangle_count == RICH_RECT_LIMIT) return TEXT_FULL~;
    line.rectangles[line.rectangle_count++]={bounds,color,decoration};
}
fn StyledLine? Atlas.prepare_styled(&self,String value,uint size,TextRun[] runs,LineOptions options={})
{
    valid(value,size)!; options=options.canonical()!; TextRuns selected=text_runs(value,runs)!;
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
    if (!value.len) return {.height=options.height};
    sz string_offset=-1;
    foreach (entry : self.cache[:self.count]) if (entry.length == value.len && (String)self.strings[entry.offset:entry.length] == value) { string_offset=entry.offset; break; }
    foreach (entry : self.styled_cache[:self.styled_count])
    {
        if (entry.length != value.len || (String)self.strings[entry.offset:entry.length] != value) continue;
        string_offset=entry.offset;
        if (entry.size == size && same_options(entry.options,options) && same_text_runs(entry.styles,selected)) return entry.line;
    }
    if (self.styled_count == self.styled_cache.len || (string_offset<0 && value.len>self.strings.len-self.string_count)) return TEXT_FULL~;
    backend::Layout layout; defer layout.close();
    if (!layout.open_styled(value,size,selected)) return TEXT_FAILED~;
    if (!layout.configure(value,options)) return TEXT_FAILED~;
    TextRuns groups=text::glyph_groups(selected); StyledLine line={.count=groups.count,.width=layout.metrics.trailing_width,.height=layout.metrics.height};
    float left=math::ceil(math::max(0.0f,layout.overhang.left))+1;
    float top=math::ceil(math::max(0.0f,layout.overhang.top))+1;
    float rw=math::ceil(line.width+left+math::ceil(math::max(0.0f,layout.overhang.right))+1);
    float rh=math::ceil(line.height+top+math::ceil(math::max(0.0f,layout.overhang.bottom))+1);
    if (!math::is_finite(rw) || !math::is_finite(rh) || rw<1 || rh<1 || rw>WIDTH || rh>HEIGHT) return TEXT_FULL~;
    uint width=(uint)rw; uint height=(uint)rh;
    uint x=self.x; uint y=self.y; uint shelf=self.shelf_height;
    foreach (i,entry : groups.entries[:groups.count])
    {
        if (x+width>WIDTH) { x=0; y+=shelf; shelf=0; }
        if (y+height>HEIGHT) return TEXT_FULL~;
        line.layers[i]={{line.width,line.height,x,y,width,height,left,top,0},entry.color};
        x+=width; shelf=math::max(shelf,height);
    }
    // Geometry and every mask finish in temporary storage before atlas mutation.
    uint offset=0;
    foreach (entry : selected.entries[:selected.count])
    {
        geometry::Regions regions;
        if (!layout.regions(value,offset,offset+entry.length,&regions) || regions.count>regions.storage.len) return TEXT_FAILED~;
        offset+=entry.length;
        foreach (region : regions.storage[:regions.count])
        {
            if (entry.has_background) add_paint(&line,{region.x,0,region.width,line.height},entry.background,false)!;
            if (entry.underline.enabled) add_paint(&line,{region.x,layout.metrics.baseline+layout.descent*0.618f,region.width,entry.underline.thickness},entry.underline.colored ? entry.underline.color : entry.color,true)!;
            if (entry.strikethrough.enabled) add_paint(&line,{region.x,layout.ascent*0.25f+layout.metrics.baseline*0.5f,region.width,entry.strikethrough.thickness},entry.strikethrough.colored ? entry.strikethrough.color : entry.color,true)!;
        }
    }
    usz area=(usz)width*height;
    char[] bitmaps=mem::new_array(char,(sz)(area*(usz)groups.count)); defer mem::free(bitmaps);
    foreach (i,entry : groups.entries[:groups.count])
    {
        if (!layout.raster_layer(bitmaps[(sz)(area*(usz)i):(sz)area],width,height,left,top,(uint)i)) return TEXT_FAILED~;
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

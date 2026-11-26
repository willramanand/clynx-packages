// Original ordered coverage-layer atlas; native COLR owns no persistent C3 data.
module text;
import text::backend @public, text::geometry, render::color, platform, std::math;
struct ColorPiece @private { GlyphLayer layer; char[] pixels; }
struct ColorWork @private
{
    ColorText result; ParagraphPlan plan;
    ColorPiece[COLOR_LAYER_LIMIT] pieces; uint count; usz bytes;
}
fn void ColorWork.dispose(&self)
{ foreach (&piece : self.pieces[:self.count]) mem::free(piece.pixels); }
fn void? color_paints(ColorWork* work,StyledLine paints,float y) @private
{
    if (paints.rectangle_count>RICH_RECT_LIMIT-work.result.rectangle_count) return TEXT_FULL~;
    foreach (rectangle : paints.rectangles[:paints.rectangle_count])
    {
        rectangle.bounds.y+=y;
        if (!math::is_finite(rectangle.bounds.y+rectangle.bounds.height)) return TEXT_FULL~;
        work.result.rectangles[work.result.rectangle_count++]=rectangle;
    }
}
fn void? stage_color_line(Atlas* atlas,ColorWork* work,String line,float size,float width,TextRuns styles,Font base,LineOptions options,bool wrap,TextAlignment alignment,uint max_lines,uint palette,PhysicalLine physical,uint ordinal,bool paint=true,WindowTextSystem* service=null) @noinline @private
{
    float y=work.plan.height;
    WrappedLine retained; defer retained.dispose();
    WrappedLineData* retained_wrap=null; TextLineData* retained_line=null;
    if (service)
    {
        retained=cached_atlas_physical_line(service,line,size,width,base,{},styles,options,wrap,max_lines ? max_lines-work.plan.count : 0,true)!;
        retained_wrap=wrapped_line_resource(retained)!; retained_line=line_resource(retained_wrap.original)!;
    }
    if (!line.len)
    {
        Run empty=retained_line ? (Run){.height=retained_line.snapshot.height} : atlas.measure("",size,base,options)!;
        if (work.plan.count==WRAP_ROW_LIMIT) return TEXT_FULL~;
        work.plan.rows[work.plan.count++]={physical.start,0,ordinal,0,0,y,empty.height,0,0,row_alignment_offset(0,width,alignment)!};
        work.plan.height=y+empty.height; return;
    }
    backend::Layout owned; defer owned.close();
    backend::Layout* layout=retained_line ? &retained_line.layout : &owned;
    if (!retained_line && (!layout.open_styled(line,size,styles) || !layout.configure(line,options))) return TEXT_FAILED~;
    ShapedLine* source=retained_line ? &retained_line.snapshot : mem::new(ShapedLine);
    defer { if (!retained_line) mem::free(source); }
    if (!retained_line) *source=shape_snapshot(layout,line)!;
    WrapPlan plan=retained_wrap ? retained_wrap.plan : source.wrap_plan(wrap ? width : source.width,max_lines ? max_lines-work.plan.count : 0)!;
    if (plan.count>WRAP_ROW_LIMIT-work.plan.count) return TEXT_FULL~;
    float logical_width=wrap ? math::min(width,source.width) : source.width;
    foreach (i,row : plan.rows[:plan.count])
    {
        work.plan.rows[work.plan.count++]={physical.start,physical.length,ordinal,row.first,row.last,y+(float)i*source.height,source.height,row.origin,row.width,row_alignment_offset(row.width,width,alignment)!};
    }
    work.plan.width=math::max(work.plan.width,logical_width);
    work.plan.height=y+source.height*(float)plan.count;
    if (!math::is_finite(work.plan.height) || work.plan.height>1000000) return TEXT_FULL~;
    work.plan.clamped=work.plan.clamped || plan.clamped;
    if (!paint) return;
    StyledLine paints;
    wrapped_paints(layout,line,source,&plan,styles,width,alignment,&paints)!;
    color_paints(work,paints,y)!;
    TextRuns groups=glyph_groups(styles); color::Linear[FONT_RUN_LIMIT] colors;
    foreach (i,group : groups.entries[:groups.count]) colors[i]=group.color;
    float density=atlas.raster_scale();
    float phase=y-math::floor(y*density)/density;
    foreach (i,row : plan.rows[:plan.count])
    {
        float x=row_alignment_offset(row.width,width,alignment)!-row.origin;
        float row_y=phase+(float)i*source.height;
        backend::ColorLayerInfo[COLOR_LAYER_LIMIT] metadata; uint count;
        backend::ColorResult status=layout.color_layers(x,row_y,line,source.clusters[:source.count],source.visual[:source.count],row.first,row.last,colors[:groups.count],palette,metadata[:COLOR_LAYER_LIMIT-work.count],&count,density);
        if (status==backend::ColorResult.FULL) return TEXT_FULL~;
        if (status!=backend::ColorResult.OK || count>COLOR_LAYER_LIMIT-work.count) return TEXT_FAILED~;
        foreach (info : metadata[:count])
        {
            geometry::Rect bounds=info.bounds;
            if (!info.color.bounded() || !math::is_finite(bounds.x) || !math::is_finite(bounds.y) || !math::is_finite(bounds.width) || !math::is_finite(bounds.height) || bounds.width<1 || bounds.height<1 || bounds.width!=math::floor(bounds.width) || bounds.height!=math::floor(bounds.height) || math::abs(bounds.x)>1000000 || math::abs(bounds.y)>1000000) return TEXT_FAILED~;
            if (bounds.width+2>WIDTH || bounds.height+2>HEIGHT) return TEXT_FULL~;
            uint w=(uint)bounds.width+2; uint h=(uint)bounds.height+2; usz area=(usz)w*h;
            if (area>PARAGRAPH_STAGE_BYTES-work.bytes) return TEXT_FULL~;
            ColorPiece* piece=&work.pieces[work.count++];
            piece.pixels=mem::new_array(char,(sz)area); work.bytes+=area;
            float left=(1-bounds.x)/density; float top=(1-bounds.y)/density;
            piece.layer={.run={.pixel_width=w,.pixel_height=h,.offset_x=left,.offset_y=top+phase-y,.raster_scale=density},.color=info.color};
            if (!layout.raster_color(piece.pixels,w,h,x+left,row_y+top,line,source.clusters[:source.count],source.visual[:source.count],row.first,row.last,colors[:groups.count],palette,info.ordinal,density)) return TEXT_FAILED~;
        }
    }
}
fn ColorRun? prepare_colored_cached(Atlas* self,String value,float size,float width,TextRun[] runs,LineOptions options,bool wrap,TextAlignment alignment,uint max_lines,uint palette,Font empty_font,WindowTextSystem* service=null) @private
{
    valid_paragraph(value,size)!; options=options.canonical()!; empty_font=canonical_font(empty_font)!;
    TextRuns styles=paragraph_styles(value,runs)!;
    (void)row_alignment_offset(0,width,alignment)!;
    if (palette>65535) return INVALID_TEXT~;
    color_atlas_ok(self)!;
    PhysicalLines physical=physical_lines(value,max_lines)!;
    foreach (i,&entry : self.colors.entries[:self.colors.count])
    {
        if (entry.length==value.len && (String)self.strings[entry.offset:entry.length]==value && entry.size==size && entry.width==width && entry.wrap==wrap && entry.alignment==alignment && entry.max_lines==max_lines && entry.palette==palette && same_options(entry.options,options) && same_text_runs(entry.styles,styles) && same_font(entry.empty_font,empty_font))
        {
            if (service) cached_atlas_paragraph_rows(service,value,size,width,empty_font,{},styles,options,wrap,max_lines,true)!;
            return color_handle(self,(uint)i);
        }
    }
    sz offset=paragraph_string(self,value);
    if (self.colors.count==self.colors.entries.len || (offset<0 && value.len>self.strings.len-self.string_count)) return TEXT_FULL~;
    if (!self.colors.anchor && next_color_identity==ulong::max) return COLOR_IDENTITY_EXHAUSTED~;
    ColorWork* work=mem::new(ColorWork); defer { work.dispose(); mem::free(work); }
    work.plan.physical_count=physical.total; work.plan.clamped=physical.clamped;
    foreach (i,part : physical.lines[:physical.count])
    {
        TextRuns local=paragraph_slice_styles(value,styles,part.start,part.length)!;
        Font base=paragraph_font_at(empty_font,{},styles.entries[:styles.count],part.start);
        stage_color_line(self,work,value[part.start:part.length],size,width,local,base,options,wrap,alignment,max_lines,palette,part,(uint)i,true,service)!;
        if (max_lines && work.plan.count==max_lines)
        { work.plan.clamped=work.plan.clamped || i+1<physical.count; break; }
    }
    work.result.width=work.plan.width; work.result.height=work.plan.height;
    uint x=self.x; uint y=self.y; uint shelf=self.shelf_height;
    foreach (&piece : work.pieces[:work.count])
    {
        uint w=piece.layer.run.pixel_width; uint h=piece.layer.run.pixel_height;
        if (x+w>WIDTH) { x=0; y+=shelf; shelf=0; }
        if (y+h>HEIGHT) return TEXT_FULL~;
        piece.layer.run.x=x; piece.layer.run.y=y; piece.layer.run.width=work.plan.width; piece.layer.run.height=work.plan.height;
        work.result.layers[work.result.count++]=piece.layer;
        x+=w; shelf=math::max(shelf,h);
    }
    // Every native owner has closed; all masks/paint/rows/placement are staged.
    foreach (&piece : work.pieces[:work.count])
    {
        Run run=piece.layer.run;
        for (uint row=0;row<run.pixel_height;row++) for (uint col=0;col<run.pixel_width;col++) self.pixels[(run.y+row)*WIDTH+run.x+col]=piece.pixels[row*run.pixel_width+col];
    }
    if (offset<0)
    {
        offset=self.string_count;
        foreach (i,byte : value) self.strings[self.string_count+i]=byte;
        self.string_count+=value.len;
    }
    if (!self.colors.anchor)
    { self.colors.anchor=self; self.colors.identity=next_color_identity++; self.colors.epoch=1; }
    uint index=self.colors.count++;
    ColorCache* entry=&self.colors.entries[index];
    entry.text=work.result; entry.plan=work.plan; entry.styles=styles; entry.options=options; entry.empty_font=empty_font;
    entry.offset=offset; entry.length=value.len; entry.size=size; entry.max_lines=max_lines; entry.palette=palette;
    entry.width=width; entry.alignment=alignment; entry.wrap=wrap;
    self.x=x; self.y=y; self.shelf_height=shelf;
    return color_handle(self,index);
}
fn ParagraphPlan? measure_colored_cached(Atlas* self,String value,float size,float width,TextRun[] runs,LineOptions options,bool wrap,TextAlignment alignment,uint max_lines,uint palette,Font empty_font,WindowTextSystem* service=null) @private
{
    valid_paragraph(value,size)!; options=options.canonical()!; empty_font=canonical_font(empty_font)!;
    TextRuns styles=paragraph_styles(value,runs)!;
    (void)row_alignment_offset(0,width,alignment)!;
    if (palette>65535 || max_lines>WRAP_ROW_LIMIT) return INVALID_TEXT~;
    color_atlas_ok(self)!;
    PhysicalLines physical=physical_lines(value,max_lines)!;
    ColorWork* work=mem::new(ColorWork); defer { work.dispose(); mem::free(work); }
    work.plan.physical_count=physical.total; work.plan.clamped=physical.clamped;
    foreach (i,part : physical.lines[:physical.count])
    {
        TextRuns local=paragraph_slice_styles(value,styles,part.start,part.length)!;
        Font base=paragraph_font_at(empty_font,{},styles.entries[:styles.count],part.start);
        stage_color_line(self,work,value[part.start:part.length],size,width,local,base,options,wrap,alignment,max_lines,palette,part,(uint)i,false,service)!;
        if (max_lines && work.plan.count==max_lines)
        { work.plan.clamped=work.plan.clamped || i+1<physical.count; break; }
    }
    return work.plan;
}
fn ColorRun? Atlas.prepare_colored(&self,String value,float size,float width,TextRun[] runs,LineOptions options={},bool wrap=false,TextAlignment alignment=TextAlignment.START,uint max_lines=0,uint palette=0,Font empty_font={})
    => prepare_colored_cached(self,value,size,width,runs,options,wrap,alignment,max_lines,palette,empty_font);
fn ParagraphPlan? Atlas.measure_colored(&self,String value,float size,float width,TextRun[] runs,LineOptions options={},bool wrap=false,TextAlignment alignment=TextAlignment.START,uint max_lines=0,uint palette=0,Font empty_font={})
    => measure_colored_cached(self,value,size,width,runs,options,wrap,alignment,max_lines,palette,empty_font);

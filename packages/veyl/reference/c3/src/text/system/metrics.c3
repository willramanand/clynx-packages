module text;
import text::backend @public, text::geometry, input, std::math;
fn void? metric_size(float pixels) @private
{ if (!math::is_finite(pixels) || pixels<=0 || pixels>128) return INVALID_TEXT~; }
fn bool valid_glyph(GlyphMeasurements value,uint index) @private
{
    if (value.glyph_index!=index || value.missing!=(index==0) || value.bounds.width<0 || value.bounds.height<0) return false;
    float[6] values={value.advance_x,value.advance_y,value.bounds.x,value.bounds.y,value.bounds.width,value.bounds.height};
    foreach (number : values) if (!math::is_finite(number)) return false;
    return true;
}
fn uint? mapped_glyph(FontEntry* entry,input::Scalar scalar) @private
{
    if (!input::valid_scalar(scalar)) return INVALID_TEXT~;
    foreach (cached : entry.scalars[:entry.scalar_count]) if (cached.scalar==(uint)scalar) return cached.index;
    uint index;
    if (!entry.face.glyph_index((uint)scalar,&index) || index>=entry.glyph_count) return TEXT_FAILED~;
    uint position=entry.scalar_count<FONT_QUERY_CACHE ? entry.scalar_count++ : entry.scalar_next;
    entry.scalars[position]={(uint)scalar,index}; entry.scalar_next=(position+1)%FONT_QUERY_CACHE;
    return index;
}
fn GlyphId? TextSystem.glyph_or_missing(&self,FontId id,input::Scalar scalar)
{ return {id,mapped_glyph(font_entry(self,id)!,scalar)!}; }
fn GlyphId? TextSystem.glyph_for_char(&self,FontId id,input::Scalar scalar)
{
    GlyphId result=self.glyph_or_missing(id,scalar)!;
    if (!result.index) return MISSING_GLYPH~;
    return result;
}
fn GlyphMeasurements? design_glyph(FontEntry* entry,uint index) @private
{
    if (index>=entry.glyph_count) return INVALID_GLYPH_ID~;
    foreach (cached : entry.glyphs[:entry.glyph_cache_count]) if (cached.index==index) return cached.design;
    GlyphMeasurements result;
    if (!entry.face.glyph_metrics(index,&result) || !valid_glyph(result,index)) return TEXT_FAILED~;
    uint position=entry.glyph_cache_count<FONT_QUERY_CACHE ? entry.glyph_cache_count++ : entry.glyph_next;
    entry.glyphs[position]={index,result}; entry.glyph_next=(position+1)%FONT_QUERY_CACHE;
    return result;
}
fn GlyphMeasurements? TextSystem.glyph_metrics(&self,GlyphId glyph,float pixels)
{
    FontEntry* entry=font_entry(self,glyph.font)!; metric_size(pixels)!;
    GlyphMeasurements result=design_glyph(entry,glyph.index)!;
    double factor=(double)pixels/(double)entry.metrics.units_per_em;
    result.advance_x=(float)((double)result.advance_x*factor); result.advance_y=(float)((double)result.advance_y*factor);
    result.bounds={(float)((double)result.bounds.x*factor),(float)((double)result.bounds.y*factor),(float)((double)result.bounds.width*factor),(float)((double)result.bounds.height*factor)};
    if (!valid_glyph(result,glyph.index)) return TEXT_FAILED~;
    return result;
}
fn GlyphMeasurements? TextSystem.character_metrics(&self,FontId id,input::Scalar scalar,float pixels)
{
    metric_size(pixels)!;
    return self.glyph_metrics(self.glyph_or_missing(id,scalar)!,pixels);
}
fn geometry::Rect? TextSystem.typographic_bounds(&self,FontId id,float pixels,input::Scalar scalar)
{
    metric_size(pixels)!;
    return self.glyph_metrics(self.glyph_for_char(id,scalar)!,pixels)!.bounds;
}
fn geometry::Size? TextSystem.advance(&self,FontId id,float pixels,input::Scalar scalar)
{
    metric_size(pixels)!;
    GlyphMeasurements result=self.glyph_metrics(self.glyph_for_char(id,scalar)!,pixels)!;
    return {result.advance_x,result.advance_y};
}
fn FontMeasurements? TextSystem.font_measurements(&self,FontId id,float pixels) => self.font_metrics(id)!.at_size(pixels);
fn uint? TextSystem.units_per_em(&self,FontId id) => self.font_metrics(id)!.units_per_em;
fn geometry::Rect? TextSystem.bounding_box(&self,FontId id,float pixels) => self.font_measurements(id,pixels)!.bounding_box;
fn float? TextSystem.ascent(&self,FontId id,float pixels) => self.font_measurements(id,pixels)!.ascent;
fn float? TextSystem.descent(&self,FontId id,float pixels) => self.font_measurements(id,pixels)!.descent;
fn float? TextSystem.line_gap(&self,FontId id,float pixels) => self.font_measurements(id,pixels)!.line_gap;
fn float? TextSystem.underline_position(&self,FontId id,float pixels) => self.font_measurements(id,pixels)!.underline_position;
fn float? TextSystem.underline_thickness(&self,FontId id,float pixels) => self.font_measurements(id,pixels)!.underline_thickness;
fn float? TextSystem.cap_height(&self,FontId id,float pixels) => self.font_measurements(id,pixels)!.cap_height;
fn float? TextSystem.x_height(&self,FontId id,float pixels) => self.font_measurements(id,pixels)!.x_height;
fn float? TextSystem.baseline_offset(&self,FontId id,float pixels,float height) => self.font_measurements(id,pixels)!.baseline_offset(height);
fn float? TextSystem.underline_y_offset(&self,FontId id,float pixels,float height) => self.font_measurements(id,pixels)!.underline_y_offset(height);
fn float? TextSystem.em_width(&self,FontId id,float pixels) => self.typographic_bounds(id,pixels,(input::Scalar)'m')!.width;
fn float? TextSystem.em_advance(&self,FontId id,float pixels) => self.advance(id,pixels,(input::Scalar)'m')!.width;
fn float? TextSystem.ch_width(&self,FontId id,float pixels) => self.typographic_bounds(id,pixels,(input::Scalar)'0')!.width;
fn float? TextSystem.ch_advance(&self,FontId id,float pixels) => self.advance(id,pixels,(input::Scalar)'0')!.width;
fn float? TextSystem.layout_width(&self,FontId id,float size,input::Scalar scalar,LineOptions options={})
{
    FontEntry* entry=font_entry(self,id)!; options=options.canonical()!;
    if (!input::valid_scalar(scalar)) return INVALID_TEXT~;
    char[4] bytes; String value=input::encode(scalar,bytes[..])!; valid(value,size)!;
    foreach (cached : entry.widths[:entry.width_count])
    { if (cached.scalar==(uint)scalar && cached.size==size && same_options(cached.options,options)) return cached.width; }
    backend::Layout layout; defer layout.close();
    if (!layout.open_font(value,size,entry.font) || !layout.configure(value,options)) return TEXT_FAILED~;
    float result=layout.metrics.trailing_width;
    if (!math::is_finite(result) || result<0) return TEXT_FAILED~;
    uint position=entry.width_count<FONT_QUERY_CACHE ? entry.width_count++ : entry.width_next;
    entry.widths[position]={(uint)scalar,size,options,result}; entry.width_next=(position+1)%FONT_QUERY_CACHE;
    return result;
}

// Selected metric scaling/baseline/underline contracts adapted from Zed GPUI
// text_system.rs at f0d896f2c18a543335eb155f729d36b624695591.
// Copyright Zed Industries; Apache-2.0. See docs/third-party-notices.md.
module text;
import text::geometry, text::backend @public, platform, input, std::math;
struct FontMetrics
{
    uint units_per_em;
    float ascent,descent,line_gap,underline_position,underline_thickness,cap_height,x_height;
    geometry::Rect bounding_box;
}
struct FontMeasurements
{
    float ascent,descent,line_gap,underline_position,underline_thickness,cap_height,x_height;
    geometry::Rect bounding_box;
}
struct GlyphMeasurements { uint glyph_index; float advance_x,advance_y; geometry::Rect bounds; bool missing; }
fn bool valid_metrics(FontMetrics value) @private
{
    if (!value.units_per_em || value.units_per_em>65535 || value.ascent<0 || value.descent>0 || value.underline_thickness<0 || value.cap_height<0 || value.x_height<0 || value.bounding_box.width<0 || value.bounding_box.height<0) return false;
    float[11] values={value.ascent,value.descent,value.line_gap,value.underline_position,value.underline_thickness,value.cap_height,value.x_height,value.bounding_box.x,value.bounding_box.y,value.bounding_box.width,value.bounding_box.height};
    foreach (number : values) if (!math::is_finite(number)) return false;
    return true;
}
fn FontMeasurements? FontMetrics.at_size(self,float pixels)
{
    if (!valid_metrics(self) || !math::is_finite(pixels) || pixels<=0 || pixels>128) return INVALID_TEXT~;
    float factor=pixels/(float)self.units_per_em;
    FontMeasurements result={self.ascent*factor,self.descent*factor,self.line_gap*factor,self.underline_position*factor,self.underline_thickness*factor,self.cap_height*factor,self.x_height*factor,
        {self.bounding_box.x*factor,self.bounding_box.y*factor,self.bounding_box.width*factor,self.bounding_box.height*factor}};
    float[11] values={result.ascent,result.descent,result.line_gap,result.underline_position,result.underline_thickness,result.cap_height,result.x_height,result.bounding_box.x,result.bounding_box.y,result.bounding_box.width,result.bounding_box.height};
    foreach (number : values) if (!math::is_finite(number)) return INVALID_TEXT~;
    return result;
}
fn float? FontMeasurements.baseline_offset(self,float line_height)
{
    if (!math::is_finite(line_height) || line_height<=0 || line_height>16384 || !math::is_finite(self.ascent) || self.ascent<0 || !math::is_finite(self.descent) || self.descent>0) return INVALID_TEXT~;
    float result=(line_height-self.ascent-self.descent)/2+self.ascent;
    if (!math::is_finite(result)) return INVALID_TEXT~;
    return result;
}
fn float? FontMeasurements.underline_y_offset(self,float line_height)
{
    float result=self.baseline_offset(line_height)!+self.descent*0.618f;
    if (!math::is_finite(result)) return INVALID_TEXT~;
    return result;
}
fn FontMetrics? Atlas.font_metrics(&self,Font font={})
{
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
    font=canonical_font(font)!;
    backend::Layout layout; defer layout.close();
    if (!layout.open_font("",1,font)) return TEXT_FAILED~;
    FontMetrics result;
    if (!layout.font_metrics(&result) || !valid_metrics(result)) return TEXT_FAILED~;
    return result;
}
fn GlyphMeasurements? Atlas.character_metrics(&self,input::Scalar scalar,uint pixels,Font font={})
{
    valid("",pixels)!;
    if (!input::valid_scalar(scalar)) return INVALID_TEXT~;
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
    font=canonical_font(font)!;
    backend::Layout layout; defer layout.close();
    if (!layout.open_font("",pixels,font)) return TEXT_FAILED~;
    GlyphMeasurements result;
    if (!layout.character_metrics((uint)scalar,pixels,&result)) return TEXT_FAILED~;
    float[6] values={result.advance_x,result.advance_y,result.bounds.x,result.bounds.y,result.bounds.width,result.bounds.height};
    foreach (number : values) if (!math::is_finite(number)) return TEXT_FAILED~;
    if (result.bounds.width<0 || result.bounds.height<0) return TEXT_FAILED~;
    return result;
}

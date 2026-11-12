// Selected GPUI TextStyle/Styled behavior, Zed Industries, Apache-2.0.
// Source pin and bounded C3 ownership adaptations: values.c3 and README.md.
module ui::typography;
import ui,text,std::math;
fn TextStyle? TextStyle.canonical(self)
{
    if((uint)self.rendering>2)return INVALID_TYPOGRAPHY~;
    if(!self.color.bounded()||!self.size.valid()||!self.line_height.valid()||(uint)self.white_space>1||(uint)self.alignment>2||(self.clamp.present&&self.clamp.lines>text::WRAP_ROW_LIMIT))return INVALID_TYPOGRAPHY~;
    self.font_face=self.font_face.canonical()!;self.paint=self.paint.canonical()!;self.overflow=self.overflow.canonical()!;if(!self.clamp.present)self.clamp={};return self;
}
fn text::Font? TextStyle.font(self)=>self.canonical()!.font_face;
fn float? TextStyle.line_height_in_pixels(self,float rem_size=16)
{
    self=self.canonical()!;float size=self.size.to_pixels(rem_size)!;
    double height=self.line_height.value;
    if(self.line_height.unit==HeightUnit.REMS)height*=rem_size;
    if(self.line_height.unit==HeightUnit.RELATIVE)height*=size;
    if(!math::is_finite(height)||height>1000000)return INVALID_TYPOGRAPHY~;
    return (float)math::round(height);
}
fn ResolvedTextStyle? TextStyle.resolve(self,float rem_size=16)
{
    self=self.canonical()!;float size=self.size.to_pixels(rem_size)!;float height=self.line_height_in_pixels(rem_size)!;
    if(size<=0||size>128||height>1024)return INVALID_TYPOGRAPHY~;
    return {self.font_face,self.color,size,height,self.paint,self.white_space,self.overflow,self.alignment,self.clamp,self.clip,self.rendering};
}
fn text::TextRun? TextStyle.to_run(self,uint length)
{
    self=self.canonical()!;text::Decoration underline=self.paint.underline; text::Decoration strike=self.paint.strikethrough;
    // The existing renderer has positive-thickness decorations. Preserve the
    // authored zero in TextStyle while emitting no physical decoration.
    if(!underline.thickness)underline={};if(!strike.thickness)strike={};
    return {.length=length,.font=self.font_face,.color=self.color,.background=self.paint.background,.underline=underline,.strikethrough=strike,.has_background=self.paint.has_background};
}

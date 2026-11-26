// Selected GPUI TextStyle/Styled behavior, Zed Industries, Apache-2.0.
// Source pin and bounded C3 ownership adaptations: values.c3 and README.md.
module ui::typography;
fn TextStyle overwrite_text(TextStyle base,TextRefinement patch) @private
{
    TextStyle value=patch.values;uint fields=patch.fields;
    if(fields&(1U<<0))base.color=value.color;
    if(fields&(1U<<1))base.font_face=value.font_face;
    if(fields&(1U<<2)){base.font_face.storage=value.font_face.storage;base.font_face.length=value.font_face.length;}
    if(fields&(1U<<3))base.font_face.weight=value.font_face.weight;
    if(fields&(1U<<4))base.font_face.slant=value.font_face.slant;
    if(fields&(1U<<5))base.font_face.features=value.font_face.features;
    if(fields&(1U<<6))base.font_face.fallbacks=value.font_face.fallbacks;
    if(fields&(1U<<7))base.size=value.size;
    if(fields&(1U<<8))base.line_height=value.line_height;
    if(fields&(1U<<9)){base.paint.background=value.paint.background;base.paint.has_background=value.paint.has_background;}
    if(fields&(1U<<10))base.paint.underline=value.paint.underline;
    if(fields&(1U<<11))base.paint.strikethrough=value.paint.strikethrough;
    if(fields&(1U<<12))base.white_space=value.white_space;
    if(fields&(1U<<13))base.overflow=value.overflow;
    if(fields&(1U<<14))base.alignment=value.alignment;
    if(fields&(1U<<15))base.clamp=value.clamp;
    if(fields&(1U<<16))base.clip=value.clip;
    if(fields&(1U<<17))base.rendering=value.rendering;
    return base;
}
fn void? TextRefinement.validate(self)
{if(self.fields&~ALL_TEXT_FIELDS)return INVALID_TYPOGRAPHY~;(void)overwrite_text(text_style(),self).canonical()!;}
fn bool? TextRefinement.has(self,TextField field)
{if(self.fields&~ALL_TEXT_FIELDS||(uint)field>=TEXT_FIELD_COUNT)return INVALID_TYPOGRAPHY~;return (self.fields&(1U<<(uint)field))!=0;}
fn TextRefinement? TextRefinement.unset(self,TextField field)
{if(self.fields&~ALL_TEXT_FIELDS||(uint)field>=TEXT_FIELD_COUNT)return INVALID_TYPOGRAPHY~;self.fields&=~(1U<<(uint)field);return self;}
fn TextRefinement? TextRefinement.merge(self,TextRefinement later)
{
    if((self.fields|later.fields)&~ALL_TEXT_FIELDS)return INVALID_TYPOGRAPHY~;
    TextRefinement result={overwrite_text(self.values,later),self.fields|later.fields};result.validate()!;return result;
}
fn TextRefinement? TextRefinement.inherit(self,TextRefinement parent)
{if((self.fields|parent.fields)&~ALL_TEXT_FIELDS)return INVALID_TYPOGRAPHY~;parent.fields&=~(1U<<(uint)TextField.CLIP);return parent.merge(self);}
fn TextStyle? TextRefinement.resolve(self,TextStyle base=text_style())
{self.validate()!;return overwrite_text(base,self).canonical();}
fn TextStyle? TextStyle.refine(self,TextRefinement patch)=>patch.resolve(self);
fn TextRefinement TextStyle.refinement(self)=>{self,ALL_TEXT_FIELDS};

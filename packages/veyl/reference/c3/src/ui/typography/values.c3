// Selected GPUI TextStyle/TextStyleRefinement/Styled typography contracts:
// style.rs438-580, styled.rs75-149/506-741, geometry.rs Absolute/DefiniteLength,
// f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
// Original copied C3 authoring values. Font selectors borrow checked source and
// fallback authority: copies do not retain. Keep source owners/headers alive.
module ui::typography;
import ui,text,ui::elements @public,std::math;
excuse { INVALID_TYPOGRAPHY }
enum SizeUnit : uint { PIXELS,REMS }
enum HeightUnit : uint { PIXELS,REMS,RELATIVE }
enum WhiteSpace : uint { NORMAL,NOWRAP }
struct TextSize {float value;SizeUnit unit;}
struct LineHeight {float value;HeightUnit unit;}
struct LineClamp {uint lines;bool present;}
struct TextPaint {ui::Color background;text::Decoration underline,strikethrough;bool has_background;}
struct TextStyle
{
    text::Font font_face;ui::Color color;TextSize size;LineHeight line_height;
    TextPaint paint;WhiteSpace white_space;text::TextOverflow overflow;
    ui::elements::TextAlign alignment;LineClamp clamp;
    ui::GlyphTextRenderingMode rendering;
    bool clip; // Styled combinator integration; not an inherited TextStyle property.
}
struct ResolvedTextStyle
{
    text::Font font_face;ui::Color color;float size,height;TextPaint paint;
    WhiteSpace white_space;text::TextOverflow overflow;ui::elements::TextAlign alignment;LineClamp clamp;bool clip;
    ui::GlyphTextRenderingMode rendering;
}
enum TextField : uint { COLOR,FONT,FAMILY,WEIGHT,SLANT,FEATURES,FALLBACKS,SIZE,HEIGHT,BACKGROUND,UNDERLINE,STRIKETHROUGH,WHITE_SPACE,OVERFLOW,ALIGN,CLAMP,CLIP,RENDERING }
const TEXT_FIELD_COUNT=18;
const ALL_TEXT_FIELDS=(1U<<TEXT_FIELD_COUNT)-1;
struct TextRefinement {TextStyle values;uint fields;}
fn TextStyle text_style()=>{.color={0,0,0,1},.size={1,SizeUnit.REMS},.line_height={1.618034f,HeightUnit.RELATIVE}};
fn TextRefinement text_refinement()=>{};
fn TextSize pixels(float value)=>{value,SizeUnit.PIXELS};
fn TextSize rems(float value)=>{value,SizeUnit.REMS};
fn LineHeight line_pixels(float value)=>{value,HeightUnit.PIXELS};
fn LineHeight line_rems(float value)=>{value,HeightUnit.REMS};
fn LineHeight relative(float value)=>{value,HeightUnit.RELATIVE};
fn bool TextSize.valid(self)=> (uint)self.unit<=1 && math::is_finite(self.value)&&self.value>=0&&self.value<=1000000;
fn bool LineHeight.valid(self)=> (uint)self.unit<=2 && math::is_finite(self.value)&&self.value>=0&&self.value<=1000000;
fn float? TextSize.to_pixels(self,float rem_size)
{
    if(!self.valid()||!math::is_finite(rem_size)||rem_size<=0||rem_size>1000000)return INVALID_TYPOGRAPHY~;
    double result=self.unit==SizeUnit.PIXELS?(double)self.value:(double)self.value*rem_size;
    if(!math::is_finite(result)||result>1000000)return INVALID_TYPOGRAPHY~;return (float)result;
}
fn bool paint_decoration_valid(text::Decoration value,bool strike) @private
{return !value.enabled || (math::is_finite(value.thickness)&&value.thickness>=0&&value.thickness<=128&&(!value.colored||value.color.bounded())&&(!strike||!value.wavy));}
fn bool TextPaint.valid(self)=> (!self.has_background||self.background.bounded())&&paint_decoration_valid(self.underline,false)&&paint_decoration_valid(self.strikethrough,true);
fn TextPaint? TextPaint.canonical(self)
{
    if(!self.valid())return INVALID_TYPOGRAPHY~;
    if(!self.has_background)self.background={};
    if(!self.underline.enabled){self.underline={};}else if(!self.underline.colored){self.underline.color={};}
    if(!self.strikethrough.enabled){self.strikethrough={};}else if(!self.strikethrough.colored){self.strikethrough.color={};}return self;
}
fn bool TextPaint.visible(self)=> self.has_background || (self.underline.enabled&&self.underline.thickness>0) || (self.strikethrough.enabled&&self.strikethrough.thickness>0);


// Highlight supports only the source font/color/background/decoration subset.
// Fade is optional and source-clamped, not a generic subtree opacity value.
struct HighlightStyle {TextRefinement refinement;float fade_out;bool has_fade_out;}
fn HighlightStyle highlight_style(TextRefinement refinement={},float fade_out=0,bool has_fade_out=false)=>{refinement,fade_out,has_fade_out};

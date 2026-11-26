// Selected GPUI TextStyle/Styled behavior, Zed Industries, Apache-2.0.
// Source pin and bounded C3 ownership adaptations: values.c3 and README.md.
// Scalar application is immediate: later Element/font/Style calls retain their
// existing precedence. Only optional paint borrows caller storage until checked
// Frame or owned-description admission, where it is copied into existing runs.
module ui::elements;
import ui::typography @public,text;
alias typo=module ui::typography;
fn Element? Element.typography(self,typo::TextStyle* style,float rem_size=16)
{
    if(!style || !self.shaped || self.editable)return typo::INVALID_TYPOGRAPHY~;
    typo::ResolvedTextStyle resolved=style.resolve(rem_size)!;
    // Zero is already the native-default sentinel in LineOptions and an absent
    // clamp sentinel in Element. Do not silently substitute those meanings.
    if(!resolved.height || (resolved.clamp.present&&!resolved.clamp.lines))return typo::INVALID_TYPOGRAPHY~;
    Element result=self;
    result.font_face=resolved.font_face;result.foreground=resolved.color;result.font_size=resolved.size;result.text_options.height=resolved.height;
    result.wrap_text=resolved.white_space==typo::WhiteSpace.NORMAL;result.text_alignment=resolved.alignment;result.overflow=resolved.overflow;
    result.max_text_lines=resolved.clamp.present?resolved.clamp.lines:0;
    result.text_rendering_mode=resolved.rendering;result.has_text_rendering_mode=true;
    result.clips=result.clips||resolved.clip;
    result.typography_paint=resolved.paint.visible()?&style.paint:null;
    if(!valid_element(result))return INVALID_ELEMENT~;return result;
}
fn bool valid_typography_paint(typo::TextPaint* paint,bool shaped,bool editable) @private
{return !paint || (shaped&&paint.valid()&&(!editable||!paint.visible()));}

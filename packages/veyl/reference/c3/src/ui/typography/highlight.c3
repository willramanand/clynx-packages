// GPUI style.rs::TextStyle::highlight and color.rs::Hsla/Rgba blend/fade,
// Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Public C3 colors are linear; source blending occurs in encoded RGB space.
module ui::typography;
import ui,render::color,std::math;
const HIGHLIGHT_FIELDS=(1U<<0)|(1U<<3)|(1U<<4)|(1U<<9)|(1U<<10)|(1U<<11);
fn HighlightStyle? HighlightStyle.canonical(self)
{
    if(self.refinement.fields&~HIGHLIGHT_FIELDS || (self.has_fade_out&&!math::is_finite(self.fade_out)))return INVALID_TYPOGRAPHY~;
    self.refinement.validate()!;if(!self.has_fade_out)self.fade_out=0;return self;
}
fn ui::Color highlight_blend(ui::Color base,ui::Color overlay) @private
{
    if(overlay.a>=1)return overlay;if(overlay.a<=0)return base;
    float alpha=overlay.a;float retained=1-alpha;
    return {
      color::decode_channel(color::encode_channel(base.r)*retained+color::encode_channel(overlay.r)*alpha),
      color::decode_channel(color::encode_channel(base.g)*retained+color::encode_channel(overlay.g)*alpha),
      color::decode_channel(color::encode_channel(base.b)*retained+color::encode_channel(overlay.b)*alpha),base.a};
}
fn TextStyle? TextStyle.highlight(self,HighlightStyle highlight)
{
    self=self.canonical()!;highlight=highlight.canonical()!;
    TextRefinement patch=highlight.refinement;
    if(patch.fields&(1U<<(uint)TextField.COLOR))patch.values.color=highlight_blend(self.color,patch.values.color);
    self=self.refine(patch)!;
    if(highlight.has_fade_out)self.color.a*=1-math::clamp(highlight.fade_out,0.0f,1.0f);
    return self.canonical();
}

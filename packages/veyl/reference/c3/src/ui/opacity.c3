// Multiplicative draw opacity follows pinned GPUI window.rs element_opacity.
// Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Per-primitive alpha, not an isolated offscreen compositing layer.
module ui;
import std::math;
excuse { INVALID_OPACITY }
fn bool valid_opacity(float opacity) @private => math::is_finite(opacity) && opacity>=0 && opacity<=1;
fn void fade_quads(Scene* scene,sz first,float opacity) @private
{
    if(opacity==1)return;
    for(sz i=first;i<scene.count;i++)
    {
        scene.quads[i].a*=opacity;
        // color1_a is geometry in inset-shadow mode; only gradients store alpha.
        if(scene.quads[i].paint_mode && scene.quads[i].image_mode!=7 && scene.quads[i].image_mode!=8)scene.quads[i].color1_a*=opacity;
    }
}
macro void? Scene.@opacity(&self,float opacity; @body())
{
    if(!valid_opacity(opacity))return INVALID_OPACITY~;
    sz first=self.count;
    defer fade_quads(self,first,opacity);
    @body();
}

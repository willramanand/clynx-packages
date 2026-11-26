// Logical Tree primitives become device pixels once, after successful paint.
// UVs retain physical Atlas texels. Explicit physical GlyphScene packets are
// excluded, including their backgrounds and decorations.
module ui;
import std::math;
fn Rect scene_device_clip(Scene* self) @private
{
    float scale=self.logical_scale ? self.logical_scale : 1;
    return {self.clip_bounds.x*scale,self.clip_bounds.y*scale,self.clip_bounds.width*scale,self.clip_bounds.height*scale};
}
fn void? Scene.scale_output(&self,float scale)
{
    if (!math::is_finite(scale) || scale<=0 || scale>8) return INVALID_RECT~;
    if (self.count<0 || self.count>self.quads.len) return SCENE_FULL~;
    // Preflight before mutation, preserving frame publication atomicity.
    foreach (i,q : self.quads[:self.count])
    {
        if (self.device_quads[i]) continue;
        if (!math::is_finite(q.x*scale) || !math::is_finite(q.y*scale) || !math::is_finite(q.width*scale) || !math::is_finite(q.height*scale)) return INVALID_RECT~;
        if(q.paint_mode==3 || q.paint_mode==5)
        {
            float[10] geometry={q.shape_x,q.shape_y,q.shape_width,q.shape_height,q.radius,q.stroke,q.corner_tl,q.corner_tr,q.corner_br,q.corner_bl};
            foreach(value:geometry)if(!math::is_finite(value*scale) || math::abs(value*scale)>float::max/16)return INVALID_RECT~;
        }
    }
    foreach (i,&q : self.quads[:self.count])
    {
        if (self.device_quads[i]) continue;
        q.x*=scale; q.y*=scale; q.width*=scale; q.height*=scale;
        q.shape_x*=scale; q.shape_y*=scale; q.shape_width*=scale; q.shape_height*=scale;
        q.radius*=scale;
        // Border stroke is an enum-like dashed marker; triangle stroke is Y3.
        if (q.image_mode!=5) q.stroke*=scale;
        q.corner_tl*=scale; q.corner_tr*=scale; q.corner_br*=scale; q.corner_bl*=scale;
        if (q.image_mode==5 || q.image_mode==4)
        { q.u*=scale; q.v*=scale; q.uw*=scale; q.vh*=scale; }
        if (q.image_mode==4)
        { q.color1_r*=scale; q.color1_g*=scale; q.color1_b*=scale; q.color1_a*=scale; q.gradient_x*=scale; }
        self.device_quads[i]=true;
    }
    foreach (&element : self.elements[:self.element_count])
    { element.bounds.x*=scale; element.bounds.y*=scale; element.bounds.width*=scale; element.bounds.height*=scale; }
}

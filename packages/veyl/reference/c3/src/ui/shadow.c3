// Selected BoxShadow placement and Gaussian mask adapted from pinned GPUI
// style.rs/window.rs and Windows shaders.hlsl. Zed Industries, Apache-2.0.
module ui;
import gpu, render::color, std::math;
struct BoxShadow { Color color; float offset_x,offset_y,blur_radius,spread_radius; bool inset; }
const SHADOW_CAPACITY=1024;
fn bool BoxShadow.valid(self)
    => self.color.bounded() && math::is_finite(self.offset_x) && math::is_finite(self.offset_y) && math::abs(self.offset_x)<=1000000 && math::abs(self.offset_y)<=1000000 && math::is_finite(self.blur_radius) && self.blur_radius>=0 && self.blur_radius<=256 && math::is_finite(self.spread_radius) && math::abs(self.spread_radius)<=1000000;
fn BoxShadow? box_shadow(float x,float y,Color color,float blur=0,float spread=0,bool inset=false)
{
    BoxShadow value={color,x,y,blur,spread,inset};
    if (!value.valid()) return INVALID_RECT~;
    return value;
}
fn bool valid_shadows(BoxShadow[] styles)
{
    if (styles.len>SHADOW_CAPACITY) return false;
    foreach (value : styles) if (!value.valid()) return false;
    return true;
}
struct ShadowGeometry @private { Rect shape,draw,element; float radius,element_radius,sigma; bool inset; Corners radii,element_radii; }
fn bool bounded_shadow_rect(Rect r) @private
    => r.valid() && math::abs(r.x)<=1000000 && math::abs(r.y)<=1000000 && r.width<=1000000 && r.height<=1000000 && math::abs(r.x+r.width)<=1000000 && math::abs(r.y+r.height)<=1000000;
fn ShadowGeometry? shadow_geometry(BoxShadow shadow,Rect original,float radius) @private
{
    if (!shadow.valid() || !bounded_shadow_rect(original) || !math::is_finite(radius) || radius<0) return INVALID_RECT~;
    float element_radius=math::min(radius,math::min(original.width,original.height)/2);
    double spread=shadow.inset ? -(double)shadow.spread_radius : shadow.spread_radius;
    Rect shape={(float)((double)original.x+shadow.offset_x-spread),(float)((double)original.y+shadow.offset_y-spread),
        (float)math::max((double)original.width+2*spread,0.0),(float)math::max((double)original.height+2*spread,0.0)};
    if (!bounded_shadow_rect(shape)) return INVALID_RECT~;
    float shape_radius=shadow.inset ? math::max(element_radius-shadow.spread_radius,0.0f) : element_radius;
    shape_radius=math::min(shape_radius,math::min(shape.width,shape.height)/2);
    float margin=3*shadow.blur_radius;
    Rect draw=original;
    if (!shadow.inset) draw={shape.x-margin,shape.y-margin,shape.width+2*margin,shape.height+2*margin};
    if (!draw.valid()) return INVALID_RECT~;
    if (!shadow.inset && (!shape.width || !shape.height)) draw.width=0;
    if (!original.width || !original.height) draw.width=0;
    return {shape,draw,original,shape_radius,element_radius,shadow.blur_radius,shadow.inset,uniform_corners(shape_radius),uniform_corners(element_radius)};
}
fn float rounded_coverage(Rect shape,float radius,float x,float y) @private
{
    if (!shape.width || !shape.height) return 0;
    float qx=math::abs(x-shape.x-shape.width/2)-shape.width/2+radius;
    float qy=math::abs(y-shape.y-shape.height/2)-shape.height/2+radius;
    float a=math::max(qx,0.0f); float b=math::max(qy,0.0f);
    float distance=math::sqrt(a*a+b*b)+math::min(math::max(qx,qy),0.0f)-radius;
    return math::clamp(0.5f-distance,0.0f,1.0f);
}
fn float shadow_erf(float value) @private
{
    float a=math::abs(value);
    float polynomial=1+(0.278393f+(0.230389f+0.078108f*(a*a))*a)*a;
    polynomial*=polynomial;
    float result=1-1/(polynomial*polynomial);
    return value<0 ? -result : result;
}
fn float shadow_mask(ShadowGeometry geometry,float x,float y) @private
{
    float alpha=0;
    float radius=geometry.radii.pick(x-geometry.shape.x-geometry.shape.width/2,y-geometry.shape.y-geometry.shape.height/2);
    if (geometry.shape.width>0 && geometry.shape.height>0)
    {
        if (!geometry.sigma) { alpha=rounded_coverage(geometry.shape,radius,x,y); }
        else
        {
            float px=x-geometry.shape.x-geometry.shape.width/2;
            float py=y-geometry.shape.y-geometry.shape.height/2;
            float low=math::max((py-geometry.shape.height/2)/geometry.sigma,-3.0f);
            float high=math::min((py+geometry.shape.height/2)/geometry.sigma,3.0f);
            if (high>low)
            {
                float step=(high-low)/4;
                for (uint i=0;i<4;i++)
                {
                    float u=low+((float)i+0.5f)*step;
                    float local_y=py-u*geometry.sigma;
                    float delta=math::min(geometry.shape.height/2-radius-math::abs(local_y),0.0f);
                    float curved=geometry.shape.width/2-radius+math::sqrt(math::max(radius*radius-delta*delta,0.0f));
                    float integral=0.5f*(shadow_erf((px+curved)*0.70710678118f/geometry.sigma)-shadow_erf((px-curved)*0.70710678118f/geometry.sigma));
                    alpha+=integral*math::exp(-0.5f*u*u)*0.3989422804f*step;
                }
            }
        }
    }
    alpha=math::clamp(alpha,0.0f,1.0f);
    if (geometry.inset) alpha=(1-alpha)*rounded_coverage(geometry.element,geometry.element_radii.pick(x-geometry.element.x-geometry.element.width/2,y-geometry.element.y-geometry.element.height/2),x,y);
    return alpha;
}
// CPU coverage reference, excluding the shadow color's alpha and rectangular clip.
fn float? BoxShadow.coverage(self,Rect original,float radius,float x,float y)
{
    ShadowGeometry geometry=shadow_geometry(self,original,radius)!;
    if (!math::is_finite(x) || !math::is_finite(y) || math::abs(x)>1000000 || math::abs(y)>1000000) return INVALID_RECT~;
    return shadow_mask(geometry,x,y);
}
fn void? Scene.shadow(&self,Rect original,BoxShadow shadow,float radius=0)
{
    ShadowGeometry geometry=shadow_geometry(shadow,original,radius)!;
    Rect draw=self.clipping ? geometry.draw.intersection(self.clip_bounds)! : geometry.draw;
    if (!draw.width || !draw.height || !shadow.color.a) return;
    if (self.count == self.quads.len) return SCENE_FULL~;
    gpu::Quad quad={.x=draw.x,.y=draw.y,.width=draw.width,.height=draw.height,
        .r=shadow.color.r,.g=shadow.color.g,.b=shadow.color.b,.a=shadow.color.a,
        .shape_x=geometry.shape.x,.shape_y=geometry.shape.y,.shape_width=geometry.shape.width,.shape_height=geometry.shape.height,
        .radius=geometry.radius,.stroke=geometry.sigma,.image_mode=shadow.inset ? 4 : 3};
    if (shadow.inset)
    {
        quad.color1_r=original.x; quad.color1_g=original.y; quad.color1_b=original.width; quad.color1_a=original.height;
        quad.gradient_x=geometry.element_radius;
    }
    self.quads[self.count++]=quad;
}
fn ShadowGeometry? shadow_corner_geometry(BoxShadow shadow,Rect original,Corners radii) @private
{
    radii=radii.clamped(original)!;
    ShadowGeometry geometry=shadow_geometry(shadow,original,0)!;
    geometry.element_radii=radii;
    if (shadow.inset)
    {
        radii={math::max(radii.top_left-shadow.spread_radius,0.0f),math::max(radii.top_right-shadow.spread_radius,0.0f),math::max(radii.bottom_right-shadow.spread_radius,0.0f),math::max(radii.bottom_left-shadow.spread_radius,0.0f)};
    }
    geometry.radii=radii.clamped(geometry.shape)!;
    return geometry;
}
fn float? BoxShadow.coverage_corners(self,Rect original,Corners radii,float x,float y)
{
    ShadowGeometry geometry=shadow_corner_geometry(self,original,radii)!;
    if (!math::is_finite(x) || !math::is_finite(y) || math::abs(x)>1000000 || math::abs(y)>1000000) return INVALID_RECT~;
    return shadow_mask(geometry,x,y);
}
fn void? Scene.shadow_corners(&self,Rect original,BoxShadow shadow,Corners radii)
{
    ShadowGeometry geometry=shadow_corner_geometry(shadow,original,radii)!;
    sz prior=self.count;
    self.shadow(original,shadow)!;
    if (self.count>prior)
    {
        gpu::Quad* quad=&self.quads[prior];
        pack_corners(quad,geometry.radii);
        if (shadow.inset)
        {
            quad.gradient_x=0;
            quad.u=geometry.element_radii.top_left; quad.v=geometry.element_radii.top_right;
            quad.uw=geometry.element_radii.bottom_right; quad.vh=geometry.element_radii.bottom_left;
        }
    }
}

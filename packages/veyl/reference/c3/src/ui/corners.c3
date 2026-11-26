// Selected GPUI Corners clamp and solid border SDF rules, pinned in port-map.md.
// Copyright Zed Industries, Apache-2.0. Original copied C3 value/packet boundary.
module ui;
import gpu @public, image, std::math;
struct Corners { float top_left,top_right,bottom_right,bottom_left; }
struct BorderWidths { float top,right,bottom,left; }
fn Corners corners(float top_left,float top_right,float bottom_right,float bottom_left)
    => {top_left,top_right,bottom_right,bottom_left};
fn Corners uniform_corners(float radius) => {radius,radius,radius,radius};
fn BorderWidths border_widths(float top,float right,float bottom,float left) => {top,right,bottom,left};
fn bool Corners.valid(self)
    => math::is_finite(self.top_left) && math::is_finite(self.top_right) && math::is_finite(self.bottom_right) && math::is_finite(self.bottom_left) && self.top_left>=0 && self.top_right>=0 && self.bottom_right>=0 && self.bottom_left>=0;
fn bool Corners.nonzero(self) => self.top_left || self.top_right || self.bottom_right || self.bottom_left;
fn Corners? Corners.clamped(self,Rect bounds)
{
    if (!self.valid() || !bounds.valid()) return INVALID_RECT~;
    float half=math::min(bounds.width,bounds.height)/2;
    return {math::min(self.top_left,half),math::min(self.top_right,half),math::min(self.bottom_right,half),math::min(self.bottom_left,half)};
}
fn float Corners.pick(self,float x,float y)
    => x<0 ? (y<0 ? self.top_left : self.bottom_left) : (y<0 ? self.top_right : self.bottom_right);
fn bool BorderWidths.valid(self)
    => math::is_finite(self.top) && math::is_finite(self.right) && math::is_finite(self.bottom) && math::is_finite(self.left) && self.top>=0 && self.right>=0 && self.bottom>=0 && self.left>=0 && self.top<=1000000 && self.right<=1000000 && self.bottom<=1000000 && self.left<=1000000;
fn bool BorderWidths.nonzero(self) => self.top || self.right || self.bottom || self.left;
fn float shape_distance(float x,float y,float radius) @private
{
    float ax=math::max(x,0.0f); float ay=math::max(y,0.0f);
    return math::sqrt(ax*ax+ay*ay)+math::min(math::max(x,y),0.0f)-radius;
}
fn float? Corners.coverage(self,Rect original,float x,float y)
{
    self=self.clamped(original)!;
    if (!math::is_finite(x) || !math::is_finite(y) || !bounded_shadow_rect(original) || math::abs(x)>1000000 || math::abs(y)>1000000) return INVALID_RECT~;
    if (!original.width || !original.height) return 0;
    float px=x-original.x-original.width/2; float py=y-original.y-original.height/2;
    float radius=self.pick(px,py);
    return math::clamp(0.5f-shape_distance(math::abs(px)-original.width/2+radius,math::abs(py)-original.height/2+radius,radius),0.0f,1.0f);
}
fn float? BorderWidths.coverage(self,Rect original,Corners radii,float x,float y,BorderStyle style=BorderStyle.SOLID)
{
    radii=radii.clamped(original)!;
    if (!self.valid() || !style.valid() || !bounded_shadow_rect(original) || !math::is_finite(x) || !math::is_finite(y) || math::abs(x)>1000000 || math::abs(y)>1000000) return INVALID_RECT~;
    if (style == BorderStyle.DASHED && !gpu::dash_range(original.width,original.height,self.top,self.right,self.bottom,self.left)) return INVALID_RECT~;
    if (!original.width || !original.height || !self.nonzero()) return 0;
    float px=x-original.x-original.width/2; float py=y-original.y-original.height/2;
    float radius=radii.pick(px,py);
    float bx=px<0 ? self.left : self.right; float by=py<0 ? self.top : self.bottom;
    if (!bx) bx=-0.5f; if (!by) by=-0.5f;
    float cx=math::abs(px)-original.width/2+radius; float cy=math::abs(py)-original.height/2+radius;
    float sx=cx-radius+bx; float sy=cy-radius+by;
    float outer=shape_distance(cx,cy,radius); float inner;
    if (cx<=0 || cy<=0) { inner=-math::max(sx,sy); }
    else if (sx>0 || sy>0) { inner=-1; }
    else if (bx == by) { inner=-(outer+bx); }
    else
    {
        float rx=math::max(radius-bx,0.0f); float ry=math::max(radius-by,0.0f);
        if (!rx || !ry) { inner=-1; }
        else { inner=(1-math::sqrt((cx/rx)*(cx/rx)+(cy/ry)*(cy/ry)))*(rx+ry)/2; }
    }
    float coverage=math::clamp(0.5f-inner,0.0f,1.0f)*math::clamp(0.5f-outer,0.0f,1.0f);
    if (style == BorderStyle.DASHED && coverage>0) coverage*=dashed_coverage(self,original,radii,x,y);
    return coverage;
}
fn void pack_corners(gpu::Quad* quad,Corners radii) @private
{ quad.corner_tl=radii.top_left; quad.corner_tr=radii.top_right; quad.corner_br=radii.bottom_right; quad.corner_bl=radii.bottom_left; }
fn void? Scene.rounded_corners(&self,Rect original,Color color,Corners radii)
{
    radii=radii.clamped(original)!;
    sz prior=self.count;
    self.rounded(original,color,0)!;
    if (self.count>prior) pack_corners(&self.quads[prior],radii);
}
fn void? Scene.border(&self,Rect original,Color color,BorderWidths widths,Corners radii={},BorderStyle style=BorderStyle.SOLID)
{
    radii=radii.clamped(original)!;
    if (!widths.valid() || !style.valid()) return INVALID_RECT~;
    if (style == BorderStyle.DASHED && !gpu::dash_range(original.width,original.height,widths.top,widths.right,widths.bottom,widths.left)) return INVALID_RECT~;
    Rect draw=self.clipping ? original.intersection(self.clip_bounds)! : original;
    if (!draw.width || !draw.height || !widths.nonzero()) return;
    if (self.count == self.quads.len) return SCENE_FULL~;
    gpu::Quad quad={.x=draw.x,.y=draw.y,.width=draw.width,.height=draw.height,.r=color.r,.g=color.g,.b=color.b,.a=color.a,
        .shape_x=original.x,.shape_y=original.y,.shape_width=original.width,.shape_height=original.height,.image_mode=5,
        .u=widths.top,.v=widths.right,.uw=widths.bottom,.vh=widths.left,.stroke=style == BorderStyle.DASHED ? 1 : 0};
    pack_corners(&quad,radii); self.quads[self.count++]=quad;
}
fn void? Scene.gradient_corners(&self,Rect original,LinearGradient gradient,Corners radii)
{
    radii=radii.clamped(original)!;
    sz prior=self.count; self.gradient(original,gradient)!;
    if (self.count>prior) pack_corners(&self.quads[prior],radii);
}
fn void? Scene.sprite_run_masked(&self,image::Run run,Rect image_bounds,Rect mask,Corners radii,Color tint={1,1,1,1},bool grayscale=false)
{
    radii=radii.clamped(mask)!;
    sz prior=self.count;
    self.@clip(mask) { self.sprite_run(run,image_bounds,tint,{1,0,0,1,0,0},grayscale)!; }!;
    if (self.count>prior)
    {
        gpu::Quad* quad=&self.quads[prior];
        quad.shape_x=mask.x; quad.shape_y=mask.y; quad.shape_width=mask.width; quad.shape_height=mask.height;
        pack_corners(quad,radii);
    }
}

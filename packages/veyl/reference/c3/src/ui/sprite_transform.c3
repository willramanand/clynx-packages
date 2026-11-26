// Selected GPUI scene.rs TransformationMatrix and Windows sprite vertices.
// Zed Industries, f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Plain C3 values; copying a transform has no ownership effect. Coordinates
// are logical for image sprites and device pixels for physical glyph sprites.
module ui;
import gpu,std::math;
struct SpritePoint { float x,y; }
struct SpriteTransform { float m11,m12,m21,m22,dx,dy; }
fn SpriteTransform sprite_identity() => {1,0,0,1,0,0};
fn bool SpriteTransform.valid(self) => math::is_finite(self.m11) && math::is_finite(self.m12) &&
    math::is_finite(self.m21) && math::is_finite(self.m22) && math::is_finite(self.dx) && math::is_finite(self.dy);
fn bool SpriteTransform.is_identity(self) => self.m11==1 && !self.m12 && !self.m21 && self.m22==1 && !self.dx && !self.dy;
// First other, then self, matching the pinned matrix composition contract.
fn SpriteTransform SpriteTransform.compose(self,SpriteTransform other) => {
    self.m11*other.m11+self.m12*other.m21,self.m11*other.m12+self.m12*other.m22,
    self.m21*other.m11+self.m22*other.m21,self.m21*other.m12+self.m22*other.m22,
    self.dx+self.m11*other.dx+self.m12*other.dy,self.dy+self.m21*other.dx+self.m22*other.dy};
fn SpriteTransform SpriteTransform.translate(self,float x,float y) => self.compose({1,0,0,1,x,y});
fn SpriteTransform SpriteTransform.scale(self,float x,float y) => self.compose({x,0,0,y,0,0});
// Positive radians rotate clockwise in the y-down client coordinate system.
fn SpriteTransform SpriteTransform.rotate(self,float radians)
{float c=math::cos(radians);float s=math::sin(radians);return self.compose({c,-s,s,c,0,0});}
fn SpritePoint SpriteTransform.apply(self,SpritePoint point) =>
    {self.m11*point.x+self.m12*point.y+self.dx,self.m21*point.x+self.m22*point.y+self.dy};
fn SpritePoint? transformed_sprite_point(SpriteTransform matrix,double x,double y) @private
{
    double px=matrix.m11*x+matrix.m12*y+matrix.dx;
    double py=matrix.m21*x+matrix.m22*y+matrix.dy;
    if(!math::is_finite(px) || !math::is_finite(py) || math::abs(px)>(double)float::max/16 || math::abs(py)>(double)float::max/16)return INVALID_RECT~;
    return {(float)px,(float)py};
}
// Preserve the actual parallelogram for hardware top-left edge coverage,
// including reflection/shear. rect is only an admission/clip bounding box.
// Spare shape/style fields store origin, X edge, Y edge; corners store the
// unchanged axis-aligned world clip. Quad stays132 bytes/eight attributes.
fn bool? transform_sprite_quad(gpu::Quad* quad,Rect original,SpriteTransform matrix,Rect clip,bool clipping) @private
{
    if(!matrix.valid() || !original.valid() || (clipping && !clip.valid()))return INVALID_RECT~;
    SpritePoint a=transformed_sprite_point(matrix,original.x,original.y)!;
    SpritePoint b=transformed_sprite_point(matrix,(double)original.x+original.width,original.y)!;
    SpritePoint c=transformed_sprite_point(matrix,original.x,(double)original.y+original.height)!;
    SpritePoint d=transformed_sprite_point(matrix,(double)original.x+original.width,(double)original.y+original.height)!;
    double determinant=(double)matrix.m11*matrix.m22-(double)matrix.m12*matrix.m21;
    if(!original.width || !original.height || !determinant)return false;
    float left=math::min(math::min(a.x,b.x),math::min(c.x,d.x));
    float top=math::min(math::min(a.y,b.y),math::min(c.y,d.y));
    float right=math::max(math::max(a.x,b.x),math::max(c.x,d.x));
    float bottom=math::max(math::max(a.y,b.y),math::max(c.y,d.y));
    Rect bounds={left,top,right-left,bottom-top};
    if(clipping)bounds=bounds.intersection(clip)!;
    if(!bounds.width || !bounds.height)return false;
    quad.x=bounds.x;quad.y=bounds.y;quad.width=bounds.width;quad.height=bounds.height;
    quad.shape_x=a.x;quad.shape_y=a.y;quad.shape_width=b.x-a.x;quad.shape_height=b.y-a.y;
    quad.radius=c.x-a.x;quad.stroke=c.y-a.y;quad.paint_mode=3;
    double area=(double)quad.shape_width*quad.stroke-(double)quad.shape_height*quad.radius;
    if(!area)return false;
    float[6] geometry={quad.shape_x,quad.shape_y,quad.shape_width,quad.shape_height,quad.radius,quad.stroke};
    foreach(value:geometry)if(!math::is_finite(value) || math::abs(value)>float::max/16)return INVALID_RECT~;
    quad.corner_tl=bounds.x;quad.corner_tr=bounds.y;quad.corner_br=bounds.x+bounds.width;quad.corner_bl=bounds.y+bounds.height;
    return true;
}

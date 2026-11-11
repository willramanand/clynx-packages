// Two-stop values/aspect-angle mapping adapted from GPUI color.rs and Windows
// shaders.hlsl, pinned in docs/port-map.md. Copyright Zed Industries, Apache-2.0.
// Color conversion uses this renderer's exact sRGB transfer, linear output.
module ui;
import render::color, gpu, std::math;
enum GradientSpace : uint { SRGB, OKLAB }
struct ColorStop { Color color; float percentage; }
struct LinearGradient { float angle; ColorStop from,to; GradientSpace space; }
fn ColorStop color_stop(Color color,float percentage) => {color,percentage};
fn bool gradient_color_valid(Color c) @private
    => math::is_finite(c.r) && math::is_finite(c.g) && math::is_finite(c.b) && math::is_finite(c.a) && c.r>=0 && c.r<=1 && c.g>=0 && c.g<=1 && c.b>=0 && c.b<=1 && c.a>=0 && c.a<=1;
fn bool LinearGradient.valid(self)
    => math::is_finite(self.angle) && self.angle>=0 && self.angle<=360 && self.space>=GradientSpace.SRGB && self.space<=GradientSpace.OKLAB && gradient_color_valid(self.from.color) && gradient_color_valid(self.to.color) && math::is_finite(self.from.percentage) && math::is_finite(self.to.percentage) && self.from.percentage>=0 && self.to.percentage<=1 && self.from.percentage<=self.to.percentage;
fn LinearGradient? linear_gradient(float angle,ColorStop from,ColorStop to,GradientSpace space=GradientSpace.SRGB)
{
    LinearGradient value={angle,from,to,space};
    if (!value.valid()) return INVALID_RECT~;
    if (value.angle == 360) value.angle=0;
    return value;
}
fn Color prepared_color(Color c,GradientSpace space) @private
{
    if (space == GradientSpace.SRGB) return {color::encode_channel(c.r),color::encode_channel(c.g),color::encode_channel(c.b),c.a};
    float l=math::pow(0.4122214708f*c.r+0.5363325363f*c.g+0.0514459929f*c.b,1.0f/3.0f);
    float m=math::pow(0.2119034982f*c.r+0.6806995451f*c.g+0.1073969566f*c.b,1.0f/3.0f);
    float s=math::pow(0.0883024619f*c.r+0.2817188376f*c.g+0.6299787005f*c.b,1.0f/3.0f);
    return {0.2104542553f*l+0.7936177850f*m-0.0040720468f*s,1.9779984951f*l-2.4285922050f*m+0.4505937099f*s,0.0259040371f*l+0.7827717662f*m-0.8086757660f*s,c.a};
}
fn Color unprepared_color(Color c,GradientSpace space) @private
{
    if (space == GradientSpace.SRGB) return {color::decode_channel(c.r),color::decode_channel(c.g),color::decode_channel(c.b),c.a};
    float l=c.r+0.3963377774f*c.g+0.2158037573f*c.b;
    float m=c.r-0.1055613458f*c.g-0.0638541728f*c.b;
    float s=c.r-0.0894841775f*c.g-1.2914855480f*c.b;
    l=l*l*l; m=m*m*m; s=s*s*s;
    return {math::clamp(4.0767416621f*l-3.3077115913f*m+0.2309699292f*s,0.0f,1.0f),math::clamp(-1.2684380046f*l+2.6097574011f*m-0.3413193965f*s,0.0f,1.0f),math::clamp(-0.0041960863f*l-0.7034186147f*m+1.7076147010f*s,0.0f,1.0f),c.a};
}
fn void gradient_direction(Rect bounds,float angle,float* x,float* y) @private
{
    if (angle == 0 || angle == 360) { *x=0; *y=-1; }
    else if (angle == 90) { *x=1; *y=0; }
    else if (angle == 180) { *x=0; *y=1; }
    else if (angle == 270) { *x=-1; *y=0; }
    else { float radians=(angle-90)*0.017453292519943295f; *x=math::cos(radians); *y=math::sin(radians); }
    double dx=*x; double dy=*y;
    if (bounds.width>bounds.height) { dy*=(double)bounds.height/bounds.width; }
    else { dx*=(double)bounds.width/bounds.height; }
    double length=math::sqrt(dx*dx+dy*dy);
    *x=(float)(dx/length); *y=(float)(dy/length);
}
// Unclipped shader color reference; returned values are linear RGB + straight alpha.
fn Color? LinearGradient.sample(self,Rect original,float x,float y)
{
    if (!self.valid() || !original.valid() || original.width<=0 || original.height<=0 || !math::is_finite(x) || !math::is_finite(y)) return INVALID_RECT~;
    float dx,dy; gradient_direction(original,self.angle,&dx,&dy);
    float extent=math::abs(dx)>math::abs(dy) ? original.width : original.height;
    double position=(((double)x-original.x-(double)original.width/2)*dx+((double)y-original.y-(double)original.height/2)*dy)/extent+0.5;
    float t=self.from.percentage == self.to.percentage ? (position>=self.to.percentage ? 1.0f : 0.0f) : (float)math::clamp((position-self.from.percentage)/((double)self.to.percentage-self.from.percentage),0.0,1.0);
    Color a=prepared_color(self.from.color,self.space); Color b=prepared_color(self.to.color,self.space);
    return unprepared_color({a.r+(b.r-a.r)*t,a.g+(b.g-a.g)*t,a.b+(b.b-a.b)*t,a.a+(b.a-a.a)*t},self.space);
}
fn void? Scene.gradient(&self,Rect original,LinearGradient gradient,float radius=0,float stroke=0)
{
    if (!gradient.valid() || !original.valid() || !math::is_finite(radius) || !math::is_finite(stroke) || radius<0 || stroke<0) return INVALID_RECT~;
    Rect bounds=self.clipping ? original.intersection(self.clip_bounds)! : original;
    if (!bounds.width || !bounds.height) return;
    if (self.count == self.quads.len) return SCENE_FULL~;
    float dx,dy; gradient_direction(original,gradient.angle,&dx,&dy);
    Color a=prepared_color(gradient.from.color,gradient.space); Color b=prepared_color(gradient.to.color,gradient.space);
    float half=math::min(original.width,original.height)/2;
    self.quads[self.count++]={.x=bounds.x,.y=bounds.y,.width=bounds.width,.height=bounds.height,.r=a.r,.g=a.g,.b=a.b,.a=a.a,
        .shape_x=original.x,.shape_y=original.y,.shape_width=original.width,.shape_height=original.height,.radius=math::min(radius,half),.stroke=math::min(stroke,half),.paint_mode=gradient.space == GradientSpace.SRGB ? 1 : 2,
        .color1_r=b.r,.color1_g=b.g,.color1_b=b.b,.color1_a=b.a,.gradient_x=dx,.gradient_y=dy,.stop0=gradient.from.percentage,.stop1=gradient.to.percentage};
}

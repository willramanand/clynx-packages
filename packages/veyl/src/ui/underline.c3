// Selected 1x snapping/exclusion behavior and analytic wave adapted from GPUI
// window.rs, util.rs and Windows shaders.hlsl, Zed Industries, Apache-2.0.
module ui;
import text, std::math;
struct HorizontalSpan { float start,end; }
struct UnderlineGeometry { Rect bounds; float thickness; bool wavy,enabled; }
const UNDERLINE_EXCLUSIONS=64;
fn float underline_snap(float value) @private => math::copysign(math::ceil(math::abs(value)-0.5f),value);
fn float underline_stroke(float value) @private => value == 0 ? 0 : math::max(1.0f,underline_snap(value));
fn bool UnderlineGeometry.valid(self)
{
    if (!self.enabled) return !self.bounds.x && !self.bounds.y && !self.bounds.width && !self.bounds.height && !self.thickness && !self.wavy;
    return self.bounds.valid() && math::abs(self.bounds.x)<=1000000 && math::abs(self.bounds.y)<=1000000 && self.bounds.width<=1000000 && math::abs(self.bounds.x+self.bounds.width)<=1000000 && math::abs(self.bounds.y+self.bounds.height)<=1000000 && math::is_finite(self.thickness) && self.thickness>=1 && self.thickness<=128 && self.bounds.height == self.thickness*(self.wavy ? 3.0f : 1.0f);
}
fn UnderlineGeometry? underline_geometry(float x,float y,float width,text::Decoration style)
{
    style=style.canonical()!;
    if (!math::is_finite(x) || !math::is_finite(y) || !math::is_finite(width) || width<0 || width>1000000 || math::abs(x)>1000000 || math::abs(y)>1000000 || !math::is_finite(x+width) || math::abs(x+width)>1000000) return INVALID_RECT~;
    if (!style.enabled) return {};
    float thickness=underline_stroke(style.thickness);
    UnderlineGeometry result={{underline_snap(x),underline_snap(y),underline_stroke(width),thickness*(style.wavy ? 3.0f : 1.0f)},thickness,style.wavy,true};
    if (!result.valid()) return INVALID_RECT~;
    return result;
}
fn float? underline_coverage(UnderlineGeometry geometry,float x,float y)
{
    if (!geometry.valid() || !math::is_finite(x) || !math::is_finite(y)) return INVALID_RECT~;
    if (!geometry.enabled || !geometry.bounds.contains(x,y)) return 0;
    if (!geometry.wavy) return 1;
    float height=geometry.bounds.height;
    float sx=(x-geometry.bounds.x)/height; float sy=(y-geometry.bounds.y)/height-0.5f;
    float frequency=(3.14159265358979323846f*2*geometry.thickness)/height;
    float amplitude=(geometry.thickness*0.8f)/height;
    float sine=math::sin(sx*frequency)*amplitude;
    float derivative=math::cos(sx*frequency)*amplitude*frequency;
    float distance=(sy-sine)/math::sqrt(1+derivative*derivative)*height;
    return math::clamp(0.5f-(math::abs(distance)-geometry.thickness*0.5f),0.0f,1.0f);
}
fn void? emit_underline(Scene* scene,UnderlineGeometry original,Rect visible,Color color) @private
{
    if (!visible.width || !visible.height) return;
    if (!original.wavy) { scene.quad(visible,color)!; return; }
    if (scene.count == scene.quads.len) return SCENE_FULL~;
    scene.quads[scene.count++]={.x=visible.x,.y=visible.y,.width=visible.width,.height=visible.height,
        .r=color.r,.g=color.g,.b=color.b,.a=color.a,
        .shape_x=original.bounds.x,.shape_y=original.bounds.y,.shape_width=original.bounds.width,.shape_height=original.bounds.height,
        .stroke=original.thickness,.image_mode=6};
}
fn void? Scene.underline(&self,float x,float y,float width,text::Decoration style,Color foreground,HorizontalSpan[] exclusions={})
{
    if (exclusions.len>UNDERLINE_EXCLUSIONS || !foreground.bounded()) return INVALID_RECT~;
    foreach (span : exclusions) if (!math::is_finite(span.start) || !math::is_finite(span.end)) return INVALID_RECT~;
    style=style.canonical()!;
    UnderlineGeometry geometry=underline_geometry(x,y,width,style)!;
    if (!geometry.enabled || !geometry.bounds.width) return;
    Rect bounds=self.clipping ? geometry.bounds.intersection(self.clip_bounds)! : geometry.bounds;
    if (!bounds.width || !bounds.height) return;
    HorizontalSpan[UNDERLINE_EXCLUSIONS] spans; uint count=0;
    foreach (span : exclusions)
    {
        float first=math::max(span.start,bounds.x); float last=math::min(span.end,bounds.x+bounds.width);
        if (first<last) spans[count++]={first,last};
    }
    for (uint i=1;i<count;i++)
    {
        HorizontalSpan value=spans[i]; uint j=i;
        while (j && spans[j-1].start>value.start) { spans[j]=spans[j-1]; j--; }
        spans[j]=value;
    }
    Color color=style.colored ? style.color : foreground;
    sz prior=self.count; defer catch self.count=prior;
    float cursor=bounds.x;
    foreach (span : spans[:count])
    {
        if (cursor<span.start) emit_underline(self,geometry,{cursor,bounds.y,span.start-cursor,bounds.height},color)!;
        cursor=math::max(cursor,span.end);
    }
    if (cursor<bounds.x+bounds.width) emit_underline(self,geometry,{cursor,bounds.y,bounds.x+bounds.width-cursor,bounds.height},color)!;
}

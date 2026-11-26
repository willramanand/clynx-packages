// PatternSlash and Checkerboard backgrounds adapted from GPUI color.rs
// (pattern_slash, checkerboard, BackgroundTag) and Windows shaders.hlsl
// gradient_color cases 2/3 at f0d896f2c18a543335eb155f729d36b624695591.
// Copyright Zed Industries, Apache-2.0; see docs/third-party-notices.md.
// As in pinned window.rs paint_quad, pattern lengths are device pixels and are
// not multiplied by the logical scale; the stripe phase starts at the original
// (unclipped) bounds origin. Colors are linear RGB with straight alpha.
module ui;
import gpu, std::math;
enum PatternKind : uint { SLASH, CHECKERBOARD }
// SLASH: stripe width + gap (interval), quantized to 1/255 steps like pinned.
// C3 keeps exact two-lane values; pinned packs both into one f32, which is
// lossy (precision loss above ~1px, u32 overflow above ~257px).
// CHECKERBOARD: width is the cell size, interval stays zero. Nonzero lengths
// are at least 1/255.
struct PatternBackground { PatternKind kind; Color color; float width, interval; }
const float PATTERN_LIMIT @private = 1000000;
const float PATTERN_STEP @private = 1.0f/255;
fn bool pattern_length(float value) @private => math::is_finite(value) && value>=0 && value<=PATTERN_LIMIT && (!value || value>=PATTERN_STEP);
fn bool PatternBackground.valid(self)
{
    if (!self.color.bounded() || !pattern_length(self.width) || !pattern_length(self.interval)) return false;
    if (self.kind == PatternKind.SLASH) return self.width+self.interval>=PATTERN_STEP;
    return self.kind == PatternKind.CHECKERBOARD && self.width>=PATTERN_STEP && !self.interval;
}
// Pinned: (width * 255.0) as u32, decoded by the shader as scaled / 255.
fn float pattern_quantized(float value) @private => (float)(uint)(value*255.0f)/255.0f;
fn PatternBackground? pattern_slash(Color color,float width,float interval)
{
    if (!pattern_length(width) || !pattern_length(interval)) return INVALID_RECT~;
    PatternBackground value={PatternKind.SLASH,color,pattern_quantized(width),pattern_quantized(interval)};
    if (!value.valid()) return INVALID_RECT~;
    return value;
}
fn PatternBackground? checkerboard(Color color,float size)
{
    PatternBackground value={PatternKind.CHECKERBOARD,color,size,0};
    if (!value.valid()) return INVALID_RECT~;
    return value;
}
fn void? Scene.pattern(&self,Rect original,PatternBackground pattern,float radius=0,float stroke=0)
{
    if (!pattern.valid() || !original.valid() || !math::is_finite(radius) || !math::is_finite(stroke) || radius<0 || stroke<0) return INVALID_RECT~;
    if (original.width<=0 || original.height<=0) return;
    Rect bounds=self.clipping ? original.intersection(self.clip_bounds)! : original;
    if (!bounds.width || !bounds.height) return;
    if (self.count == self.quads.len) return SCENE_FULL~;
    float half=math::min(original.width,original.height)/2;
    Color c=pattern.color;
    self.quads[self.count++]={.x=bounds.x,.y=bounds.y,.width=bounds.width,.height=bounds.height,.r=c.r,.g=c.g,.b=c.b,.a=c.a,
        .shape_x=original.x,.shape_y=original.y,.shape_width=original.width,.shape_height=original.height,.radius=math::min(radius,half),.stroke=math::min(stroke,half),
        .paint_mode=pattern.kind == PatternKind.SLASH ? 6 : 7,.gradient_x=pattern.width,.gradient_y=pattern.interval};
}
fn void? Scene.pattern_corners(&self,Rect original,PatternBackground pattern,Corners radii)
{
    radii=radii.clamped(original)!;
    sz prior=self.count; self.pattern(original,pattern)!;
    if (self.count>prior) pack_corners(&self.quads[prior],radii);
}

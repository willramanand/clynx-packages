// Copied physical-glyph placement in device pixels, independent of Window DPI.
// GPUI window.rs::paint_glyph and util.rs::round_half_toward_zero (Zed
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0) supply 4x1
// quantization and ties toward zero. C3 evaluates products in double and
// deliberately floor-splits negative X into a nonnegative phase; upstream uses
// truncation/fract and an unsigned cast, so negative-coordinate parity is not
// claimed. Raster masks already contain the selected phase; paint adds only
// the integer anchor and does not stretch the masks.
module ui;
import text @public, gpu, std::math;
struct GlyphPlacement { int device_x,device_y; text::GlyphRasterPhase phase; float scale; }
fn double glyph_round(double value) @private
{ double rounded=math::ceil(math::abs(value)-0.5); return value<0 ? -rounded : rounded; }
fn GlyphPlacement? glyph_placement(float logical_x,float logical_y,float scale=1)
{
    if (!math::is_finite(logical_x) || !math::is_finite(logical_y) || !math::is_finite(scale) || scale<=0) return INVALID_RECT~;
    double x=(double)logical_x*(double)scale; double y=(double)logical_y*(double)scale;
    if (!math::is_finite(x) || !math::is_finite(y) || math::abs(x)>1000000 || math::abs(y)>1000000) return INVALID_RECT~;
    double quarters=glyph_round(x*4); double integer=math::floor(quarters/4);
    return {(int)integer,(int)glyph_round(y),{(uint)(quarters-integer*4),0},scale};
}
fn void? stage_glyph_sprite(Scene* self,text::GlyphSprite sprite,GlyphPlacement placement,Color foreground,float opacity,gpu::Quad[] staged,sz* used) @private
{
    text::GlyphAtlasEntry* entry=text::glyph_sprite_resource(&self.atlas,sprite)!;
    if (!foreground.bounded() || !math::is_finite(opacity) || opacity<0 || opacity>1 ||
        !math::is_finite(placement.scale) || placement.scale<=0 || placement.phase.x>=4 || placement.phase.y ||
        placement.scale!=entry.info.options.scale || placement.phase.x!=entry.info.options.phase.x ||
        math::abs((long)placement.device_x)>1000000 || math::abs((long)placement.device_y)>1000000) return INVALID_RECT~;
    if (self.count<0 || self.count>self.quads.len) return SCENE_FULL~;
    if (entry.info.raster.layers>text::GLYPH_RASTER_LAYER_LIMIT) return text::INVALID_TEXT~;
    sz count=*used;
    foreach (tile : entry.layers[:entry.info.raster.layers])
    {
        text::GlyphRasterLayer layer=tile.raster;
        if (!layer.color.bounded() || tile.x>text::WIDTH || tile.y>text::HEIGHT ||
            layer.bounds.width>text::WIDTH-tile.x || layer.bounds.height>text::HEIGHT-tile.y) return text::INVALID_TEXT~;
        long left=(long)placement.device_x+(long)layer.bounds.x;
        long top=(long)placement.device_y+(long)layer.bounds.y;
        long right=left+(long)layer.bounds.width; long bottom=top+(long)layer.bounds.height;
        if (math::abs(left)>1000000 || math::abs(top)>1000000 || math::abs(right)>1000000 || math::abs(bottom)>1000000) return INVALID_RECT~;
        Rect original={(float)left,(float)top,(float)layer.bounds.width,(float)layer.bounds.height};
        Rect bounds=self.clipping ? original.intersection(scene_device_clip(self))! : original;
        if (!bounds.width || !bounds.height) continue;
        if (count==staged.len) return SCENE_FULL~;
        Color ink=layer.foreground ? foreground : layer.color; ink.a*=opacity;
        staged[count++]={.x=bounds.x,.y=bounds.y,.width=bounds.width,.height=bounds.height,
            .r=ink.r,.g=ink.g,.b=ink.b,.a=ink.a,
            .u=(float)tile.x+bounds.x-original.x,.v=(float)tile.y+bounds.y-original.y,.uw=bounds.width,.vh=bounds.height};
    }
    *used=count;
}
fn void? Scene.glyph_sprite(&self,text::GlyphSprite sprite,GlyphPlacement placement,Color foreground,float opacity=1)
{
    if (self.count<0 || self.count>self.quads.len) return SCENE_FULL~;
    gpu::Quad[] staged=mem::new_array(gpu::Quad,(sz)math::min((sz)text::GLYPH_RASTER_LAYER_LIMIT,self.quads.len-self.count)); defer mem::free(staged);
    sz count=0; stage_glyph_sprite(self,sprite,placement,foreground,opacity,staged,&count)!;
    foreach (i,quad : staged[:count]) { self.quads[self.count+i]=quad; self.device_quads[self.count+i]=true; }
    self.count+=count;
}

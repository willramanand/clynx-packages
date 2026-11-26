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
import image @public;
struct GlyphPlacement { int device_x,device_y; text::GlyphRasterPhase phase; float scale; }
// Renderer-selected paint_emoji is distinct from a raw COLR extraction request.
// Copied with each instance; successful palettes keep their colors, while
// current-color/no-COLR masks use opaque black independently of text styling.
enum GlyphPaintPolicy : uint { FOREGROUND, EMOJI }
fn double glyph_round(double value) @private
{ double rounded=math::ceil(math::abs(value)-0.5); return value<0 ? -rounded : rounded; }
fn GlyphPlacement? glyph_placement(float logical_x,float logical_y,float scale=1,GlyphPaintPolicy paint=GlyphPaintPolicy.FOREGROUND)
{
    if (!math::is_finite(logical_x) || !math::is_finite(logical_y) || !math::is_finite(scale) || scale<=0 || (uint)paint>1) return INVALID_RECT~;
    double x=(double)logical_x*(double)scale; double y=(double)logical_y*(double)scale;
    if (!math::is_finite(x) || !math::is_finite(y) || math::abs(x)>1000000 || math::abs(y)>1000000) return INVALID_RECT~;
    // Pinned window.rs::paint_emoji rounds the entire device origin using
    // round_half_toward_zero and uses the default (zero) raster phase.
    if (paint==GlyphPaintPolicy.EMOJI) return {(int)glyph_round(x),(int)glyph_round(y),{},scale};
    double quarters=glyph_round(x*4); double integer=math::floor(quarters/4);
    return {(int)integer,(int)glyph_round(y),{(uint)(quarters-integer*4),0},scale};
}
fn void? stage_glyph_sprite(Scene* self,text::GlyphSprite sprite,GlyphPlacement placement,Color foreground,float opacity,gpu::Quad[] staged,sz* used,text::SubpixelSettings settings={.contrast=1},GlyphPaintPolicy paint=GlyphPaintPolicy.FOREGROUND,GlyphPaintBatch* batch=null,SpriteTransform transform={1,0,0,1,0,0}) @private
{
    text::GlyphAtlasEntry* entry=text::glyph_sprite_resource(&self.atlas,sprite)!;
    if (!foreground.bounded() || !math::is_finite(opacity) || opacity<0 || opacity>1 || (uint)paint>1 ||
        (paint==GlyphPaintPolicy.EMOJI && (placement.phase.x ||
            (entry.info.options.mode!=text::GlyphRasterMode.PREFER_COLR && entry.info.options.mode!=text::GlyphRasterMode.EMOJI))) ||
        !math::is_finite(placement.scale) || placement.scale<=0 || placement.phase.x>=4 || placement.phase.y ||
        placement.scale!=entry.info.options.scale || placement.phase.x!=entry.info.options.phase.x ||
        math::abs((long)placement.device_x)>1000000 || math::abs((long)placement.device_y)>1000000) return INVALID_RECT~;
    if (self.count<0 || self.count>self.quads.len) return SCENE_FULL~;
    if (entry.info.raster.layers>text::GLYPH_RASTER_LAYER_LIMIT) return text::INVALID_TEXT~;
    if (!settings.valid() || !transform.valid() || (paint==GlyphPaintPolicy.EMOJI && !transform.is_identity())) return INVALID_RECT~;
    bool subpixel=entry.info.raster.kind==text::GlyphRasterKind.SUBPIXEL;
    // Pinned emoji OUTLINE/NOCOLOR wraps raw black RGBA, bypassing correction.
    // Successful COLR planes still receive correction for their resolved ink.
    bool grayscale=!(paint==GlyphPaintPolicy.EMOJI && entry.info.raster.kind==text::GlyphRasterKind.OUTLINE) &&
        (settings.grayscale_contrast || settings.gamma_ratios[0] || settings.gamma_ratios[1] || settings.gamma_ratios[2] || settings.gamma_ratios[3]);
    if (subpixel)
    {
        image::validate_glyph_tile(&self.images,entry.image_tile)!;
    }
    uint atlas_width=subpixel ? image::WIDTH : text::WIDTH;
    uint atlas_height=subpixel ? image::HEIGHT : text::HEIGHT;
    sz count=*used;
    text::GlyphAtlasLayer[] layers=text::glyph_sprite_layers(&self.atlas,sprite)!;
    if(paint==GlyphPaintPolicy.EMOJI && entry.info.raster.kind==text::GlyphRasterKind.COLR)
    {
        text::GlyphRasterBounds b=entry.info.raster.bounds;
        if(!text::glyph_raster_bounds_valid(b)) return text::INVALID_TEXT~;
        foreach(tile:layers)
        {
            text::GlyphRasterLayer layer=tile.raster;
            if(!layer.color.bounded() || tile.x>text::WIDTH || tile.y>text::HEIGHT ||
                layer.bounds.width>text::WIDTH-tile.x || layer.bounds.height>text::HEIGHT-tile.y ||
                layer.bounds.x<b.x || layer.bounds.y<b.y ||
                (long)layer.bounds.x+layer.bounds.width>(long)b.x+b.width ||
                (long)layer.bounds.y+layer.bounds.height>(long)b.y+b.height) return text::INVALID_TEXT~;
        }
        long left=(long)placement.device_x+b.x; long top=(long)placement.device_y+b.y;
        if(math::abs(left)>1000000 || math::abs(top)>1000000 || math::abs(left+b.width)>1000000 || math::abs(top+b.height)>1000000) return INVALID_RECT~;
        Rect original={(float)left,(float)top,(float)b.width,(float)b.height};
        Rect bounds=self.clipping && transform.is_identity() ? original.intersection(scene_device_clip(self))! : original;
        if(!bounds.width || !bounds.height) return;
        if(count==staged.len) return SCENE_FULL~;
        // A null transaction validates unused styled packets without creating
        // image allocation authority. Only executed visible ops reserve tiles.
        image::Run tile;
        if(batch) tile=stage_emoji_bitmap(self,entry,layers,settings,batch)!;
        staged[count++]={.x=bounds.x,.y=bounds.y,.width=bounds.width,.height=bounds.height,
            .r=1,.g=1,.b=1,.a=opacity,.image_mode=1,
            .u=(float)tile.x+bounds.x-original.x,.v=(float)tile.y+bounds.y-original.y,.uw=bounds.width,.vh=bounds.height,
            .gradient_x=(float)tile.x,.gradient_y=(float)tile.y,.stop0=original.width,.stop1=original.height};
        *used=count; return;
    }
    foreach (tile : layers)
    {
        text::GlyphRasterLayer layer=tile.raster;
        if (!layer.color.bounded() || tile.x>atlas_width || tile.y>atlas_height ||
            layer.bounds.width>atlas_width-tile.x || layer.bounds.height>atlas_height-tile.y) return text::INVALID_TEXT~;
        long left=(long)placement.device_x+(long)layer.bounds.x;
        long top=(long)placement.device_y+(long)layer.bounds.y;
        long right=left+(long)layer.bounds.width; long bottom=top+(long)layer.bounds.height;
        if (math::abs(left)>1000000 || math::abs(top)>1000000 || math::abs(right)>1000000 || math::abs(bottom)>1000000) return INVALID_RECT~;
        Rect original={(float)left,(float)top,(float)layer.bounds.width,(float)layer.bounds.height};
        Rect bounds=self.clipping && transform.is_identity() ? original.intersection(scene_device_clip(self))! : original;
        if (!bounds.width || !bounds.height) continue;
        Color current=paint==GlyphPaintPolicy.EMOJI ? (Color){0,0,0,1} : foreground;
        Color ink=layer.foreground ? current : layer.color; ink.a*=opacity;
        gpu::Quad quad={.x=bounds.x,.y=bounds.y,.width=bounds.width,.height=bounds.height,
            .r=ink.r,.g=ink.g,.b=ink.b,.a=ink.a,
            .u=(float)tile.x+bounds.x-original.x,.v=(float)tile.y+bounds.y-original.y,.uw=bounds.width,.vh=bounds.height};
        if (subpixel)
        {
            quad.image_mode=7; quad.color1_r=settings.gamma_ratios[0]; quad.color1_g=settings.gamma_ratios[1]; quad.color1_b=settings.gamma_ratios[2]; quad.color1_a=settings.gamma_ratios[3];
            quad.gradient_x=settings.contrast; quad.gradient_y=settings.bgr ? 1 : 0;
        }
        else if (grayscale)
        {
            quad.image_mode=8; quad.color1_r=settings.gamma_ratios[0]; quad.color1_g=settings.gamma_ratios[1]; quad.color1_b=settings.gamma_ratios[2]; quad.color1_a=settings.gamma_ratios[3];
            quad.gradient_x=settings.grayscale_contrast;
        }
        if(!transform.is_identity() && !transform_sprite_quad(&quad,original,transform,scene_device_clip(self),self.clipping)!)continue;
        if (count==staged.len) return SCENE_FULL~;
        staged[count++]=quad;
    }
    *used=count;
}
fn void? Scene.glyph_sprite(&self,text::GlyphSprite sprite,GlyphPlacement placement,Color foreground,float opacity=1,text::SubpixelSettings settings={.contrast=1},SpriteTransform transform={1,0,0,1,0,0})
{
    if (self.count<0 || self.count>self.quads.len) return SCENE_FULL~;
    gpu::Quad[] staged=mem::new_array(gpu::Quad,(sz)math::min((sz)text::GLYPH_RASTER_LAYER_LIMIT,self.quads.len-self.count)); defer mem::free(staged);
    sz count=0; stage_glyph_sprite(self,sprite,placement,foreground,opacity,staged,&count,settings,GlyphPaintPolicy.FOREGROUND,null,transform)!;
    foreach (i,quad : staged[:count]) { self.quads[self.count+i]=quad; self.device_quads[self.count+i]=true; }
    self.count+=count;
}

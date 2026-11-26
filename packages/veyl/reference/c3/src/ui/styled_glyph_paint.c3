// Ordered execution for copied styled glyph packets. Selected GPUI line.rs
// paint ordering: Zed Industries, Apache-2.0. Atomic C3 admission is original.
module ui;
import text @public, gpu, std::math;
fn bool styled_glyph_bounds(Rect bounds) @private
{
    return bounds.valid() && math::abs(bounds.x)<=1000000 && math::abs(bounds.y)<=1000000 &&
        math::abs(bounds.x+bounds.width)<=1000000 && math::abs(bounds.y+bounds.height)<=1000000;
}
fn void? stage_styled_glyph_rect(Scene* scene,StyledGlyphOp operation,float opacity,gpu::Quad[] staged,sz* used) @private
{
    if (!styled_glyph_bounds(operation.bounds) || !operation.color.bounded() || operation.start>operation.end || operation.end>text::MAX_TEXT) return INVALID_RECT~;
    Rect original=operation.bounds;
    UnderlineGeometry decoration;
    bool stroke=operation.kind==StyledGlyphOpKind.UNDERLINE || operation.kind==StyledGlyphOpKind.STRIKETHROUGH;
    if (stroke)
    {
        text::Decoration style=operation.decoration;
        if (!style.enabled || !math::is_finite(style.thickness) || style.thickness<=0 || style.thickness>128 ||
            (style.colored && !style.color.bounded()) || (operation.kind==StyledGlyphOpKind.STRIKETHROUGH && style.wavy) ||
            operation.bounds.height!=style.thickness*(style.wavy ? 3.0f : 1.0f)) return INVALID_RECT~;
        decoration=underline_geometry(original.x,original.y,original.width,style)!;
        original=decoration.bounds;
    }
    Rect bounds=scene.clipping ? original.intersection(scene_device_clip(scene))! : original;
    if (!bounds.width || !bounds.height) return;
    if (*used==staged.len) return SCENE_FULL~;
    Color ink=operation.color;
    if (stroke && operation.decoration.colored) ink=operation.decoration.color;
    ink.a*=opacity;
    gpu::Quad quad={.x=bounds.x,.y=bounds.y,.width=bounds.width,.height=bounds.height,
        .r=ink.r,.g=ink.g,.b=ink.b,.a=ink.a};
    if (stroke && decoration.wavy)
    {
        quad.shape_x=original.x; quad.shape_y=original.y; quad.shape_width=original.width; quad.shape_height=original.height;
        quad.stroke=decoration.thickness; quad.image_mode=6;
    }
    staged[(*used)++]=quad;
}
fn void? Scene.styled_glyph_line(&self,StyledGlyphInstance[] instances,StyledGlyphOp[] operations,float opacity=1,text::SubpixelSettings settings={.contrast=1}) @noinline
{
    if (instances.len>text::SHAPED_GLYPH_LIMIT || operations.len>STYLED_GLYPH_OP_LIMIT) return text::TEXT_FULL~;
    if (self.count<0 || self.count>self.quads.len) return SCENE_FULL~;
    if (!math::is_finite(opacity) || opacity<0 || opacity>1 || (self.clipping && !styled_glyph_bounds(self.clip_bounds))) return INVALID_RECT~;
    // Validate even unused, empty, clipped and transparent supplied instances.
    // Background-only packets contain none and require no Atlas authority.
    gpu::Quad[text::GLYPH_RASTER_LAYER_LIMIT] validation;
    foreach (instance : instances)
    {
        sz count=0;
        stage_glyph_sprite(self,instance.instance.sprite,instance.instance.placement,instance.foreground,opacity,validation[..],&count,settings,instance.instance.paint)!;
    }
    gpu::Quad[] staged=mem::new_array(gpu::Quad,self.quads.len-self.count); defer mem::free(staged);
    GlyphPaintBatch* batch=mem::new(GlyphPaintBatch); defer { batch.close(); mem::free(batch); }
    batch.bytes=staged.len*gpu::Quad::size+GlyphPaintBatch::size;
    sz used=0;
    foreach (operation : operations)
    {
        switch (operation.kind)
        {
            case GLYPH:
                if (operation.glyph>=instances.len) return text::INVALID_TEXT~;
                StyledGlyphInstance instance=instances[operation.glyph];
                stage_glyph_sprite(self,instance.instance.sprite,instance.instance.placement,instance.foreground,opacity,staged,&used,settings,instance.instance.paint,batch)!;
            case BACKGROUND:
            case UNDERLINE:
            case STRIKETHROUGH:
                stage_styled_glyph_rect(self,operation,opacity,staged,&used)!;
            default: return text::INVALID_TEXT~;
        }
    }
    commit_glyph_paint(batch);
    foreach (i,quad : staged[:used]) { self.quads[self.count+i]=quad; self.device_quads[self.count+i]=true; }
    self.count+=used;
}

// Copied physical glyph rasters. Selected GPUI RenderGlyphParams/grayscale,
// ClearType RGB0,
// and flat COLR contracts: Zed Industries, Apache-2.0. C3 stages independent
// caller-owned masks and linear colors; no native image pointers escape.
module text;
import text::backend @public, render::color, std::math;
const GLYPH_RASTER_LAYER_LIMIT=64;
const GLYPH_RASTER_WIDTH=2048;
const GLYPH_RASTER_HEIGHT=1024;
const GLYPH_RASTER_BYTES=8*1024*1024;
struct GlyphRasterPhase { uint x,y; }
// EMOJI is the renderer recovery policy; raw PREFER_COLR reports color faults.
enum GlyphRasterMode : uint { OUTLINE, PREFER_COLR, SUBPIXEL, EMOJI }
struct GlyphRasterOptions { float font_size,scale; GlyphRasterPhase phase; uint palette; GlyphRasterMode mode; }
struct GlyphRasterBounds { int x,y; uint width,height; }
enum GlyphRasterKind : uint { EMPTY, OUTLINE, COLR, SUBPIXEL }
// OUTLINE/COLR layer lengths count A8 bytes. SUBPIXEL has one foreground
// layer containing four bytes per pixel in R,G,B,0 order; alpha is reserved.
struct GlyphRasterLayer { GlyphRasterBounds bounds; uint offset,length; color::Linear color; bool foreground; }
struct GlyphRasterInfo { GlyphRasterBounds bounds; uint layers,mask_bytes; GlyphRasterKind kind; }
excuse { GLYPH_RASTER_UNAVAILABLE, GLYPH_RASTER_UNSUPPORTED }
fn GlyphRasterOptions glyph_raster_options(float actual_em_size,float scale=1)
    => {.font_size=actual_em_size,.scale=scale};
fn bool GlyphRasterOptions.valid(self)
{
    if (!math::is_finite(self.font_size) || !math::is_finite(self.scale) || self.font_size<=0 || self.scale<=0 ||
        self.phase.x>=4 || self.phase.y || self.palette>65535 || (uint)self.mode>3 ||
        (self.mode==GlyphRasterMode.EMOJI && self.phase.x)) return false;
    double em=(double)self.font_size*(double)self.scale;
    return math::is_finite(em) && em>0 && em<=1000000 && (float)em>0;
}
fn bool same_glyph_raster_bounds(GlyphRasterBounds a,GlyphRasterBounds b) @private
    => a.x==b.x && a.y==b.y && a.width==b.width && a.height==b.height;
fn bool glyph_raster_bounds_valid(GlyphRasterBounds value) @private
{
    return value.width>0 && value.width<=GLYPH_RASTER_WIDTH && value.height>0 && value.height<=GLYPH_RASTER_HEIGHT &&
        (long)value.x+(long)value.width<=int::max && (long)value.y+(long)value.height<=int::max;
}
fn bool valid_glyph_raster(backend::GlyphRasterData* data,bool pixels) @private
{
    return valid_glyph_raster_values(data.info,data.layers[:data.info.layers<=GLYPH_RASTER_LAYER_LIMIT ? data.info.layers : 0],data.masks,pixels);
}
fn bool glyph_raster_mode_matches(GlyphRasterMode mode,GlyphRasterKind kind) @private
    => kind==GlyphRasterKind.EMPTY || (mode==GlyphRasterMode.SUBPIXEL)==(kind==GlyphRasterKind.SUBPIXEL);
fn bool valid_glyph_raster_values(GlyphRasterInfo info,GlyphRasterLayer[] layers,char[] masks,bool pixels) @private
{
    if (info.layers>GLYPH_RASTER_LAYER_LIMIT || info.mask_bytes>GLYPH_RASTER_BYTES || (uint)info.kind>3) return false;
    if (layers.len!=info.layers) return false;
    if (!info.layers)
    {
        return info.kind==GlyphRasterKind.EMPTY && !info.mask_bytes && !info.bounds.x && !info.bounds.y &&
            !info.bounds.width && !info.bounds.height && !masks.len;
    }
    if (info.kind==GlyphRasterKind.EMPTY || !glyph_raster_bounds_valid(info.bounds) ||
        ((info.kind==GlyphRasterKind.OUTLINE || info.kind==GlyphRasterKind.SUBPIXEL) && info.layers!=1)) return false;
    uint bytes=0; GlyphRasterBounds bounds;
    for (uint i=0;i<info.layers;i++)
    {
        GlyphRasterLayer layer=layers[i];
        if (!glyph_raster_bounds_valid(layer.bounds) || !layer.color.bounded() || layer.offset!=bytes) return false;
        ulong area=(ulong)layer.bounds.width*(ulong)layer.bounds.height*(info.kind==GlyphRasterKind.SUBPIXEL ? 4UL : 1UL);
        if (area!=layer.length || area>(ulong)(GLYPH_RASTER_BYTES-bytes)) return false;
        if (layer.foreground && (layer.color.r!=1 || layer.color.g!=1 || layer.color.b!=1 || layer.color.a!=1)) return false;
        if ((info.kind==GlyphRasterKind.OUTLINE || info.kind==GlyphRasterKind.SUBPIXEL) && !layer.foreground) return false;
        bytes+=(uint)area;
        if (!i) { bounds=layer.bounds; }
        else
        {
            long left=math::min((long)bounds.x,(long)layer.bounds.x);
            long top=math::min((long)bounds.y,(long)layer.bounds.y);
            long right=math::max((long)bounds.x+(long)bounds.width,(long)layer.bounds.x+(long)layer.bounds.width);
            long bottom=math::max((long)bounds.y+(long)bounds.height,(long)layer.bounds.y+(long)layer.bounds.height);
            if (right-left>GLYPH_RASTER_WIDTH || bottom-top>GLYPH_RASTER_HEIGHT) return false;
            bounds={(int)left,(int)top,(uint)(right-left),(uint)(bottom-top)};
        }
    }
    if (bytes!=info.mask_bytes || !same_glyph_raster_bounds(bounds,info.bounds) ||
        (pixels ? masks.len!=bytes : masks.len!=0)) return false;
    if (pixels && info.kind==GlyphRasterKind.SUBPIXEL)
    {
        for (uint i=3;i<bytes;i+=4) if (masks[i]) return false;
    }
    return true;
}
fn void? glyph_raster_status(backend::GlyphRasterResult status) @private
{
    switch (status)
    {
        case backend::GlyphRasterResult.OK: return;
        case backend::GlyphRasterResult.FULL: return TEXT_FULL~;
        case backend::GlyphRasterResult.UNAVAILABLE: return GLYPH_RASTER_UNAVAILABLE~;
        case backend::GlyphRasterResult.UNSUPPORTED: return GLYPH_RASTER_UNSUPPORTED~;
        default: return TEXT_FAILED~;
    }
}
fn TextLineData*? glyph_raster_resource(TextLine line,ShapedFontId font,ShapedGlyphId glyph,GlyphRasterOptions options) @private
{
    TextLineData* data=shaped_font_resource(line,font)!;
    if (!options.valid()) return INVALID_TEXT~;
    LineFontInfo info=line_shaped_font(data,font.index)!;
    if (glyph.value>=info.glyph_count) return INVALID_GLYPH_ID~;
    return data;
}
fn GlyphRasterInfo? TextLine.shaped_glyph_raster_info(self,ShapedFontId font,ShapedGlyphId glyph,GlyphRasterOptions options)
{
    TextLineData* data=glyph_raster_resource(self,font,glyph,options)!;
    backend::GlyphRasterData* staged=mem::new(backend::GlyphRasterData);
    defer { staged.close(); mem::free(staged); }
    glyph_raster_status(data.layout.shaped_glyph_raster(font.index,glyph.value,options,false,staged))!;
    if (!valid_glyph_raster(staged,false) || !glyph_raster_mode_matches(options.mode,staged.info.kind)) return TEXT_FAILED~;
    return staged.info;
}
fn GlyphRasterInfo? TextLine.rasterize_shaped_glyph(self,ShapedFontId font,ShapedGlyphId glyph,GlyphRasterOptions options,char[] mask_output,GlyphRasterLayer[] layers_output)
{
    TextLineData* data=glyph_raster_resource(self,font,glyph,options)!;
    backend::GlyphRasterData* staged=mem::new(backend::GlyphRasterData);
    defer { staged.close(); mem::free(staged); }
    glyph_raster_status(data.layout.shaped_glyph_raster(font.index,glyph.value,options,true,staged))!;
    if (!valid_glyph_raster(staged,true) || !glyph_raster_mode_matches(options.mode,staged.info.kind)) return TEXT_FAILED~;
    if (mask_output.len<staged.info.mask_bytes || layers_output.len<staged.info.layers) return TEXT_FULL~;
    foreach (i,byte : staged.masks) mask_output[i]=byte;
    foreach (i,layer : staged.layers[:staged.info.layers]) layers_output[i]=layer;
    return staged.info;
}

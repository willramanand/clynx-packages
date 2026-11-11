// Retained per-glyph diagnostics. Selected singleton color-probe contract:
// Zed GPUI gpui_windows/src/direct_write.rs, Apache-2.0. No image data escapes.
module text;
import text::backend @public;
struct GlyphImageFormats { bool truetype,cff,colr,svg,png,jpeg,tiff,bgra,colr_paint_tree; }
struct GlyphImageInfo { GlyphImageFormats advertised; bool missing,color_translation; }
excuse { GLYPH_IMAGE_UNAVAILABLE }
fn GlyphImageInfo? TextLine.shaped_glyph_image_info(self,ShapedFontId font,ShapedGlyphId glyph,uint pixels_per_em=14)
{
    TextLineData* data=shaped_font_resource(self,font)!;
    if (!pixels_per_em || pixels_per_em>1000000) return INVALID_TEXT~;
    LineFontInfo info=line_shaped_font(data,font.index)!;
    if (glyph.value>=info.glyph_count) return INVALID_GLYPH_ID~;
    GlyphImageInfo result;
    backend::GlyphImageResult status=data.layout.shaped_glyph_image_info(font.index,glyph.value,pixels_per_em,&result);
    if (status==backend::GlyphImageResult.UNAVAILABLE) return GLYPH_IMAGE_UNAVAILABLE~;
    if (status!=backend::GlyphImageResult.OK || result.missing!=(glyph.value==0)) return TEXT_FAILED~;
    // Advertised formats, glyph-zero status and successful native color
    // translation are independent facts. Neither formats nor per-face color
    // metadata establish semantic emoji status or supported raster behavior.
    return result;
}

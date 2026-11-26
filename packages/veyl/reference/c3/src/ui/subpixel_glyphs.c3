// A copied policy decision, with renderer capability and target opacity
// supplied by the renderer owner. No native renderer/font pointers are kept.
module ui;
import text @public;
enum GlyphTextRenderingMode : uint { PLATFORM_DEFAULT, GRAYSCALE, SUBPIXEL }
struct GlyphRenderContext
{
    bool supported,opaque; GlyphTextRenderingMode mode; bool system_recommended,settings_available;
}
fn text::GlyphRasterMode? GlyphRenderContext.raster_mode(self)
{
    if ((uint)self.mode>2) return text::INVALID_TEXT~;
    bool requested=self.mode==GlyphTextRenderingMode.SUBPIXEL || (self.mode==GlyphTextRenderingMode.PLATFORM_DEFAULT && self.system_recommended);
    return self.supported && self.opaque && requested && self.settings_available ?
        text::GlyphRasterMode.SUBPIXEL : text::GlyphRasterMode.OUTLINE;
}
fn GlyphLineInfo? Scene.prepare_line_glyphs_for_renderer(&self,GlyphRenderContext context,text::TextLine line,
    GlyphInstance[] output,float x,float y,float scale=1,uint palette=0)
{
    return self.prepare_line_glyphs(line,output,x,y,scale,context.raster_mode()!,palette,true);
}
fn StyledGlyphLineInfo? Scene.prepare_styled_line_glyphs_for_renderer(&self,GlyphRenderContext context,text::StyledTextLine styled,
    StyledGlyphInstance[] instances,StyledGlyphOp[] operations,float x,float y,float line_height,float scale=1,
    text::TextAlignment alignment=text::TextAlignment.START,GlyphAlignWidth align_width={},uint palette=0,
    GlyphLinePaintPass pass=GlyphLinePaintPass.BOTH)
{
    return self.prepare_styled_line_glyphs(styled,instances,operations,x,y,line_height,scale,alignment,align_width,
        context.raster_mode()!,palette,pass,true);
}

module platform::windows::dwrite;
import platform::windows::dwrite::slots @public;
extern fn uint fact(uint index) @cname("text_c_fact");
const DWRITE_ABI_FACTS=139;
fn bool verify()
{
    uint[DWRITE_ABI_FACTS] expected = {Guid::size, Metrics::size, Overhang::size, GlyphRun::size, Matrix::size, Rect::size,
        $reflect(Metrics.trailing_width).offset, $reflect(Metrics.height).offset, $reflect(Metrics.lines).offset,
        $reflect(GlyphRun.indices).offset, $reflect(GlyphRun.advances).offset, $reflect(GlyphRun.bidi).offset,
        1, 5, 1, 65001, 8, factory_guid.a, HitMetrics::size,
        $reflect(HitMetrics.length).offset, $reflect(HitMetrics.x).offset, $reflect(HitMetrics.bidi).offset,
        400,700,1,2,5,1,9,int::size,
        NativeFontMetrics::size,$reflect(NativeFontMetrics.descent).offset,$reflect(NativeFontMetrics.gap).offset,
        $reflect(NativeFontMetrics.underline).offset,$reflect(NativeFontMetrics.underline_thickness).offset,
        $reflect(NativeFontMetrics.cap).offset,$reflect(NativeFontMetrics.xheight).offset,
        $reflect(NativeFontMetrics.left).offset,$reflect(NativeFontMetrics.bottom).offset,$reflect(NativeFontMetrics.has_typographic).offset,
        NativeGlyphMetrics::size,$reflect(NativeGlyphMetrics.left).offset,$reflect(NativeGlyphMetrics.advance_width).offset,
        $reflect(NativeGlyphMetrics.right).offset,$reflect(NativeGlyphMetrics.top).offset,$reflect(NativeGlyphMetrics.advance_height).offset,
        $reflect(NativeGlyphMetrics.bottom).offset,$reflect(NativeGlyphMetrics.vertical_origin).offset,font_face1_guid.a,
        Feature::size,$reflect(Feature.tag).offset,$reflect(Feature.value).offset,TextRange::size,
        $reflect(TextRange.start).offset,$reflect(TextRange.length).offset,
        0x6167696c,0x67696c63,0x746c6163,0x6e72656b,
        LineMetrics::size,$reflect(LineMetrics.height).offset,$reflect(LineMetrics.baseline).offset,$reflect(LineMetrics.trimmed).offset,1,layout1_guid.a,float::size,
        NativeCluster::size,$reflect(NativeCluster.length).offset,$reflect(NativeCluster.flags).offset,1,16,
        GlyphOffset::size,$reflect(GlyphOffset.ascender).offset,GlyphDescription::size,
        $reflect(GlyphDescription.locale).offset,$reflect(GlyphDescription.string).offset,$reflect(GlyphDescription.length).offset,
        $reflect(GlyphDescription.clusters).offset,$reflect(GlyphDescription.position).offset,
        NativePoint::size,$reflect(NativePoint.y).offset,NativeColor::size,$reflect(NativeColor.a).offset,
        NativeColorRun::size,$reflect(NativeColorRun.description).offset,$reflect(NativeColorRun.x).offset,
        $reflect(NativeColorRun.y).offset,$reflect(NativeColorRun.color).offset,$reflect(NativeColorRun.palette).offset,
        NativeColorRun1::size,$reflect(NativeColorRun1.format).offset,$reflect(NativeColorRun1.measuring).offset,
        1,2,4,65535,bitcast(COLOR_ABSENT,uint),factory4_guid.a,color_enumerator1_guid.a,
        NativeUnicodeRange::size,$reflect(NativeUnicodeRange.last).offset,format1_guid.a,122,bitcast(RANGE_BUFFER_SMALL,uint),layout2_guid.a,ushort::size,
        NativeLogFont::size,NativeLogFont::alignment,$reflect(NativeLogFont.family).offset,ushort::size*32,ICON_TITLE_FONT,STRICT_UTF16,font_collection1_guid.a,font_face3_guid.a,
        font_face4_guid.a,0,1,2,4,8,16,32,64,128,256,slots::IDWRITEFONTFACE4_GETGLYPHIMAGEFORMATS,50,
        raster_factory3_guid.a,0,0,1,0,1,2,6,5,7,slots::IDWRITEFONTFACE3_GETRECOMMENDEDRENDERINGMODE,slots::IDWRITEFACTORY3_CREATEGLYPHRUNANALYSIS};
    foreach (index, value : expected) if (fact((uint)index) != value) return false;
    Callback callback = {.table = &callback_table, .refs = 1, .active = true};
    void* result;
    if (query(&callback, &renderer_guid, &result) != 0 || result != &callback || callback.refs != 2) return false;
    (void)retire(&callback);
    if (query(&callback, &factory_guid, &result) >= 0 || result || callback.refs != 1) return false;
    callback.active = false;
    return query(&callback, &renderer_guid, &result) < 0;
}

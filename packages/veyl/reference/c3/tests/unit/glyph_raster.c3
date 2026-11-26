// V179 public option/provenance checks shared by synthetic/native evidence.
module glyph_raster_checks;
import text @public, ownership, std::io, libc;
fn void check(bool value,String message)
{
    if (!value) { io::eprintfn("GLYPH RASTER V179 CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression,fault expected)
{
    if (catch err=#expression) return err==expected;
    return false;
}
fn void guarded_queries(text::TextLine line,text::ShapedFontId font,uint glyph_count)
{
    text::GlyphRasterOptions[9] bad;
    foreach (&options : bad) *options=text::glyph_raster_options(20);
    bad[0].font_size=0; bad[1].scale=0; bad[2].font_size=bitcast(0x7fc00000U,float);
    bad[3].scale=bitcast(0x7f800000U,float); bad[4].phase.x=4; bad[5].phase.y=1;
    bad[6].palette=65536; bad[7].mode=bitcast((uint)9,text::GlyphRasterMode); bad[8].scale=1000000;
    char[1] masks={73}; text::GlyphRasterLayer[1] layers; layers[0].offset=73;
    foreach (options : bad)
    {
        check(@fault_is(line.shaped_glyph_raster_info(font,{0},options),text::INVALID_TEXT) &&
            @fault_is(line.rasterize_shaped_glyph(font,{0},options,masks[..],layers[..]),text::INVALID_TEXT) &&
            masks[0]==73 && layers[0].offset==73,"Malformed raster options reject before native work or either caller output changes");
    }
    text::GlyphRasterOptions options=text::glyph_raster_options(20);
    check(@fault_is(line.shaped_glyph_raster_info(font,{glyph_count},options),text::INVALID_GLYPH_ID) &&
        @fault_is(line.rasterize_shaped_glyph(font,{glyph_count},options,masks[..],layers[..]),text::INVALID_GLYPH_ID),
        "Out-of-range physical glyph rejects before raster planning");
    text::ShapedFontId invalid=font; invalid.index=64;
    check(@fault_is(line.shaped_glyph_raster_info(invalid,{0},options),text::STALE_SHAPED_FONT),
        "Out-of-range physical font view rejects before native raster planning");
}
fn void run()
{
    text::GlyphRasterOptions options=text::glyph_raster_options(20,1.25f);
    check(options.valid() && options.font_size==20 && options.scale==1.25f && !options.phase.x && !options.phase.y && !options.palette &&
        options.mode==text::GlyphRasterMode.OUTLINE,"Raster constructor preserves explicit actual em size/scale and source4x1 zero phase");
    options.font_size=1000000; options.scale=1;
    check(options.valid(),"Maximum device em is admitted without allocating raster pixels");
    options.font_size=bitcast((uint)1,float); options.scale=options.font_size;
    check(!options.valid(),"Underflow to zero native em rejects before native analysis");
    text::TextLine stale; text::ShapedFontId font;
    char[1] masks={73}; text::GlyphRasterLayer[1] layers; layers[0].offset=73;
    check(@fault_is(stale.shaped_glyph_raster_info(font,{0},options),ownership::STALE_HANDLE) &&
        @fault_is(stale.rasterize_shaped_glyph(font,{0},options,masks[..],layers[..]),ownership::STALE_HANDLE) &&
        masks[0]==73 && layers[0].offset==73,"Checked original line lifetime precedes malformed options and never writes caller outputs");
    io::printn("Glyph raster V179 public option/lifetime checks passed");
}

// Authored native retained styled glyph packet acceptance. Source paint-state
// formulas: pinned GPUI line.rs, Zed Industries, Apache-2.0. No native window.
module native_styled_glyph_line_checks;
import text @public, text::backend @public, ui @public, platform::windows::dwrite @public;
import font_fixture, ownership, std::math, std::io, libc;
alias dw=module platform::windows::dwrite;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("STYLED GLYPH V197 NATIVE FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn bool near(float a,float b) => math::abs(a-b)<0.0001f;
dw::Alpha saved_alpha; uint raster_reads,native_queries;
fn int alpha(dw::Object* object,uint kind,dw::Rect* bounds,char* bytes,uint length)
{ raster_reads++; return saved_alpha(object,kind,bounds,bytes,length); }
fn int no_query(dw::Object* ignored) { native_queries++; return -2147467259; }
fn void authored_geometry() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!; text::FontFile file=text::font_bytes(&fonts,font_fixture::METRICS[..])!!;
    text::Font font=file.select("GPUI-C3-MetricFont")!!;
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::TextRun[2] styles={{.length=1,.font=font,.color={0.6f,0.04f,0.02f,0.75f},.has_background=true,.background={0.1f,0.02f,0.04f,0.3f}},
        {.length=1,.font=font,.color={0.03f,0.07f,0.4f,0.6f},.has_background=true,.background={0.02f,0.12f,0.04f,0.35f}}};
    styles[0].underline=text::decoration()!!; styles[1].underline=text::decoration(1,true)!!;
    styles[0].strikethrough=text::decoration()!!; styles[1].strikethrough=text::decoration()!!;
    text::StyledTextLine line=service.shape_line("m0",20,styles[..],{},text::line_force_width(8)!!)!!;
    text::TextLine raw=line.layout()!!; check(raw.shaped_counts()!!.glyphs==2,"Authored m/zero captures two physical glyphs");
    text::ShapedGlyph[2] original,effective;
    (void)raw.copy_original_shaped_glyphs(0,original[..])!!; (void)raw.copy_shaped_glyphs(0,effective[..])!!;
    check(near(original[0].position.x,0) && near(original[1].position.x,20) && near(effective[1].position.x,8) && near(raw.measurements()!!.width,30),"Forced effective positions differ from immutable authored original width/origins");
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    ui::StyledGlyphInstance[8] glyphs; ui::StyledGlyphOp[32] ops;
    saved_alpha=dw::glyph_raster_api.alpha; dw::glyph_raster_api.alpha=&alpha; defer { dw::glyph_raster_api.alpha=saved_alpha; }
    dw::Layout* native=text::line_resource(raw)!!.layout.state; dw::Object* saved=native.layout;
    void*[67] table; foreach (&slot : table) *slot=(void*)&no_query;
    dw::Object shim={&table[0]}; native.layout=&shim; bool shim_installed=true;
    defer { if (shim_installed) native.layout=saved; }
    raster_reads=0; native_queries=0;
    uint thread=scene.atlas.thread; scene.atlas.thread++;
    ui::StyledGlyphLineInfo background=scene.prepare_styled_line_glyphs(line,glyphs[..],ops[..],12,10,30,1,text::TextAlignment.START,{},text::GlyphRasterMode.OUTLINE,0,ui::GlyphLinePaintPass.BACKGROUND)!!;
    scene.atlas.thread=thread;
    check(!background.instances && background.operations==2 && !raster_reads && !scene.atlas.glyphs.count && !text::line_resource(raw)!!.rasters,"BACKGROUND reads original capture only and performs no native raster/Atlas admission");
    for (uint align=0;align<3;align++)
    {
        text::TextAlignment alignment=bitcast(align,text::TextAlignment);
        float[3] widths={0,18,50};
        foreach (width : widths)
        {
            float offset=align==0 ? 0 : (width-30)/(align==1 ? 2.0f : 1.0f);
            ui::StyledGlyphLineInfo info=scene.prepare_styled_line_glyphs(line,glyphs[..],ops[..],12,10,30,1,alignment,{width,true})!!;
            check(info.instances==2 && info.operations==8 && near(info.measurements.width,30),"BOTH emits two authored glyphs, two backgrounds and four foreground decorations");
            check(glyphs[0].instance.placement.device_x==(int)math::floor(12+offset) && glyphs[1].instance.placement.device_x==(int)math::floor(20+offset) && glyphs[0].instance.placement.device_y==31,"Paint-time30px line height uses authored baseline21 and original30px alignment width");
            check(ops[0].kind==ui::StyledGlyphOpKind.BACKGROUND && ops[1].kind==ui::StyledGlyphOpKind.BACKGROUND && near(ops[0].bounds.width,8) && near(ops[1].bounds.x,20+offset) && near(ops[1].bounds.width,22-offset),"Background final endpoint stays unaligned x+original width, including zero/narrow reference widths");
            check(ops[2].kind==ui::StyledGlyphOpKind.GLYPH && ops[3].kind==ui::StyledGlyphOpKind.UNDERLINE && ops[4].kind==ui::StyledGlyphOpKind.STRIKETHROUGH && ops[5].kind==ui::StyledGlyphOpKind.GLYPH && ops[6].kind==ui::StyledGlyphOpKind.UNDERLINE,"Foreground preserves glyph/finished underline/strike traversal order");
            check(near(ops[3].bounds.y,33.472f) && near(ops[4].bounds.y,24.5f) && near(ops[6].bounds.width,22),"Source underline/strike formulas and original-width foreground endpoint remain independent of forced8px cells");
            check(info.bounds.x==math::floor(math::min(12.0f,12+offset)) && info.bounds.width==math::ceil(math::max(42.0f,42+offset))-info.bounds.x,"Layer bounds cover original+aligned source rectangles, independent of forced advance bounds");
        }
    }
    check(!native_queries && raster_reads>0,"All packet preparation reuses the true captured original; Draw/hit/layout calls are disabled");
    uint reads=raster_reads; uint uploaded=scene.atlas.glyphs.count;
    ui::StyledGlyphLineInfo info=scene.prepare_styled_line_glyphs(line,glyphs[..],ops[..],32,10,30)!!;
    glyphs[0].foreground={0.2f,0.3f,0.4f,0.5f};
    check(raster_reads==reads && scene.atlas.glyphs.count==uploaded,"Integer translation/recolor does not rerasterize or upload another sprite");
    (void)scene.prepare_styled_line_glyphs(line,glyphs[..],ops[..],12.25f,10,30)!!;
    check(raster_reads>reads,"Quarter-pixel phase changes actual native raster key"); reads=raster_reads;
    info=scene.prepare_styled_line_glyphs(line,glyphs[..],ops[..],12,10,30,1.25f)!!;
    check(raster_reads>reads,"Device scale changes actual native raster key");
    native.layout=saved; shim_installed=false; raw.release()!!; line.release()!!; service.close()!!; system.close()!!; file.release()!!; fonts.close()!!;
    check(dw::live_objects==baseline,"Prepared copied packets retain no source/font/service/native objects");
    scene.styled_glyph_line(glyphs[:info.instances],ops[:info.operations])!!;
    check(scene.count>0,"Copied styled packets paint after all source owners close");
    scene.reset_text()!!;
    check(@fault_is(scene.styled_glyph_line(glyphs[:info.instances],ops[:info.operations]),text::STALE_GLYPH_SPRITE) && !scene.count,"Atlas reset rejects old foreground sprites before visible Scene publication");
}
fn void ligature_and_color() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!; text::FontFile file=text::font_bytes(&fonts,font_fixture::COLOR[..])!!;
    text::Font font=file.select("GPUI-C3-ColorFont")!!;
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::TextRun[2] runs={{.length=1,.font=font,.color={0.6f,0.1f,0.1f,1},.has_background=true,.background={1,0,0,0.25f}},
        {.length=1,.font=font,.color={0.6f,0.1f,0.1f,1},.has_background=true,.background={0,0,1,0.25f}}};
    text::StyledTextLine joined=service.shape_line("AB",15.5f,runs[..],{},text::line_force_width(8)!!)!!;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    ui::StyledGlyphInstance[8] instances; ui::StyledGlyphOp[16] ops;
    ui::StyledGlyphLineInfo info=scene.prepare_styled_line_glyphs(joined,instances[..],ops[..],10,10,24,1,text::TextAlignment.START,{},text::GlyphRasterMode.PREFER_COLR)!!;
    check(info.instances==1 && info.operations==2 && ops[0].kind==ui::StyledGlyphOpKind.BACKGROUND && near(ops[0].bounds.width,14) && ops[0].color.r==1,"Background-only partial ligature style is skipped at original leading byte index");
    text::GlyphAtlasEntry* entry=text::glyph_sprite_resource(&scene.atlas,instances[0].instance.sprite)!!;
    text::GlyphAtlasLayer[] tiles=text::glyph_sprite_layers(&scene.atlas,instances[0].instance.sprite)!!;
    check(entry.info.raster.kind==text::GlyphRasterKind.COLR && entry.info.raster.layers==3 && !tiles[0].raster.foreground && !tiles[1].raster.foreground && tiles[2].raster.foreground,"Flat COLR preserves two intrinsic palette layers and trailing foreground role");
    uint count=scene.atlas.glyphs.count;
    (void)scene.prepare_styled_line_glyphs(joined,instances[..],ops[..],10,10,24,1,text::TextAlignment.START,{},text::GlyphRasterMode.PREFER_COLR,1)!!;
    check(scene.atlas.glyphs.count==count+1,"COLR palette selection has distinct cached sprite identity");
    joined.release()!!; service.close()!!; system.close()!!; file.release()!!; fonts.close()!!;
    check(dw::live_objects==baseline,"Color/ligature packet cache owns copied pixels only after source closure");
}
fn void run()
{
    authored_geometry(); ligature_and_color();
    io::printn("Styled glyph V197 native passed: authored forced/style/alignment/line-height/background endpoint, immutable native capture, phase/scale/cache, flatCOLR/partial ligature and source/Atlas lifetime checks");
}

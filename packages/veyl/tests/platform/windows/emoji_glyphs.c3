// CPU/offscreen native no-COLR fallback and retained renderer policy oracle.
// Source contract: pinned GPUI window.rs::paint_emoji / direct_write.rs no-COLR
// BGRA black coverage; Zed Industries, Apache-2.0. No native window or GPU.
module native_emoji_glyph_checks;
import text @public, ui, platform::windows::dwrite @public, font_fixture, glyph_snapshot_checks, std::io;
alias checks=module glyph_snapshot_checks;
alias dw=module platform::windows::dwrite;
fn void run() @noinline
{
    uint live=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!; text::FontFile file=text::font_bytes(&fonts,font_fixture::METRICS[..])!!;
    text::Font font=file.select("GPUI-C3-MetricFont")!!;
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::TextRun[1] styles={{.length=2,.font=font,.color={1,0,0,0.2f}}};
    text::StyledTextLine styled=service.shape_line("mm",20,styles[..])!!;
    text::TextLine line=styled.layout()!!;
    checks::check(line.shaped_counts()!!.glyphs==2,"Native authored monochrome font captures two ordinary glyphs");
    dw::Layout* native=text::line_resource(line)!!.layout.state;
    native.shaped.glyphs[1].is_emoji=true;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    ui::GlyphRenderContext context={false,true,ui::GlyphTextRenderingMode.GRAYSCALE,false,true};
    ui::GlyphInstance[2] plain;
    (void)scene.prepare_line_glyphs_for_renderer(context,line,plain[..],-20.5f,10)!!;
    checks::check(plain[0].placement.device_x==-21 && plain[0].placement.phase.x==2 && plain[1].placement.device_x==0 && !plain[1].placement.phase.x &&
        plain[1].paint==ui::GlyphPaintPolicy.EMOJI,"Native renderer-selected emoji negative half tie uses whole pixel zero while ordinary glyph keeps quarter phase");
    text::GlyphSpriteInfo info=scene.atlas.glyph_sprite_info(plain[1].sprite)!!;
    checks::check(info.raster.kind==text::GlyphRasterKind.OUTLINE && info.options.mode==text::GlyphRasterMode.PREFER_COLR && !info.options.phase.x,
        "Actual DirectWrite NOCOLOR on forced ordinary-is-emoji produces A8 outline under phase0 COLR preference");
    (void)scene.prepare_line_glyphs_for_renderer(context,line,plain[..],0.375f,10,2)!!;
    checks::check(plain[0].placement.phase.x==3 && plain[1].placement.device_x==41 && !plain[1].placement.phase.x && plain[1].placement.scale==2,
        "Native renderer applies scale before independent ordinary quarter/emoji integer quantization");
    ui::StyledGlyphInstance[2] decorated; ui::StyledGlyphOp[2] operations;
    ui::StyledGlyphLineInfo prepared=scene.prepare_styled_line_glyphs_for_renderer(context,styled,decorated[..],operations[..],10.375f,10,30)!!;
    checks::check(prepared.instances==2 && prepared.operations==2 && decorated[0].instance.placement.phase.x==1 &&
        !decorated[1].instance.placement.phase.x && decorated[1].instance.placement.device_x==30 && decorated[1].instance.paint==ui::GlyphPaintPolicy.EMOJI,
        "Native styled preparation copies source-independent whole-pixel emoji policy alongside ordinary foreground");
    styled.release()!!; line.release()!!; service.close()!!; system.close()!!; file.release()!!; fonts.close()!!;
    checks::check(dw::live_objects==live,"Both copied native packets release every source font/line/DirectWrite owner");
    scene.glyph_line(plain[..],{1,0,0,0.2f},0.5f)!!;
    checks::check(scene.count==2 && scene.quads[0].r==1 && scene.quads[0].a==0.1f && !scene.quads[1].r && !scene.quads[1].g && !scene.quads[1].b && scene.quads[1].a==0.5f,
        "Native A8 ordinary glyph paints red at foreground alpha while no-COLR emoji paints opaque black ink times element opacity");
    scene.reset(); scene.styled_glyph_line(decorated[..],operations[..],0.5f)!!;
    checks::check(scene.count==2 && scene.quads[0].r==1 && scene.quads[0].a==0.1f && !scene.quads[1].r && scene.quads[1].a==0.5f,
        "Native retained styled packet uses identical black fallback after all source owners close");
    io::printn("Emoji V287 native actual NOCOLOR, mixed foreground/opacity, phase/scale and copied lifetime checks passed");
}

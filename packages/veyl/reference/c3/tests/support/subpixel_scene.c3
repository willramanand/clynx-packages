module subpixel_scene_probe_checks;
import text @public, ui, image, glyph_snapshot_checks, glyph_raster_probe_checks, text::backend @public, std::io;
alias checks=module glyph_snapshot_checks;
fn void run() @noinline
{
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    glyph_raster_probe_checks::reset(); text::TextSystem system; system.init()!!;
    text::TextLine line=system.layout_line("m",20,system.font_id(text::font("GPUI-C3-MetricsProbe")!!)!!)!!;
    ui::GlyphInstance[8] instances;
    ui::GlyphRenderContext context={true,true,ui::GlyphTextRenderingMode.SUBPIXEL,false,true};
    checks::check(context.raster_mode()!!==text::GlyphRasterMode.SUBPIXEL,"Explicit SUBPIXEL overrides system grayscale recommendation");
    ui::GlyphLineInfo info=scene.prepare_line_glyphs_for_renderer(context,line,instances[..],10,10)!!;
    checks::check(info.instances>0 && scene.atlas.glyph_sprite_info(instances[0].sprite)!!.options.mode==text::GlyphRasterMode.SUBPIXEL,
        "Enabled policy routes actual physical raster extraction through the distinct SUBPIXEL cache key");
    uint fills=backend::raster_fills; text::GlyphSprite rgb=instances[0].sprite; context.supported=false;
    (void)scene.prepare_line_glyphs_for_renderer(context,line,instances[..],10,10)!!;
    checks::check(backend::raster_fills>fills && instances[0].sprite.index!=rgb.index && scene.atlas.glyph_sprite_info(instances[0].sprite)!!.options.mode==text::GlyphRasterMode.OUTLINE,
        "Backend-disabled fallback actually rerasterizes grayscale with separate identity instead of averaging existing RGB");
    fills=backend::raster_fills; (void)scene.prepare_line_glyphs_for_renderer(context,line,instances[..],10,10)!!;
    checks::check(backend::raster_fills==fills,"Repeated disabled-backend preparation reuses the grayscale cache");
    context.supported=true; context.settings_available=false;
    checks::check(context.raster_mode()!!==text::GlyphRasterMode.OUTLINE,"Unavailable native gamma settings choose grayscale");
    context.settings_available=true; context.mode=ui::GlyphTextRenderingMode.PLATFORM_DEFAULT;
    checks::check(context.raster_mode()!!==text::GlyphRasterMode.OUTLINE,"Platform default follows the system grayscale recommendation");
    context.system_recommended=true; context.opaque=false;
    checks::check(context.raster_mode()!!==text::GlyphRasterMode.OUTLINE,"Transparent target chooses grayscale");
    text::WindowTextSystem service; service.init(&system)!!;
    text::TextRun[1] styles={{.length=2,.font=text::font("GPUI-C3-WrapProbe")!!,.color={0.2f,0.4f,0.6f,1}}};
    text::StyledTextLine styled=service.shape_line("AB",20,styles[..])!!;
    text::TextLine original=styled.layout()!!; (void)original.shaped_counts()!!;
    text::TextLineData* data=text::line_resource(original)!!;
    backend::RichProbe* probe=data.layout.state; probe.shape_glyphs[1].is_emoji=true;
    context={true,true,ui::GlyphTextRenderingMode.SUBPIXEL,false,true};
    (void)scene.prepare_line_glyphs_for_renderer(context,original,instances[..],10.375f,10)!!;
    checks::check(scene.atlas.glyph_sprite_info(instances[0].sprite)!!.raster.kind==text::GlyphRasterKind.SUBPIXEL &&
        instances[0].paint==ui::GlyphPaintPolicy.FOREGROUND && instances[0].placement.phase.x==1 &&
        instances[1].paint==ui::GlyphPaintPolicy.EMOJI && !instances[1].placement.phase.x &&
        scene.atlas.glyph_sprite_info(instances[1].sprite)!!.options.mode==text::GlyphRasterMode.EMOJI,
        "Per-glyph emoji classification selects COLR independently of shared monochrome physical font flags");
    (void)scene.prepare_line_glyphs(original,instances[..],10.375f,10,1,text::GlyphRasterMode.PREFER_COLR)!!;
    checks::check(instances[1].paint==ui::GlyphPaintPolicy.FOREGROUND && instances[1].placement.phase.x==1,
        "Explicit raw COLR request retains ordinary phase and foreground semantics even for classified emoji");
    ui::StyledGlyphInstance[8] decorated; ui::StyledGlyphOp[16] operations;
    ui::StyledGlyphLineInfo styled_info=scene.prepare_styled_line_glyphs_for_renderer(context,styled,decorated[..],operations[..],10.375f,10,30)!!;
    checks::check(styled_info.instances==2 && scene.atlas.glyph_sprite_info(decorated[0].instance.sprite)!!.raster.kind==text::GlyphRasterKind.SUBPIXEL &&
        decorated[0].instance.placement.phase.x==1 && !decorated[1].instance.placement.phase.x &&
        decorated[1].instance.paint==ui::GlyphPaintPolicy.EMOJI && scene.atlas.glyph_sprite_info(decorated[1].instance.sprite)!!.options.mode==text::GlyphRasterMode.EMOJI,
        "Styled preparation accepts RGB and COLR branches in one atomic batch");
    context.supported=false;
    (void)scene.prepare_styled_line_glyphs_for_renderer(context,styled,decorated[..],operations[..],10,10,30)!!;
    checks::check(scene.atlas.glyph_sprite_info(decorated[0].instance.sprite)!!.options.mode==text::GlyphRasterMode.OUTLINE &&
        scene.atlas.glyph_sprite_info(decorated[1].instance.sprite)!!.options.mode==text::GlyphRasterMode.EMOJI,
        "Styled grayscale fallback rerasterizes text while retaining per-glyph emoji color preference");
    context.supported=true;
    styled_info=scene.prepare_styled_line_glyphs_for_renderer(context,styled,decorated[..],operations[..],10,10,30)!!;
    styled.release()!!; original.release()!!; service.close()!!;
    scene.reset(); scene.styled_glyph_line(decorated[:styled_info.instances],operations[:styled_info.operations])!!;
    image::Run emoji=text::glyph_sprite_resource(&scene.atlas,decorated[1].instance.sprite)!!.emoji_tile;
    sz first=((sz)emoji.y*image::WIDTH+emoji.x)*4;
    sz overlap=((sz)(emoji.y+2)*image::WIDTH+emoji.x+2)*4;
    checks::check(scene.count==2 && scene.quads[0].image_mode==7 && scene.quads[1].image_mode==1 && scene.quads[1].a==1 &&
        scene.images.pixels[first]==255 && !scene.images.pixels[first+1] && !scene.images.pixels[first+2] && scene.images.pixels[first+3]==17 &&
        scene.images.pixels[overlap]==126 && scene.images.pixels[overlap+1]==120 && !scene.images.pixels[overlap+2] && scene.images.pixels[overlap+3]==93,
        "Copied styled RGB plus one COLR group preserves independently calculated linear red/green/current-black overlap after source closure");
    line.release()!!; system.close()!!;
    io::printn("Subpixel Scene policy grayscale reraster and distinct cache checks passed");
}

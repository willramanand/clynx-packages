// CPU/offscreen native no-COLR fallback and retained renderer policy oracle.
// Source contract: pinned GPUI window.rs::paint_emoji / direct_write.rs no-COLR
// BGRA black coverage; Zed Industries, Apache-2.0. No native window or GPU.
module native_emoji_glyph_checks;
import text @public, ui, platform::windows::dwrite @public, font_fixture, glyph_snapshot_checks, std::io;
alias checks=module glyph_snapshot_checks;
alias dw=module platform::windows::dwrite;
fn void run() @noinline
{
    recovery();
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
    checks::check(info.raster.kind==text::GlyphRasterKind.OUTLINE && info.options.mode==text::GlyphRasterMode.EMOJI && !info.options.phase.x,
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

// Independent failure injector: native objects and the original-glyph SDK A8
// oracle remain real; no production collection/extraction helper computes it.
enum RecoveryProbe { NONE, QUERY_REF, TRANSLATE_REF, ABSENT, NEXT, CURRENT, ANALYSIS_REF, BOUNDS, ALPHA, SKIP_ALL, SKIP_ONE, HUGE, MANY }
dw::GlyphRasterApi recovery_api;
RecoveryProbe recovery_probe;
uint recovery_queries,recovery_analyses,recovery_bounds,recovery_alphas,recovery_next,recovery_current,recovery_original,recovery_live;
bool recovery_fault,recovery_mono_fails;
dw::NativeColorRun1 recovery_layer;
alias RecoveryRecommend=fn int(dw::Object*,float,float,float,dw::Matrix*,int,uint,uint,dw::Object*,uint*,uint*);
alias RecoveryAnalyse=fn int(dw::Object*,dw::GlyphRun*,dw::Matrix*,uint,uint,uint,uint,float,float,dw::Object**);
fn int recovery_query(dw::Object* source,dw::Guid* guid,dw::Object** output)
{
    int status=recovery_api.query(source,guid,output);
    if (++recovery_queries==2 && recovery_probe==RecoveryProbe.QUERY_REF) { recovery_fault=true; return -2147467259; }
    return status;
}
fn int recovery_translate(dw::Object* factory,dw::NativePoint origin,dw::GlyphRun* run,dw::GlyphDescription* description,uint formats,uint measuring,dw::Matrix* transform,uint palette,dw::Object** output)
{
    if (recovery_probe==RecoveryProbe.ABSENT) { recovery_fault=true; *output=null; return dw::COLOR_ABSENT; }
    int status=recovery_api.translate(factory,origin,run,description,formats,measuring,transform,palette,output);
    if (recovery_probe==RecoveryProbe.TRANSLATE_REF) { recovery_fault=true; return -2147467259; }
    return status;
}
fn int recovery_analyse(dw::Object* factory,dw::GlyphRun* run,dw::Matrix* transform,uint mode,uint measuring,uint fit,uint antialias,float x,float y,dw::Object** output)
{
    recovery_analyses++;
    if (recovery_fault)
    {
        recovery_original++;
        checks::check(recovery_original==1 && run.count==1 && run.indices[0]==2 && !x && !y && antialias==1 && dw::live_objects==recovery_live+1,
            "Recovery retries original physical glyph once at phase0 after every partial color object closes");
    }
    int status=recovery_api.analyse(factory,run,transform,mode,measuring,fit,antialias,x,y,output);
    if ((!recovery_fault && recovery_probe==RecoveryProbe.ANALYSIS_REF && recovery_analyses==2) || (recovery_fault && recovery_mono_fails))
    { recovery_fault=true; return -2147467259; }
    return status;
}
fn int recovery_bound(dw::Object* analysis,uint kind,dw::Rect* output)
{
    int status=recovery_api.bounds(analysis,kind,output); recovery_bounds++;
    if (!recovery_fault && recovery_probe==RecoveryProbe.BOUNDS && recovery_bounds==2) { recovery_fault=true; return -2147467259; }
    if (recovery_probe==RecoveryProbe.HUGE) { output.right=output.left+2049; output.bottom=output.top+1; }
    return status;
}
fn int recovery_alpha(dw::Object* analysis,uint kind,dw::Rect* rect,char* output,uint length)
{
    int status=recovery_api.alpha(analysis,kind,rect,output,length); recovery_alphas++;
    if (!recovery_fault && recovery_probe==RecoveryProbe.ALPHA && recovery_alphas==2) { recovery_fault=true; return -2147467259; }
    return status;
}
fn int recovery_move(dw::Object* enumerator,int* output)
{
    recovery_next++;
    if (recovery_probe==RecoveryProbe.MANY) { *output=1; return 0; }
    int status=recovery_api.next(enumerator,output);
    if (recovery_probe==RecoveryProbe.NEXT && recovery_next==2) { recovery_fault=true; return -2147467259; }
    return status;
}
fn int recovery_get(dw::Object* enumerator,dw::NativeColorRun1** output)
{
    recovery_current++;
    if (recovery_probe==RecoveryProbe.MANY && recovery_current>1) { *output=&recovery_layer; return 0; }
    int status=recovery_api.current(enumerator,output);
    if (recovery_probe==RecoveryProbe.CURRENT && recovery_current==2) { recovery_fault=true; return -2147467259; }
    if (status>=0 && *output)
    {
        recovery_layer=**output;
        if (recovery_probe==RecoveryProbe.SKIP_ALL || (recovery_probe==RecoveryProbe.SKIP_ONE && recovery_current==1))
        { recovery_layer.format=8; *output=&recovery_layer; if (recovery_probe==RecoveryProbe.SKIP_ALL) recovery_fault=true; }
    }
    return status;
}
fn void recovery_reset(RecoveryProbe probe,bool mono_fails=false)
{
    recovery_probe=probe; recovery_fault=false; recovery_mono_fails=mono_fails;
    recovery_queries=recovery_analyses=recovery_bounds=recovery_alphas=recovery_next=recovery_current=recovery_original=0;
    recovery_live=dw::live_objects;
}
fn void recovery() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!; text::FontFile file=text::font_bytes(&fonts,font_fixture::COLOR[..])!!;
    text::TextSystem system; system.init()!!;
    text::TextLine line=system.layout_line("A B",20,system.font_id(file.select("GPUI-C3-ColorFont")!!.with_features(text::disable_ligatures())!!)!!)!!;
    text::ShapedRun[1] runs; (void)line.copy_shaped_runs(0,runs[..])!!; text::ShapedFontId font=runs[0].font;
    dw::Layout* native=text::line_resource(line)!!.layout.state;
    // Direct native SDK slots independently supply original glyph2 A8 bytes.
    dw::Object* factory; dw::Object* analysis;
    checks::check(dw::acquired(((dw::QueryObject)native.factory.table[0])(native.factory,&dw::raster_factory3_guid,&factory),factory),"Recovery oracle opens scoped native Factory3");
    dw::Object* face=native.shaped.faces[font.index].face; uint mode,fit;
    checks::check(((RecoveryRecommend)face.table[44])(face,20,96,96,null,0,0,0,null,&mode,&fit)>=0,"Recovery oracle independently recommends native raster mode");
    if (mode==6) mode=5;
    ushort glyph=2; float advance; dw::GlyphOffset offset;
    dw::GlyphRun run={.face=face,.size=20,.count=1,.indices=&glyph,.advances=&advance,.offsets=&offset};
    checks::check(dw::acquired(((RecoveryAnalyse)factory.table[31])(factory,&run,null,mode,0,fit,1,0,0,&analysis),analysis),"Recovery oracle directly analyses original monochrome glyph");
    dw::Rect rect; checks::check(((dw::AlphaBounds)analysis.table[3])(analysis,0,&rect)>=0,"Recovery oracle independently obtains A8 bounds");
    uint bytes=(uint)(rect.right-rect.left)*(uint)(rect.bottom-rect.top); char[4096] expected;
    checks::check(bytes>0 && bytes<expected.len && ((dw::Alpha)analysis.table[4])(analysis,0,&rect,&expected[0],bytes)>=0,"Recovery oracle extracts original A8 pixels directly");
    dw::release(&analysis); dw::release(&factory);
    recovery_api=dw::glyph_raster_api; defer dw::glyph_raster_api=recovery_api;
    dw::glyph_raster_api={&recovery_query,recovery_api.recommend,&recovery_analyse,&recovery_translate,&recovery_move,&recovery_get,&recovery_bound,&recovery_alpha};
    text::GlyphRasterOptions options=text::glyph_raster_options(20); options.mode=text::GlyphRasterMode.EMOJI;
    char[4096] masks; text::GlyphRasterLayer[4] layers;
    RecoveryProbe[10] probes={RecoveryProbe.QUERY_REF,RecoveryProbe.TRANSLATE_REF,RecoveryProbe.ABSENT,RecoveryProbe.NEXT,RecoveryProbe.CURRENT,RecoveryProbe.ANALYSIS_REF,RecoveryProbe.BOUNDS,RecoveryProbe.ALPHA,RecoveryProbe.SKIP_ALL,RecoveryProbe.NONE};
    foreach (probe : probes)
    {
        for (uint pixels=0;pixels<2;pixels++)
        {
            if (!pixels && probe==RecoveryProbe.ALPHA) continue;
            recovery_reset(probe);
            text::GlyphRasterInfo info=pixels ? line.rasterize_shaped_glyph(font,{2},options,masks[..],layers[..])!! : line.shaped_glyph_raster_info(font,{2},options)!!;
            checks::check(dw::live_objects==recovery_live && (!pixels ? !recovery_alphas : true),"Color success/failure metadata and pixel paths balance every native reference");
            if (probe==RecoveryProbe.NONE) { checks::check(info.kind==text::GlyphRasterKind.COLR && info.layers==3 && !recovery_original,"Successful emoji preserves ordered COLR planes without monochrome retry"); continue; }
            checks::check(info.kind==text::GlyphRasterKind.OUTLINE && info.layers==1 && info.mask_bytes==bytes && info.bounds.x==rect.left && info.bounds.y==rect.top && recovery_original==1,
                "Every recoverable color failure publishes the original glyph A8 bounds and one foreground plane");
            if (pixels) for (uint i=0;i<bytes;i++) checks::check(masks[i]==expected[i],"Recovered A8 bytes equal independent native original-glyph extraction");
        }
    }
    recovery_reset(RecoveryProbe.SKIP_ONE);
    text::GlyphRasterInfo mixed=line.rasterize_shaped_glyph(font,{2},options,masks[..],layers[..])!!;
    checks::check(mixed.kind==text::GlyphRasterKind.COLR && mixed.layers==2 && recovery_analyses==2 && !recovery_original && dw::live_objects==recovery_live,"NonCOLR plane is skipped while surviving COLR planes remain ordered");
    RecoveryProbe[2] limits={RecoveryProbe.HUGE,RecoveryProbe.MANY};
    foreach (probe : limits)
    {
        recovery_reset(probe);
        checks::check(checks::@fault_is(line.shaped_glyph_raster_info(font,{2},options),text::TEXT_FULL) && !recovery_original && dw::live_objects==recovery_live,"C3 pixel/layer admission bounds propagate FULL without monochrome retry");
    }
    recovery_reset(RecoveryProbe.ALPHA,true); foreach (&byte : masks) *byte=0xa5; layers[0].offset=777;
    checks::check(checks::@fault_is(line.rasterize_shaped_glyph(font,{2},options,masks[..],layers[..]),text::TEXT_FAILED) && recovery_original==1 && layers[0].offset==777 && dw::live_objects==recovery_live,"Failed original monochrome retry retires its partial returned reference and publishes no metadata");
    foreach (byte : masks) checks::check(byte==0xa5,"Failed monochrome retry publishes none of the partially extracted color pixels");
    // Raw requests preserve their color-error behavior under the same injector.
    recovery_reset(RecoveryProbe.ALPHA); options.mode=text::GlyphRasterMode.PREFER_COLR;
    checks::check(checks::@fault_is(line.rasterize_shaped_glyph(font,{2},options,masks[..],layers[..]),text::TEXT_FAILED) && !recovery_original && dw::live_objects==recovery_live,"Explicit raw COLR extraction still reports alpha failures without recovery");
    options.mode=text::GlyphRasterMode.EMOJI; options.phase.x=1; recovery_reset(RecoveryProbe.NONE);
    checks::check(checks::@fault_is(line.shaped_glyph_raster_info(font,{2},options),text::INVALID_TEXT) && !recovery_queries,"Renderer recovery rejects nonzero public phase before native calls");
    // Stage an ordinary glyph before a later emoji fails both color and mono.
    // Neither the line cache nor destination Atlas/Scene/caller packet commits.
    text::TextLine batch=system.layout_line("BA",20,system.font_id(file.select("GPUI-C3-ColorFont")!!.with_features(text::disable_ligatures())!!)!!)!!;
    checks::check(batch.shaped_counts()!!.glyphs==2,"Recovery transaction fixture requests retained shaping before native inspection");
    text::TextLineData* data=text::line_resource(batch)!!; dw::Layout* batch_native=data.layout.state;
    checks::check(batch_native.shaped.counts.glyphs==2,"Recovery transaction fixture retains two distinct physical glyphs");
    batch_native.shaped.glyphs[0].is_emoji=false; batch_native.shaped.glyphs[1].is_emoji=true;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    ui::GlyphInstance[2] instances; instances[0].placement.device_x=777; instances[1].placement.device_x=778;
    scene.quads[0].x=779; scene.atlas.pixels[0]=0xa5;
    recovery_reset(RecoveryProbe.TRANSLATE_REF,true);
    checks::check(checks::@fault_is(scene.prepare_line_glyphs(batch,instances[..],0,0,1,text::GlyphRasterMode.OUTLINE,0,true),text::TEXT_FAILED) && recovery_original==1 &&
        !data.rasters && !scene.atlas.glyphs.count && !scene.atlas.glyphs.layer_count && scene.atlas.x==1 && scene.atlas.y==1 && !scene.count &&
        scene.quads[0].x==779 && scene.atlas.pixels[0]==0xa5 && instances[0].placement.device_x==777 && instances[1].placement.device_x==778 && dw::live_objects==recovery_live,
        "Late failed emoji retry rolls back pending ordinary cache, Atlas pixels/entries, Scene and both caller instances");
    recovery_reset(RecoveryProbe.TRANSLATE_REF);
    (void)scene.prepare_line_glyphs(batch,instances[..],0,0,1,text::GlyphRasterMode.OUTLINE,0,true)!!;
    checks::check(data.rasters && data.rasters.count==2 && scene.atlas.glyphs.count==2 && instances[1].paint==ui::GlyphPaintPolicy.EMOJI &&
        scene.atlas.glyph_sprite_info(instances[1].sprite)!!.options.mode==text::GlyphRasterMode.EMOJI && recovery_original==1 && dw::live_objects==recovery_live,
        "Successful bounded recovery commits both distinct immutable cache packets and destination sprites together");
    batch.release()!!;
    line.release()!!; system.close()!!; file.release()!!; fonts.close()!!;
    checks::check(dw::live_objects==baseline,"Recovery oracle and every failure path close all source/native owners");
    io::printn("Emoji V294 native color failure recovery, original-glyph SDK pixels, partial refs, skip planes and bounded retry checks passed");
}

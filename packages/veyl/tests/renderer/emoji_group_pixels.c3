// Independent SDK A8/COLR + double precision source-over oracle for V295.
// Deliberate C3 linear composition, followed by encoded straight RGBA storage.
module emoji_group_pixel_checks;
import emoji_group_checks, native_glyph_raster_checks @public, font_fixture, text @public, ui, image, gpu @public, render::color, platform::windows::dwrite @public, std::math, std::io;
alias oracle=module native_glyph_raster_checks;
alias checks=module emoji_group_checks;
const W=80; const H=64;
uint comparisons,mismatches,maximum_error,overlaps,frames;
fn double encode(double v) => v<=0.0031308 ? v*12.92 : 1.055*math::pow(v,1.0/2.4)-0.055;
fn double decode(double v) => v<=0.04045 ? v/12.92 : math::pow((v+0.055)/1.055,2.4);
fn double unorm(double v) => math::round(math::clamp(v,0.0,1.0)*255)/255;
fn double quantized(double v) => decode(unorm(encode(v)));
fn void? frame(gpu::Offscreen* device,uint sample,float scale)
{
    uint baseline=platform::windows::dwrite::live_objects;
    text::FontRegistry fonts; fonts.init()!; text::FontFile file=text::font_bytes(&fonts,font_fixture::COLOR[..])!;
    text::Font font=file.select("GPUI-C3-ColorFont")!; text::TextSystem system; system.init()!;
    text::TextLine line=system.layout_line("A",17.5f,system.font_id(font)!)!;
    text::ShapedRun[1] runs; text::ShapedGlyph[1] glyphs;
    checks::check(line.copy_shaped_runs(0,runs[..])! ==1 && line.copy_shaped_glyphs(0,glyphs[..])! ==1,"Authored COLR shapes one physical glyph");
    text::GlyphRasterOptions options=text::glyph_raster_options(17.5f,scale); options.mode=text::GlyphRasterMode.PREFER_COLR; options.palette=sample%2;
    oracle::Oracle* source=mem::new(oracle::Oracle); defer mem::free(source);
    oracle::oracle(line,runs[0].font,(ushort)glyphs[0].id.value,options,source);
    checks::check(source.info.kind==text::GlyphRasterKind.COLR && source.info.layers>1,"Independent SDK supplies ordered authored COLR planes");
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!;
    ui::GlyphInstance[1] instances; ui::GlyphLineInfo prepared=scene.prepare_line_glyphs(line,instances[..],20,10,scale,text::GlyphRasterMode.EMOJI,options.palette)!;
    checks::check(prepared.instances==1 && instances[0].paint==ui::GlyphPaintPolicy.EMOJI && !instances[0].placement.phase.x,"Actual line preparation selects phase0 paint_emoji policy");
    line.release()!; system.close()!; file.release()!; fonts.close()!;
    checks::check(platform::windows::dwrite::live_objects==baseline,"All native/font/line owners close before copied bitmap composition");
    text::SubpixelSettings settings;
    if(sample>=2) settings={{0.14805441599384853f,-0.8945945098039215f,1.4759080107650904f,-0.32466823529411765f},9,true,0.625f};
    float opacity=sample%2 ? 0.5f : 0.7f; bool clipped=sample%2!=0;
    ui::Color foreground={0.9f,0.2f,0.4f,0.1f};
    ui::StyledGlyphInstance[1] styled={{instances[0],foreground}}; ui::StyledGlyphOp[1] ops={{.kind=ui::StyledGlyphOpKind.GLYPH,.glyph=0}};
    if(clipped) { scene.@clip({25,12,30,30}) { scene.styled_glyph_line(styled[..],ops[..],opacity,settings)!; }!; }
    else { scene.glyph_line(instances[..],foreground,opacity,settings)!; }
    checks::check(scene.count==1 && scene.quads[0].image_mode==1 && scene.quads[0].a==opacity,"Plain/styled selected emoji uses ordinary polychrome pipeline and one group opacity");
    image::Run tile=text::glyph_sprite_resource(&scene.atlas,instances[0].sprite)!.emoji_tile;
    ui::GlyphPlacement at=instances[0].placement; text::GlyphRasterBounds b=source.info.bounds;
    double[4] gamma;
    if(sample>=2) gamma={0.14805441599384853,-0.8945945098039215,1.4759080107650904,-0.32466823529411765};
    ui::Color background=sample%2 ? (ui::Color){0.3f,0.2f,0.1f,0.4f} : (ui::Color){0.01f,0.02f,0.03f,1};
    char[] expected=mem::new_array(char,W*H*4); defer mem::free(expected);
    for(uint p=0;p<W*H;p++)
    { expected[p*4]=(char)math::round(encode(background.r)*255); expected[p*4+1]=(char)math::round(encode(background.g)*255); expected[p*4+2]=(char)math::round(encode(background.b)*255); expected[p*4+3]=(char)math::round(background.a*255); }
    for(uint y=0;y<b.height;y++) for(uint x=0;x<b.width;x++)
    {
        double[3] rgb; double a=0; uint covered=0;
        int px=b.x+(int)x; int py=b.y+(int)y;
        foreach(layer:source.layers[:source.info.layers])
        {
            if(px<layer.bounds.x || py<layer.bounds.y || px>=layer.bounds.x+(int)layer.bounds.width || py>=layer.bounds.y+(int)layer.bounds.height) continue;
            uint raw=source.masks[layer.offset+(uint)(py-layer.bounds.y)*layer.bounds.width+(uint)(px-layer.bounds.x)];
            ui::Color ink=layer.foreground ? (ui::Color){0,0,0,1} : layer.color;
            double brightness=0.30*encode(ink.r)+0.59*encode(ink.g)+0.11*encode(ink.b);
            double alpha=checks::oracle_alpha((double)raw/255,brightness,ink.a,gamma,sample>=2 ? 0.625 : 0);
            rgb[0]=ink.r*alpha+rgb[0]*(1-alpha); rgb[1]=ink.g*alpha+rgb[1]*(1-alpha); rgb[2]=ink.b*alpha+rgb[2]*(1-alpha); a=alpha+a*(1-alpha); if(alpha>0) covered++;
        }
        if(covered>1) overlaps++;
        double[3] straight; foreach(c,v:rgb) straight[c]=a>0 ? v/a : 0;
        sz t=((sz)(tile.y+y)*image::WIDTH+tile.x+x)*4;
        foreach(c,v:straight) checks::check(math::abs((int)scene.images.pixels[t+c]-(int)math::round(unorm(encode(v))*255))<=1,"Derived atlas RGB matches independent SDK+linear source-over oracle");
        checks::check(math::abs((int)scene.images.pixels[t+3]-(int)math::round(unorm(a)*255))<=1,"Derived atlas alpha matches independent source-over before element opacity");
        px+=at.device_x; py+=at.device_y;
        if(px<0 || py<0 || px>=W || py>=H || (clipped && (px<25 || py<12 || px>=55 || py>=42))) continue;
        sz p=((sz)py*W+(uint)px)*4; double alpha=unorm(a)*opacity;
        double[3] bg={quantized(background.r),quantized(background.g),quantized(background.b)};
        foreach(c,v:straight) expected[p+c]=(char)math::round(unorm(encode(quantized(v)*alpha+bg[c]*(1-alpha)))*255);
        expected[p+3]=(char)math::round(unorm(alpha+unorm(background.a)*(1-alpha))*255);
    }
    char[] actual=mem::new_array(char,W*H*4); defer mem::free(actual);
    device.capture(scene.paint(),actual,scene.atlas.data(),scene.images.data()!,background)!;
    foreach(i,v:expected)
    {
        uint error=(uint)math::abs((int)actual[i]-(int)v); comparisons++; maximum_error=math::max(maximum_error,error);
        if(error>2) { if(mismatches<5) io::eprintfn("Emoji frame%d channel%d actual%d expected%d",frames,i,actual[i],v); mismatches++; }
    }
    frames++;
}
fn void? run(gpu::PixelBackend selected={})
{
    selected.disable_subpixel=true;
    checks::run(); gpu::Offscreen device; gpu::open_offscreen_backend(&device,W,H,selected)!; defer device.close()!!;
    float[2] scales={1,1.25f}; foreach(scale:scales) for(uint sample=0;sample<4;sample++) frame(&device,sample,scale)!;
    checks::check(overlaps>0 && !mismatches,"Authored native COLR overlaps exercise opacity-once group GPU result");
    io::printfn("Emoji V295 GPU: %d frames, %d channel comparisons, %d mismatches, max%d/255, %d overlapping samples; independent SDK planes + double linear group oracle,2palettes/2scales, gamma/contrast, current-black/palette alpha, plain/styled clip, owners closed",frames,comparisons,mismatches,maximum_error,overlaps);
}

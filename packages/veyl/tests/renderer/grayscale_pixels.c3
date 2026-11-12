// Independent SDK coverage + double scalar oracle. GPUI Apache-2.0;
// polynomial adapted upstream from Microsoft Terminal dwrite.cpp (MIT).
module grayscale_pixel_checks;
import grayscale_checks, native_glyph_raster_checks @public, font_fixture, text @public, ui, gpu @public, wgpu::raw @public, render::color, platform::windows::dwrite @public, std::math, std::io;
alias oracle=module native_glyph_raster_checks;
alias scalar=module grayscale_checks;
alias dw=module platform::windows::dwrite;
const W=80;const H=64;
wgpu::raw::WGPUBackendType selected_backend;
uint frames,comparisons,mismatches,maximum_error,fractional;
fn float quantize(float value)
{return (float)scalar::decode(math::round(math::clamp(scalar::encode(value),0.0,1.0)*255)/255);}
fn color::Linear blend(color::Linear dest,color::Linear ink,double alpha)
{return {quantize((float)(ink.r*alpha+dest.r*(1-alpha))),quantize((float)(ink.g*alpha+dest.g*(1-alpha))),quantize((float)(ink.b*alpha+dest.b*(1-alpha))),(float)(math::round((alpha+dest.a*(1-alpha))*255)/255)};}
fn void compare(char[] bytes,color::Linear[] expected)
{
    foreach(p,pixel:expected)
    {
        double[4] values={scalar::encode(pixel.r),scalar::encode(pixel.g),scalar::encode(pixel.b),pixel.a};
        foreach(c,v:values)
        {
            int target=(int)math::round(math::clamp(v,0.0,1.0)*255);
            uint error=(uint)math::abs((int)bytes[p*4+c]-target);comparisons++;maximum_error=math::max(maximum_error,error);
            if(error>2){if(mismatches<5)io::eprintfn("Grayscale frame%d pixel%d channel%d actual%d expected%d",frames,p,c,bytes[p*4+c],target);mismatches++;}
        }
    }
}
fn void? frame(gpu::Offscreen* device,uint sample,uint phase,float scale)
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts;fonts.init()!;text::FontFile file=text::font_bytes(&fonts,font_fixture::COLOR[..])!;
    text::Font font=file.select("GPUI-C3-ColorFont")!;text::TextSystem system;system.init()!;
    text::TextLine line=system.layout_line("A",17.5f,system.font_id(font)!)!;
    text::ShapedRun[1] runs;text::ShapedGlyph[1] glyphs;
    scalar::check(line.copy_shaped_runs(0,runs[..])! ==1 && line.copy_shaped_glyphs(0,glyphs[..])! ==1,"Authored glyph shapes one physical run");
    text::GlyphRasterOptions options=text::glyph_raster_options(17.5f,scale);options.phase.x=phase;
    options.mode=sample>=2 ? text::GlyphRasterMode.PREFER_COLR : text::GlyphRasterMode.OUTLINE;options.palette=sample%2;
    oracle::Oracle* source=mem::new(oracle::Oracle);defer mem::free(source);
    oracle::oracle(line,runs[0].font,(ushort)glyphs[0].id.value,options,source);
    scalar::check(source.info.layers>0 && (sample<2 || source.info.kind==text::GlyphRasterKind.COLR),"SDK supplies actual A8 or successful ordered COLR planes");
    text::GlyphRasterRegistry registry;registry.init()!;
    text::GlyphRasterSnapshot snapshot=line.snapshot_shaped_glyph(&registry,runs[0].font,glyphs[0].id,options)!;
    ui::Scene* scene=mem::new(ui::Scene);defer mem::free(scene);scene.reset_text()!;
    text::GlyphSprite sprite=scene.atlas.prepare_glyph(snapshot)!;
    snapshot.release()!;registry.close()!;line.release()!;system.close()!;file.release()!;fonts.close()!;
    scalar::check(dw::live_objects==baseline,"All font/layout/native/snapshot owners close before glyph paint and GPU upload");
    // Coefficients are literal independent gamma1.8 anchors, not factory output.
    text::SubpixelSettings settings={{0.14805441599384853f,-0.8945945098039215f,1.4759080107650904f,-0.32466823529411765f},9,true,sample%2 ? 0.6f : 1};
    color::Linear ink=sample%2 ? (color::Linear){(float)scalar::decode(0.2),(float)scalar::decode(0.3),(float)scalar::decode(0.4),0.35f} : (color::Linear){0.8f,0.7f,0.6f,0.4f};
    float opacity=sample%2 ? 0.55f : 1;bool clip=sample%2!=0;
    ui::GlyphPlacement at={20,30,{phase,0},scale};
    if(clip){scene.@clip({22,12,35,30}){scene.glyph_sprite(sprite,at,ink,opacity,settings)!;}!;}
    else{scene.glyph_sprite(sprite,at,ink,opacity,settings)!;}
    foreach(q:scene.paint())scalar::check(q.image_mode==8 && q.gradient_x==settings.grayscale_contrast && !q.gradient_y,"Copied A8/COLR emits normal-pipeline grayscale payload with independent contrast");
    color::Linear background=sample%2 ? (color::Linear){0.8f,0.7f,0.6f,0.43f} : (color::Linear){0.01f,0.03f,0.05f,1};
    color::Linear[] expected=mem::new_array(color::Linear,W*H);defer mem::free(expected);
    foreach(&pixel:expected)*pixel={quantize(background.r),quantize(background.g),quantize(background.b),(float)(math::round(background.a*255)/255)};
    double[4] gamma={0.14805441599384853,-0.8945945098039215,1.4759080107650904,-0.32466823529411765};
    foreach(layer:source.layers[:source.info.layers])
    {
        color::Linear resolved=layer.foreground ? ink : layer.color;resolved.a*=opacity;
        for(uint y=0;y<layer.bounds.height;y++)for(uint x=0;x<layer.bounds.width;x++)
        {
            int px=at.device_x+layer.bounds.x+(int)x;int py=at.device_y+layer.bounds.y+(int)y;
            if(px<0 || py<0 || px>=W || py>=H || (clip && (px<22 || px>=57 || py<12 || py>=42)))continue;
            char coverage=source.masks[layer.offset+y*layer.bounds.width+x];if(coverage>0 && coverage<255)fractional++;
            double a=scalar::alpha(coverage/255.0,resolved,gamma,settings.grayscale_contrast);
            expected[py*W+px]=blend(expected[py*W+px],resolved,a);
        }
    }
    char[] bytes=mem::new_array(char,W*H*4);defer mem::free(bytes);
    device.capture(scene.paint(),bytes,scene.atlas.data(),{},background)!;compare(bytes,expected);frames++;
    // Same retained Atlas and placement; identity settings do not rasterize again.
    scene.reset();scene.glyph_sprite(sprite,at,ink,opacity)!;
    foreach(q:scene.paint())scalar::check(q.image_mode==0,"Unavailable/identity settings retain raw A8 glyph coverage");
}
fn void? synthetic(gpu::Offscreen* device)
{
    char[] atlas=mem::new_array(char,text::WIDTH*text::HEIGHT);defer mem::free(atlas);atlas[0]=255;atlas[1]=128;
    char[] bytes=mem::new_array(char,W*H*4);defer mem::free(bytes);
    text::SubpixelSettings settings={.gamma_ratios={0,0,0,4}};
    gpu::Quad[1] quads={scalar::quad({1,1,1,0.2f},settings)};
    device.capture(quads[..],bytes,atlas)!;
    double a=scalar::alpha(128.0/255,{1,1,1,0.2f},{0,0,0,4},0);
    scalar::check(math::abs((int)bytes[0]-(int)math::round(scalar::encode(a)*255))<=2,"GPU clamps final alpha after foreground multiplication");
    quads[0]={.width=1,.height=1,.r=1,.g=1,.b=1,.a=0.2f,.u=1,.uw=1,.vh=1};
    device.capture(quads[..],bytes,atlas)!;
    scalar::check(math::abs((int)bytes[0]-(int)math::round(scalar::encode((128.0/255)*0.2)*255))<=2,"Generic mode0 A8 masks remain raw despite glyph correction helper");
}
fn void? run()
{
    scalar::run();oracle::settings();gpu::Offscreen device;gpu::open_offscreen_backend(&device,W,H,{.backend=selected_backend,.disable_subpixel=true})!;defer device.close()!!;
    scalar::check(!device.supports_subpixel()!,"Grayscale runs with optional dual-source disabled");synthetic(&device)!;
    float[2] scales={1,1.25f};foreach(scale:scales)for(uint phase=0;phase<4;phase++)for(uint sample=0;sample<4;sample++)frame(&device,sample,phase,scale)!;
    scalar::check(fractional>0,"Actual SDK A8/COLR planes contain fractional coverage");
    io::printfn("Grayscale GPU V289: %d frames, %d comparisons, %d mismatches, maximum error%d/255, %d fractional samples; independent SDK A8/COLR, palette/current-color, gamma1.8/distinct contrasts, ink alpha/opacity, clipping, source closure, raw generic masks, final clamp order; dual-source disabled",frames,comparisons,mismatches,maximum_error,fractional);
}
fn int main(String[] args)
{
    if(args.len>2)return 2;
    if(args.len==2)
    {
        switch(args[1])
        {
            case "Auto":selected_backend=wgpu::raw::BACKEND_TYPE_UNDEFINED;
            case "DX12":selected_backend=wgpu::raw::BACKEND_TYPE_D3_D12;
            case "Vulkan":selected_backend=wgpu::raw::BACKEND_TYPE_VULKAN;
            default:return 2;
        }
    }
    if(catch err=run()){io::eprintfn("Grayscale GPU failed: %s",err);return 1;}return mismatches ? 1 : 0;
}

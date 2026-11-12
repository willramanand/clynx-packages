// Deterministic fake raster packets for checked caller-publication behavior.
module text::backend;
import text @public, render::color;
uint raster_calls,raster_queries,raster_fills;
text::GlyphRasterOptions raster_last_options;
GlyphRasterResult raster_status;
uint raster_bad;
bool raster_empty,raster_max_bytes,raster_max_layers,raster_distinct_glyphs;
fn GlyphRasterResult Layout.shaped_glyph_raster(&self,uint font,uint glyph,text::GlyphRasterOptions options,bool pixels,GlyphRasterData* output)
{
    raster_calls++; if (pixels) { raster_fills++; } else { raster_queries++; }
    raster_last_options=options;
    RichProbe* probe=self.state;
    if (!probe || !probe.shape_ready || !output || font>=probe.shape_counts.fonts || glyph>=512 || !options.valid()) return GlyphRasterResult.FAILED;
    if (raster_empty)
    {
        if (raster_bad) output.info.mask_bytes=1;
        return raster_status;
    }
    bool subpixel=options.mode==text::GlyphRasterMode.SUBPIXEL;
    uint count=raster_max_bytes ? 4 : raster_max_layers ? 64 : (options.mode==text::GlyphRasterMode.PREFER_COLR || options.mode==text::GlyphRasterMode.EMOJI) ? 3 : 1;
    output.info.kind=subpixel ? text::GlyphRasterKind.SUBPIXEL : count==1 ? text::GlyphRasterKind.OUTLINE : text::GlyphRasterKind.COLR;
    output.info.layers=count;
    uint bytes=0;
    for (uint i=0;i<count;i++)
    {
        text::GlyphRasterLayer layer;
        if (raster_max_bytes) { layer.bounds={0,0,2048,1024}; }
        else if (raster_max_layers) { layer.bounds={0,0,1,1}; }
        else { layer.bounds={-2+(int)i,-8+(int)i,4-i,6-i}; }
        layer.offset=bytes; layer.length=layer.bounds.width*layer.bounds.height*(subpixel ? 4 : 1); bytes+=layer.length;
        layer.foreground=i+1==count;
        layer.color=layer.foreground ? (render::color::Linear){1,1,1,1} : i==0 ? (render::color::Linear){1,0,0,1} : (render::color::Linear){0,1,0,0.5f};
        output.layers[i]=layer;
    }
    output.info.bounds=output.layers[0].bounds; output.info.mask_bytes=bytes;
    if (pixels)
    {
        output.masks=mem::new_array(char,bytes);
        for (uint i=0;i<bytes;i++) output.masks[i]=subpixel && i%4==3 ? 0 : (char)((17+i%211+(raster_distinct_glyphs ? glyph%199 : 0))%256);
    }
    switch (raster_bad)
    {
        case 1: output.layers[count-1].offset++; break;
        case 2: output.layers[count-1].length++; break;
        case 3: output.layers[count-1].color.a=bitcast(0x7fc00000U,float); break;
        case 4: output.layers[count-1].color={1,0,0,1}; break;
        case 5: output.info.bounds.x++; break;
        case 6: output.info.mask_bytes++; break;
        case 7: output.info.kind=bitcast((uint)9,text::GlyphRasterKind); break;
        case 8: output.info.layers=65; break;
        case 9: output.info.mask_bytes=text::GLYPH_RASTER_BYTES+1; break;
        case 10: output.layers[count-1].bounds.width=2049; break;
        case 11: return bitcast((uint)9,GlyphRasterResult);
        case 12: if (pixels && subpixel) output.masks[3]=1; break;
        default: break;
    }
    return raster_status;
}

module glyph_raster_probe_checks;
import text @public, text::backend @public, glyph_raster_checks, ownership, std::io;
alias checks=module glyph_raster_checks;
alias backend=module text::backend;
fn void reset()
{
    backend::raster_status=backend::GlyphRasterResult.OK; backend::raster_bad=0;
    backend::raster_empty=false; backend::raster_max_bytes=false; backend::raster_max_layers=false; backend::raster_distinct_glyphs=false;
}
fn void depth(text::TextLine line,text::ShapedFontId font,uint remaining) @noinline
{
    if (remaining) { depth(line,font,remaining-1); return; }
    text::GlyphRasterOptions options=text::glyph_raster_options(20);
    char[24] masks; text::GlyphRasterLayer[1] layers;
    checks::check(line.rasterize_shaped_glyph(font,{5},options,masks[..],layers[..])!!.mask_bytes==24 && masks[0]==17,
        "Raster staging remains heap-based at ordinary depth16");
}
fn void run() @noinline
{
    reset(); backend::raster_calls=backend::raster_queries=backend::raster_fills=0;
    text::TextSystem system; system.init()!!;
    text::FontId id=system.font_id(text::font("GPUI-C3-MetricsProbe")!!)!!;
    text::TextLine line=system.layout_line("m",20,id)!!;
    text::ShapedRun[1] runs; (void)line.copy_shaped_runs(0,runs[..])!!; text::ShapedFontId font=runs[0].font;
    checks::guarded_queries(line,font,512);
    checks::check(!backend::raster_calls,"All public raster guards precede the selected adapter");
    uint opened=backend::retained_open_calls; uint configured=backend::retained_configure_calls; uint captures=backend::shape_capture_calls;
    text::GlyphRasterOptions options=text::glyph_raster_options(20,1.25f); options.phase.x=3;
    text::GlyphRasterInfo info=line.shaped_glyph_raster_info(font,{5},options)!!;
    checks::check(info.kind==text::GlyphRasterKind.OUTLINE && info.layers==1 && info.mask_bytes==24 && info.bounds.x==-2 && info.bounds.y==-8 &&
        backend::raster_last_options.font_size==20 && backend::raster_last_options.scale==1.25f && backend::raster_last_options.phase.x==3,
        "Info query preserves exact actual-em/scale/phase options and signed device-origin bounds");
    char[80] masks; foreach (&byte : masks) *byte=73;
    text::GlyphRasterLayer[4] layers; foreach (&layer : layers) layer.offset=73;
    checks::check(checks::@fault_is(line.rasterize_shaped_glyph(font,{5},options,masks[:23],layers[..]),text::TEXT_FULL) &&
        masks[0]==73 && layers[0].offset==73,"Short mask capacity preserves both caller outputs");
    checks::check(checks::@fault_is(line.rasterize_shaped_glyph(font,{5},options,masks[..],layers[:0]),text::TEXT_FULL) &&
        masks[0]==73 && layers[0].offset==73,"Short metadata capacity preserves both caller outputs");
    info=line.rasterize_shaped_glyph(font,{5},options,masks[..],layers[..])!!;
    checks::check(info.layers==1 && info.mask_bytes==24 && layers[0].offset==0 && layers[0].length==24 && layers[0].foreground &&
        masks[0]==17 && masks[23]==40 && masks[24]==73 && layers[1].offset==73,"Successful copy writes exactly selected mask bytes/layers, preserving trailing caller storage");
    options.mode=text::GlyphRasterMode.PREFER_COLR; options.palette=1;
    info=line.rasterize_shaped_glyph(font,{5},options,masks[..],layers[..])!!;
    checks::check(info.kind==text::GlyphRasterKind.COLR && info.layers==3 && info.mask_bytes==47 && layers[0].offset==0 &&
        layers[1].offset==24 && layers[2].offset==39 && !layers[0].foreground && layers[2].foreground && layers[1].color.a==0.5f,
        "Color request returns ordered packed independent A8 masks with copied linear and foreground metadata");
    for (uint bad=1;bad<=11;bad++)
    {
        backend::raster_bad=bad; masks[0]=73; layers[0].offset=73;
        checks::check(checks::@fault_is(line.shaped_glyph_raster_info(font,{5},options),text::TEXT_FAILED) &&
            checks::@fault_is(line.rasterize_shaped_glyph(font,{5},options,masks[..],layers[..]),text::TEXT_FAILED) && masks[0]==73 && layers[0].offset==73,
            "Late malformed packet/status rejects before either caller output is written");
    }
    backend::raster_bad=0;
    backend::GlyphRasterResult[4] failures={backend::GlyphRasterResult.FAILED,backend::GlyphRasterResult.FULL,backend::GlyphRasterResult.UNAVAILABLE,backend::GlyphRasterResult.UNSUPPORTED};
    fault[4] expected={text::TEXT_FAILED,text::TEXT_FULL,text::GLYPH_RASTER_UNAVAILABLE,text::GLYPH_RASTER_UNSUPPORTED};
    foreach (i,status : failures)
    {
        backend::raster_status=status;
        checks::check(checks::@fault_is(line.rasterize_shaped_glyph(font,{5},options,masks[..],layers[..]),expected[i]) && masks[0]==73 && layers[0].offset==73,
            "Explicit native failure/full/unavailable/unsupported preserve caller masks and layers");
    }
    reset(); backend::raster_empty=true;
    info=line.rasterize_shaped_glyph(font,{1},options,masks[:0],layers[:0])!!;
    checks::check(info.kind==text::GlyphRasterKind.EMPTY && !info.layers && !info.mask_bytes && !info.bounds.width && !info.bounds.height,
        "Canonical empty glyph accepts zero output capacities without manufacturing pixels");
    backend::raster_bad=1;
    checks::check(checks::@fault_is(line.shaped_glyph_raster_info(font,{1},options),text::TEXT_FAILED),"Malformed nonzero empty metadata rejects");
    reset(); backend::raster_max_layers=true;
    text::GlyphRasterLayer[64] many; char[64] small;
    checks::check(line.rasterize_shaped_glyph(font,{5},options,small[..],many[..])!!.layers==64 && many[63].offset==63,
        "Exactly64 independent copied layers fit the bounded output protocol");
    reset(); backend::raster_max_bytes=true;
    char[] maximum=mem::new_array(char,text::GLYPH_RASTER_BYTES); defer mem::free(maximum);
    info=line.rasterize_shaped_glyph(font,{5},options,maximum,layers[..])!!;
    checks::check(info.mask_bytes==text::GLYPH_RASTER_BYTES && info.bounds.width==2048 && info.bounds.height==1024 && layers[3].offset==6*1024*1024,
        "Exactly8MiB packed masks and2048x1024 bounds fit without offset overflow");
    reset(); depth(line,font,16);
    text::TextLine clone=line.clone()!!; text::TextLine stale=line; line.release()!!;
    uint calls=backend::raster_calls;
    checks::check(checks::@fault_is(stale.shaped_glyph_raster_info(font,{5},options),ownership::STALE_HANDLE) && backend::raster_calls==calls,
        "Released line aliases reject before raster adapter work");
    system.clear()!!;
    checks::check(clone.shaped_glyph_raster_info(font,{5},options)!!.layers==3,"Retained physical raster survives font clear");
    text::TextLine other=system.layout_line("m",20,system.font_id(text::font("GPUI-C3-MetricsProbe")!!)!!)!!;
    calls=backend::raster_calls;
    checks::check(checks::@fault_is(other.shaped_glyph_raster_info(font,{5},options),text::STALE_SHAPED_FONT) && backend::raster_calls==calls,
        "Foreign physical font view rejects before raster planning");
    uint thread=system.thread; system.thread++;
    checks::check(checks::@fault_is(clone.rasterize_shaped_glyph(font,{5},options,masks[..],layers[..]),text::WRONG_THREAD) && backend::raster_calls==calls,
        "Raster thread/lifetime checks remain ordinary optimized-build code"); system.thread=thread;
    info=clone.rasterize_shaped_glyph(font,{5},options,masks[..],layers[..])!!;
    clone.release()!!; other.release()!!; system.close()!!;
    checks::check(info.layers==3 && masks[0]==17 && layers[1].offset==24 && layers[2].foreground,
        "Copied caller masks and linear-color/foreground metadata remain independent after every original owner closes");
    checks::check(backend::retained_open_calls==opened+1 && backend::retained_configure_calls==configured+1 && backend::shape_capture_calls==captures,
        "Raster never reopens/configures/Draws or recaptures the original physical shape");
    reset();
    io::printn("Glyph raster V179 synthetic checks passed: atomic packed layer outputs, capacities/malformed/failures, phase/scale and retained physical lifetime");
}

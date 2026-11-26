// Pinned paint_emoji placement/current-color contract, with copied A8 fixtures.
module emoji_glyph_checks;
import text @public, ui, image, glyph_snapshot_checks, std::io;
alias checks=module glyph_snapshot_checks;
fn text::GlyphRasterSnapshot tile(text::GlyphRasterRegistry* registry,bool color=false)
{
    char[8] masks={0,64,128,255,255,128,64,0};
    text::GlyphRasterLayer[2] layers={{{-1,-2,2,2},0,4,{1,1,1,1},true},{{-1,-2,2,2},4,4,{0.2f,0.4f,0.6f,0.75f},false}};
    text::GlyphRasterOptions options=text::glyph_raster_options(20); options.mode=text::GlyphRasterMode.PREFER_COLR;
    uint count=color ? 2 : 1;
    return text::glyph_raster_snapshot(registry,options,{{-1,-2,2,2},count,count*4,color ? text::GlyphRasterKind.COLR : text::GlyphRasterKind.OUTLINE},masks[:count*4],layers[:count])!!;
}
fn void run() @noinline
{
    text::GlyphRasterOptions recovered=text::glyph_raster_options(20); recovered.mode=text::GlyphRasterMode.EMOJI;
    checks::check(recovered.valid(),"Typed renderer recovery policy admits phase0 independently of raw COLR extraction");
    recovered.phase.x=1;
    checks::check(!recovered.valid(),"Typed renderer recovery rejects nonzero phase");
    recovered.phase.x=0;
    ui::GlyphPaintPolicy emoji=ui::GlyphPaintPolicy.EMOJI;
    ui::GlyphPlacement p=ui::glyph_placement(2.5f,-2.5f,1,emoji)!!;
    checks::check(p.device_x==2 && p.device_y==-2 && !p.phase.x && !p.phase.y,"Emoji whole-pixel positive/negative ties round toward zero with phase0");
    p=ui::glyph_placement(-2.6f,2.6f,1,emoji)!!;
    checks::check(p.device_x==-3 && p.device_y==3 && !p.phase.x,"Emoji rounds both signs to the nearest whole device pixel");
    p=ui::glyph_placement(1.25f,-1.25f,2,emoji)!!;
    checks::check(p.device_x==2 && p.device_y==-2 && p.scale==2 && !p.phase.x,"Emoji applies scale before whole-pixel tie rounding");
    p=ui::glyph_placement(-0.375f,1.5f)!!;
    checks::check(p.device_x==-1 && p.phase.x==3 && p.device_y==1,"Ordinary glyph quarter phases and tie policy remain intact");
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::GlyphRasterRegistry registry; registry.init()!!;
    text::GlyphRasterSnapshot mono=tile(&registry); text::GlyphRasterSnapshot color=tile(&registry,true);
    text::GlyphSprite mono_sprite=scene.atlas.prepare_glyph(mono)!!; text::GlyphSprite color_sprite=scene.atlas.prepare_glyph(color)!!;
    char[4] recovery_masks={0,64,128,255}; text::GlyphRasterLayer[1] recovery_layers={{{-1,-2,2,2},0,4,{1,1,1,1},true}};
    text::GlyphRasterSnapshot recovery=text::glyph_raster_snapshot(&registry,recovered,{{-1,-2,2,2},1,4,text::GlyphRasterKind.OUTLINE},recovery_masks[..],recovery_layers[..])!!;
    text::GlyphSprite recovery_sprite=scene.atlas.prepare_glyph(recovery)!!; recovery.release()!!;
    checks::check(recovery_sprite.index!=mono_sprite.index && scene.atlas.glyph_sprite_info(recovery_sprite)!!.options.mode==text::GlyphRasterMode.EMOJI,
        "Identical recovered and raw A8 bytes retain distinct typed policy/cache identities");
    ui::GlyphInstance[2] instances={{mono_sprite,{20,20,{},1},ui::GlyphPaintPolicy.FOREGROUND}, {mono_sprite,{24,20,{},1},emoji}};
    ui::GlyphInstance[1] palette={{color_sprite,{30,20,{},1},emoji}};
    mono.release()!!; color.release()!!; registry.close()!!;
    ui::Color foreground={1,0.25f,0.5f,0.2f};
    scene.glyph_line(instances[..],foreground,0.5f)!!;
    checks::check(scene.count==2 && scene.quads[0].r==1 && scene.quads[0].g==0.25f && scene.quads[0].a==0.1f &&
        !scene.quads[1].r && !scene.quads[1].g && !scene.quads[1].b && scene.quads[1].a==0.5f,
        "Same source-independent A8 mask uses ordinary foreground alpha or opaque black emoji ink with element opacity");
    scene.reset(); scene.glyph_line(palette[..],foreground,0.5f)!!;
    text::GlyphAtlasEntry* color_entry=text::glyph_sprite_resource(&scene.atlas,color_sprite)!!;
    sz color_pixel=((sz)color_entry.emoji_tile.y*image::WIDTH+color_entry.emoji_tile.x)*4;
    checks::check(scene.count==1 && scene.quads[0].image_mode==1 && scene.quads[0].a==0.5f &&
        scene.images.pixels[color_pixel]==124 && scene.images.pixels[color_pixel+1]==170 && scene.images.pixels[color_pixel+2]==203 && scene.images.pixels[color_pixel+3]==191,
        "Emoji composites copied COLR palette alpha and current black into one encoded RGBA bitmap before element opacity");
    scene.reset(); scene.glyph_sprite(mono_sprite,{20,20,{},1},foreground,0.5f)!!;
    checks::check(scene.count==1 && scene.quads[0].r==1 && scene.quads[0].a==0.1f,"Explicit raw PREFER_COLR sprite keeps its existing foreground behavior");
    text::SubpixelSettings correction=text::subpixel_settings(1.8f,0.25f,false,0.625f);
    ui::GlyphInstance[1] recovery_instance={{recovery_sprite,{30,20,{},1},emoji}};
    scene.reset(); scene.glyph_line(recovery_instance[..],foreground,0.5f,correction)!!;
    checks::check(scene.count==1 && !scene.quads[0].image_mode && !scene.quads[0].r && !scene.quads[0].g && !scene.quads[0].b && scene.quads[0].a==0.5f,
        "Typed recovered outline paints foreground-independent black with raw coverage and element opacity");
    scene.reset(); scene.glyph_line(instances[..],foreground,0.5f,correction)!!;
    checks::check(scene.quads[0].image_mode==8 && scene.quads[0].gradient_x==0.625f && !scene.quads[1].image_mode,"Ordinary grayscale corrects but emoji OUTLINE remains raw black coverage");
    scene.reset(); scene.glyph_line(palette[..],foreground,0.5f,correction)!!;
    checks::check(scene.count==1 && scene.quads[0].image_mode==1 && scene.quads[0].a==0.5f &&
        color_entry.emoji_settings.grayscale_contrast==0.625f && color_entry.emoji_settings.gamma_ratios[3]==correction.gamma_ratios[3],
        "Successful COLR corrects resolved current-black/palette planes before composing the cached bitmap and applying group opacity");
    scene.reset();
    text::GlyphAtlasLayer[] tiles=text::glyph_sprite_layers(&scene.atlas,mono_sprite)!!;
    scene.@clip({24,19,1,1}) { scene.glyph_line(instances[1:1],{0,1,0,0},0.5f)!!; }!!;
    checks::check(scene.count==1 && scene.quads[0].x==24 && scene.quads[0].y==19 && scene.quads[0].u==(float)(tiles[0].x+1) &&
        scene.quads[0].v==(float)(tiles[0].y+1) && !scene.quads[0].g && scene.quads[0].a==0.5f,
        "Clipped emoji uses phase0 mask texels and opaque black despite transparent foreground");
    scene.reset(); scene.quads[0].x=777;
    instances[1].paint=bitcast(9U,ui::GlyphPaintPolicy);
    checks::check(checks::@fault_is(scene.glyph_line(instances[..],foreground),ui::INVALID_RECT) && !scene.count && scene.quads[0].x==777,
        "Invalid late copied paint policy publishes none of the earlier ordinary quads");
    instances[1].paint=emoji;
    ui::StyledGlyphInstance[2] styled={{instances[0],foreground},{instances[1],foreground}};
    ui::StyledGlyphOp[2] operations={{.kind=ui::StyledGlyphOpKind.GLYPH,.glyph=0},{.kind=ui::StyledGlyphOpKind.GLYPH,.glyph=1}};
    scene.styled_glyph_line(styled[..],operations[..],0.5f)!!;
    checks::check(scene.count==2 && scene.quads[0].a==0.1f && scene.quads[1].a==0.5f && !scene.quads[1].r,"Styled copied instances retain ordinary/emoji paint decisions after source closure");
    scene.reset(); scene.quads[0].x=777;
    styled[1].instance.placement.phase.x=1;
    checks::check(checks::@fault_is(scene.styled_glyph_line(styled[..],operations[..]),ui::INVALID_RECT) && !scene.count && scene.quads[0].x==777,
        "Styled late phase mismatch remains atomic");
    styled[1].instance.placement.phase.x=0; styled[1].instance.paint=bitcast(9U,ui::GlyphPaintPolicy);
    scene.@clip({900,900,1,1}) {
        checks::check(checks::@fault_is(scene.styled_glyph_line(styled[..],operations[:0]),ui::INVALID_RECT),"Unused clipped styled instances still validate copied policy");
    }!!;
    styled[1].instance.paint=emoji; scene.count=scene.quads.len-1; scene.quads[scene.count].x=777;
    checks::check(checks::@fault_is(scene.styled_glyph_line(styled[..],operations[..]),ui::SCENE_FULL) && scene.count==scene.quads.len-1 && scene.quads[scene.count].x==777,
        "Late emoji capacity failure publishes no earlier ordinary quad");
    scene.reset(); scene.atlas.reset()!!;
    checks::check(checks::@fault_is(scene.glyph_line(instances[..],foreground),text::STALE_GLYPH_SPRITE) && !scene.count,"Copied emoji policy retains destination atlas lifetime validation");
    io::printn("Emoji V287 copied whole-pixel, foreground-independent A8/COLR, clipped and atomic paint checks passed");
}

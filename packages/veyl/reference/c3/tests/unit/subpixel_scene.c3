module subpixel_scene_checks;
import text @public, ui, image, glyph_snapshot_checks, std::io;
alias checks=module glyph_snapshot_checks;
fn text::GlyphRasterSnapshot rgb_tile(text::GlyphRasterRegistry* registry)
{
    char[16] pixels={17,83,149,0,33,99,211,0,12,67,199,0,25,101,231,0};
    text::GlyphRasterLayer[1] layers={{{-1,-2,2,2},0,16,{1,1,1,1},true}};
    text::GlyphRasterOptions options=text::glyph_raster_options(20); options.mode=text::GlyphRasterMode.SUBPIXEL;
    return text::glyph_raster_snapshot(registry,options,{{-1,-2,2,2},1,16,text::GlyphRasterKind.SUBPIXEL},pixels[..],layers[..])!!;
}
fn void run() @noinline
{
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::GlyphRasterRegistry registry; registry.init()!!;
    text::GlyphRasterSnapshot source=rgb_tile(&registry);
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(source),text::GLYPH_RASTER_UNSUPPORTED) && !scene.atlas.glyphs.count && !scene.images.anchor,
        "RGB placement requires an explicit shared image atlas without publishing either atlas");
    uint mono_x=scene.atlas.x;
    text::GlyphSprite sprite=scene.atlas.prepare_glyph(source,&scene.images)!!;
    text::GlyphAtlasEntry* entry=text::glyph_sprite_resource(&scene.atlas,sprite)!!;
    image::Run tile=entry.image_tile; uint offset=(tile.y*image::WIDTH+tile.x)*4;
    checks::check(scene.atlas.x==mono_x && scene.images.pixels[offset]==17 && scene.images.pixels[offset+1]==83 && scene.images.pixels[offset+2]==149 && !scene.images.pixels[offset+3] &&
        !scene.images.pixels[offset-4] && !scene.images.pixels[offset-image::WIDTH*4] && !scene.images.count,
        "Unequal linear RGB and reserved alpha0 copy into existing image allocation with guards and no A8 cursor change");
    uint image_x=scene.images.x; uint image_y=scene.images.y;
    text::GlyphSprite cached=scene.atlas.prepare_glyph(source,&scene.images)!!;
    checks::check(cached.index==sprite.index && scene.images.x==image_x && scene.images.y==image_y,
        "Copied snapshot cache hits preserve both image shelf cursors");
    source.release()!!; registry.close()!!;
    text::SubpixelSettings settings=text::subpixel_settings(1.8f,0.75f,true);
    scene.glyph_sprite(sprite,{20,20,{},1},{0.2f,0.3f,0.4f,0.5f},0.5f,settings)!!;
    checks::check(scene.count==1 && scene.quads[0].x==19 && scene.quads[0].y==18 && scene.quads[0].image_mode==7 && scene.quads[0].a==0.25f &&
        scene.quads[0].gradient_x==0.75f && scene.quads[0].gradient_y==1 && scene.quads[0].color1_r==settings.gamma_ratios[0],
        "Copied RGB glyph survives all source owners and emits mode7 settings with original geometry and late foreground opacity");
    scene.reset(); scene.@clip({20,19,1,1}) { scene.glyph_sprite(sprite,{20,20,{},1},{1,1,1,1})!!; }!!;
    checks::check(scene.count==1 && scene.quads[0].width==1 && scene.quads[0].u==(float)(tile.x+1) && scene.quads[0].v==(float)(tile.y+1),
        "RGB clipping advances image-atlas UV one physical texel per device pixel");
    scene.images.reset()!!; scene.reset(); scene.quads[0].x=777;
    checks::check(checks::@fault_is(scene.glyph_sprite(sprite,{20,20,{},1},{1,1,1,1}),image::STALE_RUN) && !scene.count && scene.quads[0].x==777,
        "Independent image-atlas reset rejects stale RGB tiles before Scene publication");
    scene.atlas.reset()!!; registry={}; registry.init()!!;
    text::GlyphRasterSnapshot mono=checks::tiny(&registry); source=rgb_tile(&registry);
    text::GlyphSnapshotData*[2] sources={text::glyph_snapshot_resource(mono)!!,text::glyph_snapshot_resource(source)!!};
    text::GlyphAtlasBatch* plan=mem::new(text::GlyphAtlasBatch); defer { plan.close(); mem::free(plan); }
    scene.images.x=image::WIDTH-3; scene.images.y=image::HEIGHT-3; scene.images.shelf=0;
    mono_x=scene.atlas.x; ulong next=text::next_glyph_atlas_identity; char before=scene.atlas.pixels[1];
    checks::check(checks::@fault_is(text::stage_glyph_batch(&scene.atlas,sources[..],plan,&scene.images),image::CAPACITY) &&
        scene.atlas.x==mono_x && !scene.atlas.glyphs.count && scene.atlas.pixels[1]==before && scene.images.x==image::WIDTH-3 && scene.images.y==image::HEIGHT-3 &&
        next==text::next_glyph_atlas_identity,
        "Mixed A8/RGB late image shelf failure rolls back both atlas cursors, copied pixels and identities");
    scene.images.reset()!!; plan.close();
    scene.atlas.x=text::WIDTH-3; scene.atlas.y=text::HEIGHT-3; scene.atlas.shelf_height=0;
    sources={text::glyph_snapshot_resource(source)!!,text::glyph_snapshot_resource(mono)!!};
    image_x=scene.images.x; image_y=scene.images.y;
    checks::check(checks::@fault_is(text::stage_glyph_batch(&scene.atlas,sources[..],plan,&scene.images),text::TEXT_FULL) &&
        !scene.atlas.glyphs.count && scene.images.x==image_x && scene.images.y==image_y && !scene.images.pixels[image::WIDTH*4+4],
        "RGB-first mixed batch followed by A8 shelf failure publishes no earlier RGB pixels or reservation");
    scene.atlas.reset()!!;
    sprite=scene.atlas.prepare_glyph(source,&scene.images)!!; scene.images.reset()!!;
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(source,&scene.images),image::STALE_RUN),
        "RGB snapshot cache hits validate independent image epoch even before repaint");
    source.release()!!; mono.release()!!; registry.close()!!;
    scene.images.reset()!!; scene.atlas.reset()!!;
    io::printn("Subpixel Scene copied RGB0, mixed staging, epoch, clipping and grayscale reraster checks passed");
}

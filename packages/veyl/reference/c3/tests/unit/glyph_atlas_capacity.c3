module glyph_atlas_capacity_checks;
import text @public, ui, image, glyph_snapshot_checks, subpixel_scene_checks, std::io, libc;
alias checks=module glyph_snapshot_checks;
// Previous bounded layout, retained only to measure the metadata reduction.
struct PreviousEntry { ulong source; image::Run tile; text::GlyphSpriteInfo info; text::GlyphAtlasLayer[64] layers; }
struct PreviousStorage { text::Atlas* anchor; ulong identity,epoch; uint count; PreviousEntry[64] entries; }
fn text::GlyphRasterSnapshot distinct_tile(text::GlyphRasterRegistry* registry,uint value)
{
    bool rgb=(bool)(value%2); uint length=rgb ? 16 : 4;
    char[16] pixels=rgb ? {17,83,149,0,33,99,211,0,12,67,199,0,25,101,231,0} : {0,64,128,255,0,0,0,0,0,0,0,0,0,0,0,0};
    pixels[0]=(char)(value&255); pixels[1]=(char)(value>>8);
    text::GlyphRasterLayer[1] layers={{{-1,-2,2,2},0,length,{1,1,1,1},true}};
    text::GlyphRasterOptions options=text::glyph_raster_options(20);
    options.mode=rgb ? text::GlyphRasterMode.SUBPIXEL : text::GlyphRasterMode.OUTLINE;
    return text::glyph_raster_snapshot(registry,options,{{-1,-2,2,2},1,length,rgb ? text::GlyphRasterKind.SUBPIXEL : text::GlyphRasterKind.OUTLINE},pixels[:length],layers[..])!!;
}
fn text::GlyphRasterSnapshot layered(text::GlyphRasterRegistry* registry,uint count,uint salt)
{
    char[64] masks; text::GlyphRasterLayer[64] layers;
    foreach (i,&layer : layers[:count]) { masks[i]=(char)(i+1+salt); *layer={{0,0,1,1},(uint)i,1,{1,1,1,1},true}; }
    text::GlyphRasterOptions options=text::glyph_raster_options(20); options.mode=text::GlyphRasterMode.PREFER_COLR;
    return text::glyph_raster_snapshot(registry,options,{{0,0,1,1},count,count,text::GlyphRasterKind.COLR},masks[:count],layers[:count])!!;
}
fn void unchanged(ui::Scene* scene,text::Atlas* mono,image::Atlas* color,ulong next,ulong image_next)
{
    checks::check(!libc::memcmp(&scene.atlas,mono,text::Atlas::size) && !libc::memcmp(&scene.images,color,image::Atlas::size) &&
        next==text::next_glyph_atlas_identity && image_next==image::next_atlas_identity,
        "Capacity rejection preserves every A8/RGBA byte, metadata, shelf, handle epoch and identity counter");
}
fn void run() @noinline
{
    checks::check(text::GlyphAtlasStorage::size<PreviousStorage::size,"Compact 512-entry/1024-layer metadata is smaller than previous 64-entry embedded layers");
    io::printfn("Glyph atlas metadata bytes: previous=%s compact=%s batch=%s",PreviousStorage::size,text::GlyphAtlasStorage::size,text::GlyphAtlasBatch::size);
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::Atlas* mono=mem::new(text::Atlas); defer mem::free(mono);
    image::Atlas* color=mem::new(image::Atlas); defer mem::free(color);
    text::GlyphRasterRegistry registry; registry.init()!!;
    text::GlyphSprite early,early_rgb;
    for (uint i=0;i<text::GLYPH_ATLAS_ENTRY_LIMIT;i++)
    {
        text::GlyphRasterSnapshot source=distinct_tile(&registry,i);
        text::GlyphSprite sprite=scene.atlas.prepare_glyph(source,&scene.images)!!;
        if (!i) early=sprite;
        if (i==1) early_rgb=sprite;
        source.release()!!;
    }
    checks::check(scene.atlas.glyphs.count==text::GLYPH_ATLAS_ENTRY_LIMIT && scene.atlas.glyphs.layer_count==text::GLYPH_ATLAS_ENTRY_LIMIT &&
        scene.atlas.glyph_sprite_info(early)!!.raster.kind==text::GlyphRasterKind.OUTLINE,
        "512 distinct mixed copied snapshots admit after releasing each source; first sprite identity/index/epoch remains valid");
    scene.glyph_sprite(early,{20,20,{},1},{1,1,1,1})!!;
    scene.glyph_sprite(early_rgb,{30,20,{},1},{1,1,1,1})!!;
    checks::check(scene.count==2 && !scene.quads[0].image_mode && scene.quads[1].image_mode==7,"Early A8 and RGB sprites still paint after more than 64 later glyph uploads");
    text::GlyphRasterSnapshot source=distinct_tile(&registry,0);
    *mono=scene.atlas; *color=scene.images; ulong next=text::next_glyph_atlas_identity; ulong image_next=image::next_atlas_identity;
    checks::check(scene.atlas.prepare_glyph(source,&scene.images)!!.index==early.index,"Exact content reuse still succeeds at the entry limit");
    unchanged(scene,mono,color,next,image_next); source.release()!!;
    source=checks::tiny(&registry);
    *mono=scene.atlas; *color=scene.images; next=text::next_glyph_atlas_identity; image_next=image::next_atlas_identity;
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(source,&scene.images),text::TEXT_FULL),"513th unique entry refuses at exact named entry capacity");
    unchanged(scene,mono,color,next,image_next); source.release()!!;
    scene.atlas.reset()!!; scene.images.reset()!!; scene.reset();
    checks::check(checks::@fault_is(scene.atlas.glyph_sprite_info(early),text::STALE_GLYPH_SPRITE) && !scene.atlas.glyphs.layer_count,"Explicit reset stales earlier handles and clears both metadata counts");
    // Exactly 1023 layers leave one slot, so RGB reserves first and the later
    // A8 miss fails the shared layer preflight without publishing either atlas.
    for (uint i=0;i<16;i++)
    {
        source=layered(&registry,i==15 ? 63 : 64,i);
        (void)scene.atlas.prepare_glyph(source)!!; source.release()!!;
    }
    text::GlyphRasterSnapshot rgb=subpixel_scene_checks::rgb_tile(&registry); source=checks::tiny(&registry);
    text::GlyphSnapshotData*[2] sources={text::glyph_snapshot_resource(rgb)!!,text::glyph_snapshot_resource(source)!!};
    text::GlyphAtlasBatch* plan=mem::new(text::GlyphAtlasBatch); defer { plan.close(); mem::free(plan); }
    *mono=scene.atlas; *color=scene.images; next=text::next_glyph_atlas_identity; image_next=image::next_atlas_identity;
    checks::check(checks::@fault_is(text::stage_glyph_batch(&scene.atlas,sources[..],plan,&scene.images),text::TEXT_FULL),"Late mixed batch refuses beyond shared layer capacity");
    unchanged(scene,mono,color,next,image_next);
    (void)scene.atlas.prepare_glyph(rgb,&scene.images)!!;
    checks::check(scene.atlas.glyphs.layer_count==text::GLYPH_ATLAS_LAYER_LIMIT && scene.atlas.glyphs.count==17,"Exactly 1024 layers fit without exhausting entries or pixel shelves");
    text::GlyphRasterSnapshot layer_duplicate=layered(&registry,64,0);
    *mono=scene.atlas; *color=scene.images; next=text::next_glyph_atlas_identity; image_next=image::next_atlas_identity;
    checks::check(scene.atlas.prepare_glyph(layer_duplicate)!!.index==0,"Exact multilayer content reuse still succeeds at the shared layer limit");
    unchanged(scene,mono,color,next,image_next); layer_duplicate.release()!!;
    *mono=scene.atlas; *color=scene.images; next=text::next_glyph_atlas_identity; image_next=image::next_atlas_identity;
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(source,&scene.images),text::TEXT_FULL),"1025th layer refuses at exact named layer capacity");
    unchanged(scene,mono,color,next,image_next);
    source.release()!!; rgb.release()!!;
    // Batch admission remains bounded independently of larger destination metadata.
    scene.atlas.reset()!!; scene.images.reset()!!;
    source=checks::tiny(&registry); text::GlyphSnapshotData*[] repeated=mem::new_array(text::GlyphSnapshotData*,text::SHAPED_GLYPH_LIMIT+1); defer mem::free(repeated);
    foreach (&item : repeated) *item=text::glyph_snapshot_resource(source)!!;
    plan.close(); text::stage_glyph_batch(&scene.atlas,repeated[:text::SHAPED_GLYPH_LIMIT],plan)!!; text::commit_glyph_batch(&scene.atlas,plan);
    checks::check(scene.atlas.glyphs.count==1 && plan.count==1 && plan.indices[text::SHAPED_GLYPH_LIMIT-1]==0,"Batch8192 accepts repeated source identities with a single copied entry/layer");
    *mono=scene.atlas; *color=scene.images; next=text::next_glyph_atlas_identity; image_next=image::next_atlas_identity; plan.close();
    checks::check(checks::@fault_is(text::stage_glyph_batch(&scene.atlas,repeated[..],plan),text::TEXT_FULL),"Batch8193 rejects before lookup or staging");
    unchanged(scene,mono,color,next,image_next);
    text::GlyphSprite sprite={scene.atlas.glyphs.identity,scene.atlas.glyphs.epoch,0};
    text::GlyphAtlasEntry* entry=text::glyph_sprite_resource(&scene.atlas,sprite)!!; uint first=entry.first_layer; entry.first_layer=text::GLYPH_ATLAS_LAYER_LIMIT;
    scene.quads[0].x=777;
    checks::check(checks::@fault_is(scene.glyph_sprite(sprite,{0,0,{},1},{1,1,1,1}),text::INVALID_TEXT) && !scene.count && scene.quads[0].x==777,"Borrowed layer lookup checks flat range before accessing or publishing quads"); entry.first_layer=first;
    source.release()!!; registry.close()!!;
    io::printn("Glyph atlas V282 compact capacity, stable handles, mixed atomic staging and batch bounds passed");
}

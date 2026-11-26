module glyph_content_reuse_checks;
import text @public, ui, image, glyph_snapshot_checks, glyph_atlas_checks, subpixel_scene_checks, ownership, libc, std::io;
alias checks=module glyph_snapshot_checks;
// Publish a separate immutable packet, varying exactly one checked value.
fn text::GlyphRasterSnapshot variant(text::GlyphRasterRegistry* registry,uint change,bool rgb=false)
{
    text::GlyphRasterSnapshot original=rgb ? subpixel_scene_checks::rgb_tile(registry) : glyph_atlas_checks::colored(registry);
    defer original.release()!!;
    text::GlyphSnapshotData* data=text::glyph_snapshot_resource(original)!!;
    text::GlyphRasterOptions options=data.options; text::GlyphRasterInfo info=data.info;
    text::GlyphRasterLayer[64] layers=data.layers;
    char[] masks=mem::new_array(char,data.masks.len); defer mem::free(masks);
    foreach (i,value : data.masks) masks[i]=value;
    switch (change)
    {
        case 1: masks[0]++; // One byte, including in a later layer below.
        case 2: options.font_size++;
        case 3: options.scale+=0.25f;
        case 4: options.phase.x=(options.phase.x+1)%4;
        case 5: options.palette++;
        case 6: options.mode=text::GlyphRasterMode.OUTLINE;
        case 7: layers[2].foreground=false;
        case 8: layers[0].color.r=0.5f;
        case 9:
            info.bounds.x++;
            foreach (&layer : layers[:info.layers]) layer.bounds.x++;
        case 10: masks[masks.len-1]++;
        case 11: masks[1]++;
        case 12: masks[2]++;
        default:
    }
    return text::glyph_raster_snapshot(registry,options,info,masks,layers[:info.layers])!!;
}
fn void run() @noinline
{
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::Atlas* before=mem::new(text::Atlas); defer mem::free(before);
    image::Atlas* image_before=mem::new(image::Atlas); defer mem::free(image_before);
    text::GlyphRasterRegistry registry; registry.init()!!;
    text::GlyphRasterSnapshot first=variant(&registry,0); text::GlyphRasterSnapshot fresh=variant(&registry,0);
    checks::check(text::glyph_snapshot_resource(first)!!.identity!=text::glyph_snapshot_resource(fresh)!!.identity,"Independent snapshots have distinct source identities");
    text::GlyphSprite canonical=scene.atlas.prepare_glyph(first)!!;
    first.release()!!;
    *before=scene.atlas; *image_before=scene.images;
    text::GlyphSprite hit=scene.atlas.prepare_glyph(fresh)!!;
    checks::check(hit.index==canonical.index && hit.atlas==canonical.atlas && hit.epoch==canonical.epoch &&
        !libc::memcmp(before,&scene.atlas,text::Atlas::size),"A8 multilayer reuse compares copied bytes after the original source is freed and changes no atlas byte or metadata");
    for (uint change=1;change<=10;change++)
    {
        text::GlyphRasterSnapshot different=variant(&registry,change);
        text::GlyphSprite distinct=scene.atlas.prepare_glyph(different)!!;
        checks::check(distinct.index!=canonical.index,"Any byte, option, bounds, foreground or layer color difference prevents canonical reuse"); different.release()!!;
    }
    // Inspect every copied byte directly: there is no hash collision shortcut.
    text::GlyphAtlasLayer[] tiles=text::glyph_sprite_layers(&scene.atlas,canonical)!!;
    uint byte_index=tiles[2].y*text::WIDTH+tiles[2].x;
    char saved=scene.atlas.pixels[byte_index]; scene.atlas.pixels[byte_index]++;
    hit=scene.atlas.prepare_glyph(fresh)!!;
    checks::check(hit.index!=canonical.index,"Matching metadata cannot hide a mismatch in a later copied tile"); scene.atlas.pixels[byte_index]=saved;
    fresh.release()!!;
    scene.atlas.reset()!!;
    text::GlyphRasterSnapshot rgb=variant(&registry,0,true); text::GlyphRasterSnapshot rgb_fresh=variant(&registry,0,true);
    canonical=scene.atlas.prepare_glyph(rgb,&scene.images)!!; rgb.release()!!;
    *before=scene.atlas; *image_before=scene.images;
    hit=scene.atlas.prepare_glyph(rgb_fresh,&scene.images)!!;
    checks::check(hit.index==canonical.index && !libc::memcmp(before,&scene.atlas,text::Atlas::size) &&
        !libc::memcmp(image_before,&scene.images,image::Atlas::size),"RGB0 exact reuse preserves both pixel allocations, shelf cursors, metadata counts and epochs");
    for (uint change=1;change<=12;change+=change==1 ? 10 : 1)
    {
        text::GlyphRasterSnapshot different=variant(&registry,change,true);
        checks::check(scene.atlas.prepare_glyph(different,&scene.images)!!.index!=canonical.index,"Each RGB channel is compared without A8 interchange"); different.release()!!;
    }
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(rgb_fresh),text::GLYPH_RASTER_UNSUPPORTED),"Content reuse still requires the explicit image atlas");
    image::Atlas* foreign=mem::new(image::Atlas); defer mem::free(foreign); foreign.reset()!!;
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(rgb_fresh,foreign),image::STALE_RUN),"Content reuse rejects a foreign image atlas");
    *foreign=scene.images;
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(rgb_fresh,foreign),image::ATLAS_MOVED),"Content reuse rejects moved image storage"); *foreign={};
    text::GlyphSnapshotData* malformed=text::glyph_snapshot_resource(rgb_fresh)!!;
    malformed.masks[3]=1;
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(rgb_fresh,&scene.images),text::INVALID_TEXT),"Malformed reserved RGB0 alpha cannot escape validation through a source identity hit"); malformed.masks[3]=0;
    malformed.options.phase.y=1;
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(rgb_fresh,&scene.images),text::INVALID_TEXT),"Malformed options reject before content or identity lookup"); malformed.options.phase.y=0;
    scene.images.reset()!!;
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(rgb_fresh,&scene.images),image::STALE_RUN),"Content reuse validates independent image epoch");
    text::GlyphRasterSnapshot stale=rgb_fresh; rgb_fresh.release()!!;
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(stale,&scene.images),ownership::STALE_HANDLE),"Released source aliases are checked before canonical lookup");
    scene.atlas.reset()!!;
    text::GlyphRasterSnapshot a=variant(&registry,0); text::GlyphRasterSnapshot b=variant(&registry,0);
    text::GlyphRasterSnapshot c=variant(&registry,0,true); text::GlyphRasterSnapshot d=variant(&registry,0,true);
    text::GlyphSnapshotData*[4] sources={text::glyph_snapshot_resource(a)!!,text::glyph_snapshot_resource(c)!!,text::glyph_snapshot_resource(b)!!,text::glyph_snapshot_resource(d)!!};
    text::GlyphAtlasBatch* plan=mem::new(text::GlyphAtlasBatch); defer { plan.close(); mem::free(plan); }
    text::stage_glyph_batch(&scene.atlas,sources[..],plan,&scene.images)!!;
    checks::check(plan.count==2 && plan.layer_count==4 && plan.indices[0]==plan.indices[2] && plan.indices[1]==plan.indices[3],"Mixed pending A8/RGB packets deduplicate exactly before their pixels exist in either atlas");
    text::commit_glyph_batch(&scene.atlas,plan);
    checks::check(scene.atlas.glyphs.count==2 && scene.atlas.glyphs.layer_count==4,"Mixed commit publishes only canonical entries and layers");
    scene.atlas.reset()!!; scene.images.reset()!!;
    // Pending exact reuse followed by a new resource that cannot fit remains atomic.
    scene.atlas.x=text::WIDTH-8; scene.atlas.y=text::HEIGHT-4; scene.atlas.shelf_height=0;
    sources={text::glyph_snapshot_resource(c)!!,text::glyph_snapshot_resource(d)!!,text::glyph_snapshot_resource(a)!!,text::glyph_snapshot_resource(b)!!};
    *before=scene.atlas; *image_before=scene.images; plan.close();
    ulong next=text::next_glyph_atlas_identity; ulong image_next=image::next_atlas_identity;
    checks::check(checks::@fault_is(text::stage_glyph_batch(&scene.atlas,sources[..],plan,&scene.images),text::TEXT_FULL) &&
        !libc::memcmp(before,&scene.atlas,text::Atlas::size) && !libc::memcmp(image_before,&scene.images,image::Atlas::size) &&
        next==text::next_glyph_atlas_identity && image_next==image::next_atlas_identity,"Late mixed failure after pending content reuse changes no pixel, metadata, shelf or identity");
    a.release()!!; b.release()!!; c.release()!!; d.release()!!; registry.close()!!;
    io::printn("Glyph content reuse V285 exact copied A8/RGB0 metadata, bytes, source closure, checked epochs and atomic mixed staging passed");
}

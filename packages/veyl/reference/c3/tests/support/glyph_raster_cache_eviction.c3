// Portable synthetic adapter evidence for retained-raster eviction transactions.
module raster_cache_eviction_checks;
import text @public, text::backend @public, ui, image, glyph_snapshot_checks, glyph_raster_probe_checks, std::io, libc;
alias checks=module glyph_snapshot_checks;
alias backend=module text::backend;
fn text::LineRasterKey key(uint palette,text::GlyphRasterMode mode=text::GlyphRasterMode.OUTLINE,float scale=1,uint phase=0)
{ text::GlyphRasterOptions options=text::glyph_raster_options(20,scale); options.palette=palette; options.mode=mode; options.phase.x=phase; return {0,5,options}; }
fn void unchanged(text::TextLineData* data,text::LineRasterCache* saved,ulong identity)
{
    checks::check(!libc::memcmp(data.rasters,saved,text::LineRasterCache::size) && text::next_glyph_snapshot_identity==identity,
        "Failed work preserves every retained key, pointer, identity, count and eviction-generation byte");
    foreach (i,entry : saved.entries[:saved.count]) checks::check(data.rasters.entries[i].raster.masks[0]==17,"Failed work retains live original mask bytes");
}
fn void run() @noinline
{
    glyph_raster_probe_checks::reset();
    text::TextSystem system; system.init()!!;
    text::TextLine line=system.layout_line("A",20,system.font_id(text::font("GPUI-C3-MetricsProbe")!!)!!)!!;
    (void)line.shaped_counts()!!; text::TextLineData* data=text::line_resource(line)!!;
    text::LineRasterWork* work=mem::new(text::LineRasterWork); defer mem::free(work);
    text::LineRasterCache* saved=mem::new(text::LineRasterCache); defer mem::free(saved);
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::GlyphAtlasBatch* batch=mem::new(text::GlyphAtlasBatch); defer { batch.close(); mem::free(batch); }
    text::GlyphRasterRegistry registry; registry.init()!!;
    (void)text::stage_line_raster(data,work,key(0))!!;
    text::GlyphSnapshotData* first=work.sources[0]; ulong first_identity=first.identity;
    text::stage_glyph_batch(&scene.atlas,work.sources[:work.used],batch,&scene.images)!!;
    text::commit_glyph_batch(&scene.atlas,batch); text::GlyphSprite early={scene.atlas.glyphs.identity,scene.atlas.glyphs.epoch,batch.indices[0]};
    text::commit_line_rasters(data,work); work.close();
    first=&data.rasters.entries[0].raster;
    text::GlyphRasterSnapshot copied=text::glyph_raster_snapshot(&registry,first.options,first.info,first.masks,first.layers[:first.info.layers])!!;
    for (uint i=1;i<64;i++) { (void)text::stage_line_raster(data,work,key(i))!!; text::commit_line_rasters(data,work); work.close(); }
    checks::check(data.rasters.count==64 && data.rasters.entries[0].raster.identity==first_identity,"Retained64 variants keep stable source identities before eviction");
    *saved=*data.rasters; ulong identity=text::next_glyph_snapshot_identity; uint calls=backend::raster_calls;
    for (uint i=0;i<64;i++) (void)text::stage_line_raster(data,work,key(i))!!;
    checks::check(work.used==64 && !work.count && backend::raster_calls==calls,"Work pins all64 old keys without raster extraction");
    work.close(); unchanged(data,saved,identity);
    (void)text::stage_line_raster(data,work,key(64))!!;
    checks::check(work.slots[0]==0,"First cold reservation selects oldest retained generation");
    backend::raster_bad=1;
    checks::check(checks::@fault_is(text::stage_line_raster(data,work,key(65)),text::TEXT_FAILED),"Late malformed native extraction fails after reserving a cold victim");
    backend::raster_bad=0; work.close(); unchanged(data,saved,identity);
    // A8 first, RGB last: image allocation fails after an earlier A8 plan.
    (void)text::stage_line_raster(data,work,key(64))!!;
    (void)text::stage_line_raster(data,work,key(65,text::GlyphRasterMode.SUBPIXEL))!!;
    scene.images.reset()!!; scene.images.x=image::WIDTH-3; scene.images.y=image::HEIGHT-3; scene.images.shelf=0; batch.close();
    uint mono_x=scene.atlas.x; uint atlas_count=scene.atlas.glyphs.count;
    checks::check(checks::@fault_is(text::stage_glyph_batch(&scene.atlas,work.sources[:work.used],batch,&scene.images),image::CAPACITY) && scene.atlas.x==mono_x && scene.atlas.glyphs.count==atlas_count,"Late image shelf failure publishes no prior A8 upload");
    work.close(); unchanged(data,saved,identity); scene.images.reset()!!;
    // RGB first, A8 last: failed mono allocation leaves retained victims intact.
    (void)text::stage_line_raster(data,work,key(65,text::GlyphRasterMode.SUBPIXEL))!!;
    (void)text::stage_line_raster(data,work,key(64))!!;
    uint original_x=scene.atlas.x; uint original_y=scene.atlas.y; uint original_shelf=scene.atlas.shelf_height;
    scene.atlas.x=text::WIDTH-3; scene.atlas.y=text::HEIGHT-3; scene.atlas.shelf_height=0; batch.close();
    uint image_x=scene.images.x;
    checks::check(checks::@fault_is(text::stage_glyph_batch(&scene.atlas,work.sources[:work.used],batch,&scene.images),text::TEXT_FULL) && scene.images.x==image_x && scene.atlas.glyphs.count==atlas_count,"Late mono shelf failure publishes no prior RGB upload");
    scene.atlas.x=original_x; scene.atlas.y=original_y; scene.atlas.shelf_height=original_shelf;
    work.close(); unchanged(data,saved,identity);
    // A future hit of a reserved victim must relocate the plan; sources stay live.
    (void)text::stage_line_raster(data,work,key(64))!!;
    (void)text::stage_line_raster(data,work,key(0))!!;
    (void)text::stage_line_raster(data,work,key(2))!!;
    (void)text::stage_line_raster(data,work,key(65,text::GlyphRasterMode.OUTLINE,1.5f,3))!!;
    checks::check(work.slots[0]==1 && work.slots[1]==3 && work.sources[1].identity==first_identity && work.sources[1].masks[0]==17,"Mixed late hits pin old sources and relocate pending reservations to cold unpinned slots");
    unchanged(data,saved,identity); batch.close();
    text::stage_glyph_batch(&scene.atlas,work.sources[:work.used],batch,&scene.images)!!;
    text::commit_glyph_batch(&scene.atlas,batch); text::commit_line_rasters(data,work); work.close();
    checks::check(data.rasters.count==64 && data.rasters.entries[0].raster.identity==first_identity && data.rasters.entries[2].raster.identity==saved.entries[2].raster.identity && text::next_glyph_snapshot_identity==identity+2,"Only committed victims change identity; pinned hits preserve exact identity and bounded count");
    calls=backend::raster_calls; (void)text::stage_line_raster(data,work,key(1))!!;
    checks::check(backend::raster_calls==calls+1 && work.sources[0].identity!=saved.entries[1].raster.identity,"Reaccessing an evicted key rerasterizes instead of returning a stale buffer");
    text::commit_line_rasters(data,work); work.close();
    *saved=*data.rasters; identity=text::next_glyph_snapshot_identity;
    for (uint i=100;i<164;i++) (void)text::stage_line_raster(data,work,key(i))!!;
    checks::check(work.used==64 && work.count==64,"A completely cold64-key work fits independently of retained entries");
    work.close(); unchanged(data,saved,identity);
    for (uint i=100;i<164;i++) (void)text::stage_line_raster(data,work,key(i))!!;
    text::commit_line_rasters(data,work); work.close();
    bool retained=false; foreach (entry : data.rasters.entries[:data.rasters.count]) if (entry.raster.identity==first_identity) retained=true;
    checks::check(!retained && data.rasters.count==64 && text::next_glyph_snapshot_identity==identity+64,"All64 old mask buffers can be replaced atomically with no current sources pinned");
    scene.glyph_sprite(early,{20,20,{},1},{1,1,1,1})!!;
    char[24] masks; checks::check(copied.copy_masks(0,masks[..])!!==24 && masks[0]==17 && scene.count==1,"Earlier copied sprite and public snapshot survive source-cache eviction");
    copied.release()!!; registry.close()!!; line.release()!!; system.close()!!;
    glyph_raster_probe_checks::reset();
    io::printn("Glyph raster V283 retained64 eviction, pinning, transactional native/atlas failures and copied-owner checks passed");
}

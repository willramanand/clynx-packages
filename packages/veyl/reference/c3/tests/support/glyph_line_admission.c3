module glyph_line_admission_checks;
import text @public, text::backend @public, ui, image, glyph_snapshot_checks, glyph_raster_probe_checks, raster_cache_eviction_checks, std::io, libc;
alias checks=module glyph_snapshot_checks;
alias backend=module text::backend;
fn void run() @noinline
{
    glyph_raster_probe_checks::reset();
    text::TextSystem system; system.init()!!;
    text::FontId font=system.font_id(text::font("GPUI-C3-ShapedProbe")!!)!!;
    char[127] label; foreach (&byte : label) *byte='A';
    text::TextLine line=system.layout_line((String)label[..],20,font)!!;
    checks::check(line.shaped_counts()!!.glyphs==127,"Long checked line retains every shaped glyph");
    text::TextLineData* data=text::line_resource(line)!!;
    backend::RichProbe* probe=data.layout.state;
    // Independent exact options make every synthetic packet distinct, even
    // under the copied-content reuse optimization used by real lines.
    for (uint i=0;i<127;i++) probe.shape_runs[i].font_size=20+(float)i/100;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    ui::GlyphInstance[] instances=mem::new_array(ui::GlyphInstance,128); defer mem::free(instances);
    instances[127].placement.device_x=991;
    text::Atlas* mono=mem::new(text::Atlas); defer mem::free(mono);
    image::Atlas* rgb=mem::new(image::Atlas); defer mem::free(rgb);
    text::LineRasterCache* saved=mem::new(text::LineRasterCache); defer mem::free(saved);
    for (uint mode=0;mode<2;mode++)
    {
        scene.atlas.reset()!!; scene.images.reset()!!; scene.reset();
        text::GlyphRasterMode raster=mode ? text::GlyphRasterMode.SUBPIXEL : text::GlyphRasterMode.OUTLINE;
        uint calls=backend::raster_calls; ulong identity=text::next_glyph_snapshot_identity;
        checks::check(scene.prepare_line_glyphs(line,instances,10,10,1,raster)!!.instances==127 &&
            scene.atlas.glyphs.count==127 && data.rasters.count==64 &&
            backend::raster_calls>=calls+63 && instances[127].placement.device_x==991,
            "Whole127-source A8/RGB0 line uploads every instance while retaining only64 masks");
        scene.glyph_line(instances[:127],{1,1,1,1})!!;
        checks::check(scene.count==127 && (!mode || scene.quads[126].image_mode==7),"Last long-line glyph paints from copied Atlas resources");
        // All old cache entries, both pixel allocations, and caller output
        // survive a destination failure after more than64 native packets.
        *saved=*data.rasters; identity=text::next_glyph_snapshot_identity;
        scene.atlas.reset()!!; scene.images.reset()!!;
        if (mode) { scene.images.x=image::WIDTH-8; scene.images.y=image::HEIGHT-8; scene.images.shelf=0; }
        else { scene.atlas.x=text::WIDTH-8; scene.atlas.y=text::HEIGHT-8; scene.atlas.shelf_height=0; }
        *mono=scene.atlas; *rgb=scene.images; instances[0].placement.device_x=777;
        fault expected=mode ? image::CAPACITY : text::TEXT_FULL;
        checks::check(checks::@fault_is(scene.prepare_line_glyphs(line,instances,10,10,1,raster,1),expected) &&
            !libc::memcmp(saved,data.rasters,text::LineRasterCache::size) && identity==text::next_glyph_snapshot_identity &&
            !libc::memcmp(mono,&scene.atlas,text::Atlas::size) && !libc::memcmp(rgb,&scene.images,image::Atlas::size) &&
            instances[0].placement.device_x==777,"Late long-line A8/RGB0 shelf rejection preserves all retained/cache/Atlas/output bytes");
    }
    text::LineRasterWork* work=mem::new(text::LineRasterWork); defer { work.close(); mem::free(work); }
    *saved=*data.rasters; ulong identity=text::next_glyph_snapshot_identity;
    (void)text::stage_line_raster(data,work,raster_cache_eviction_checks::key(100))!!;
    text::GlyphSnapshotData* first=work.sources[0];
    for (uint i=1;i<text::SHAPED_GLYPH_LIMIT;i++) (void)text::stage_line_raster(data,work,raster_cache_eviction_checks::key(i+100))!!;
    checks::check(work.used==text::SHAPED_GLYPH_LIMIT && work.sources[0]==first && first.masks[0]==17 &&
        checks::@fault_is(text::stage_line_raster(data,work,raster_cache_eviction_checks::key(10000)),text::TEXT_FULL),
        "8192 distinct source keys admit with stable packet pointers;8193 rejects before native extraction");
    text::GlyphAtlasBatch* batch=mem::new(text::GlyphAtlasBatch); defer { batch.close(); mem::free(batch); }
    scene.atlas.reset()!!; scene.images.reset()!!; *mono=scene.atlas; *rgb=scene.images;
    checks::check(checks::@fault_is(text::stage_glyph_batch(&scene.atlas,work.sources[:work.used],batch,&scene.images),text::TEXT_FULL) &&
        batch.count==text::GLYPH_ATLAS_ENTRY_LIMIT && !libc::memcmp(mono,&scene.atlas,text::Atlas::size) &&
        !libc::memcmp(rgb,&scene.images,image::Atlas::size),"8192-source work still obeys the atomic512-entry destination budget");
    work.close(); raster_cache_eviction_checks::unchanged(data,saved,identity);
    // A late old hit remains live while more than64 misses await publication.
    (void)text::stage_line_raster(data,work,saved.entries[0].key)!!;
    first=work.sources[0];
    for (uint i=0;i<65;i++) (void)text::stage_line_raster(data,work,raster_cache_eviction_checks::key(i+10000))!!;
    backend::raster_bad=1;
    checks::check(first==work.sources[0] && first.identity==saved.entries[0].raster.identity &&
        checks::@fault_is(text::stage_line_raster(data,work,raster_cache_eviction_checks::key(11000)),text::TEXT_FAILED),
        "Pinned old hit survives a late native failure after65 pending misses");
    backend::raster_bad=0; work.close(); raster_cache_eviction_checks::unchanged(data,saved,identity);
    // Aggregate pending bytes are checked independently of packet/key counts.
    backend::raster_max_bytes=true;
    for (uint i=0;i<4;i++) (void)text::stage_line_raster(data,work,raster_cache_eviction_checks::key(i+20000))!!;
    checks::check(work.bytes==text::LINE_RASTER_WORK_BYTES && checks::@fault_is(text::stage_line_raster(data,work,raster_cache_eviction_checks::key(20004)),text::TEXT_FULL),"32MiB aggregate pending-mask limit refuses the next valid packet atomically");
    work.close(); raster_cache_eviction_checks::unchanged(data,saved,identity); glyph_raster_probe_checks::reset();
    // The complete prospective destination capacity can publish in one batch;
    // retaining its latest64 packets never shortens the copied destination.
    for (uint i=0;i<text::GLYPH_ATLAS_ENTRY_LIMIT;i++) (void)text::stage_line_raster(data,work,raster_cache_eviction_checks::key(i+30000))!!;
    batch.close(); scene.atlas.reset()!!; scene.images.reset()!!;
    text::stage_glyph_batch(&scene.atlas,work.sources[:work.used],batch,&scene.images)!!;
    text::commit_glyph_batch(&scene.atlas,batch); text::commit_line_rasters(data,work); work.close();
    checks::check(scene.atlas.glyphs.count==512 && scene.atlas.glyphs.layer_count==512 && data.rasters.count==64 &&
        text::next_glyph_snapshot_identity==identity+512,"All512 prospective entries commit together while retained ownership stays64");
    foreach (entry : data.rasters.entries[:data.rasters.count]) checks::check(entry.key.options.palette>=30448 && entry.key.options.palette<=30511,"Cold whole-work retention selects the latest64 pending keys");
    line.release()!!; system.close()!!;
    io::printn("Glyph line V286 whole127 A8/RGB0,8192-source admission,512-entry rollback and32MiB pending-mask checks passed");
}

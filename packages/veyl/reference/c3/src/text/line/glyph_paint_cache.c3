// Private immutable per-line raster packets. Foreground/integer position are
// late paint inputs; cache keys include physical font/glyph and exact raster
// options. Missing masks/IDs/cache entries remain private until bulk commit.
module text;
import text::backend @public, platform;
struct LineRasterKey @private { uint font,glyph; GlyphRasterOptions options; }
struct LineRasterEntry @private { LineRasterKey key; GlyphSnapshotData raster; uint age; }
struct LineRasterCache @private { LineRasterEntry[64] entries; uint count; }
const uint LINE_RASTER_WORK_BYTES=32*1024*1024;
struct LineRasterWork @private
{
    TextLineData* owner;
    LineRasterCache* target; bool fresh;
    // Packet nodes stay address-stable while the small index arrays grow.
    LineRasterEntry*[] pending; uint count;
    GlyphSnapshotData*[] sources; LineRasterKey[] keys; uint used,bytes;
    bool[64] pinned; uint[64] slots; uint retained,first;
}
fn void grow_line_raster_work(LineRasterWork* work) @private
{
    if (work.used<work.sources.len) return;
    uint capacity=work.used ? work.used*2 : 16;
    if (capacity>SHAPED_GLYPH_LIMIT) capacity=SHAPED_GLYPH_LIMIT;
    GlyphSnapshotData*[] sources=mem::new_array(GlyphSnapshotData*,capacity);
    LineRasterKey[] keys=mem::new_array(LineRasterKey,capacity);
    LineRasterEntry*[] pending=mem::new_array(LineRasterEntry*,capacity);
    foreach (i,value : work.sources[:work.used]) sources[i]=value;
    foreach (i,value : work.keys[:work.used]) keys[i]=value;
    foreach (i,value : work.pending[:work.count]) pending[i]=value;
    mem::free(work.sources); mem::free(work.keys); mem::free(work.pending);
    work.sources=sources; work.keys=keys; work.pending=pending;
}
// Reservations belong to this work only. A later cache hit can pin a previously
// reserved victim, so rebuild the plan without changing any retained entry.
fn void plan_line_raster_slots(LineRasterWork* work) @private
{
    uint pins=0; foreach (pin : work.pinned) if (pin) pins++;
    work.retained=work.count<64-pins ? work.count : 64-pins;
    work.first=work.count-work.retained;
    bool[64] reserved;
    foreach (i,&slot : work.slots[:work.retained])
    {
        uint selected=64; uint oldest=0;
        for (uint j=0;j<64;j++)
        {
            if (reserved[j] || work.pinned[j]) continue;
            if (j>=work.target.count) { selected=j; break; }
            if (selected==64 || work.target.entries[j].age>oldest)
            { selected=j; oldest=work.target.entries[j].age; }
        }
        // Keep pinned hits, then the newest pending suffix that fits. Older
        // pending packets remain owned by work until Atlas has copied them.
        assert(selected<64);
        *slot=selected; reserved[selected]=true;
    }
}
fn bool same_raster_key(LineRasterKey a,LineRasterKey b) @private
{
    return a.font==b.font && a.glyph==b.glyph && a.options.font_size==b.options.font_size &&
        a.options.scale==b.options.scale && a.options.phase.x==b.options.phase.x && a.options.phase.y==b.options.phase.y &&
        a.options.palette==b.options.palette && a.options.mode==b.options.mode;
}
fn void close_line_rasters(TextLineData* data) @private
{
    if (!data.rasters) return;
    foreach (&entry : data.rasters.entries[:data.rasters.count]) entry.raster.dispose();
    mem::free(data.rasters); data.rasters=null;
}
fn void LineRasterWork.close(&self)
{
    foreach (entry : self.pending[:self.count]) { entry.raster.dispose(); mem::free(entry); }
    mem::free(self.pending); mem::free(self.sources); mem::free(self.keys);
    if (self.fresh) mem::free(self.target);
    *self={};
}
fn uint? stage_line_raster(TextLineData* data,LineRasterWork* work,LineRasterKey key) @private
{
    // Length-only views retain exactly the same physical glyphs. Keep raster
    // identity and mask ownership at their pinned root, including lazy fills.
    data=physical_line_data(data)!;
    foreach (i,existing : work.keys[:work.used]) if (same_raster_key(existing,key)) return (uint)i;
    if (work.used==SHAPED_GLYPH_LIMIT) return TEXT_FULL~;
    if (!key.options.valid()) return INVALID_TEXT~;
    if (!work.target)
    {
        work.owner=data;
        work.target=data.rasters;
        if (!work.target) { work.target=mem::new(LineRasterCache); work.fresh=true; }
    }
    GlyphSnapshotData* source;
    foreach (i,&entry : work.target.entries[:work.target.count])
    { if (same_raster_key(entry.key,key)) { source=&entry.raster; work.pinned[i]=true; break; } }
    if (!source)
    {
        if (next_glyph_snapshot_identity==ulong::max || (ulong)work.count>=ulong::max-next_glyph_snapshot_identity) return GLYPH_IDENTITY_EXHAUSTED~;
        LineFontInfo font=line_shaped_font(data,key.font)!;
        if (key.glyph>=font.glyph_count) return INVALID_GLYPH_ID~;
        backend::GlyphRasterData* packet=mem::new(backend::GlyphRasterData);
        defer { packet.close(); mem::free(packet); }
        glyph_raster_status(data.layout.shaped_glyph_raster(key.font,key.glyph,key.options,true,packet))!;
        if (!valid_glyph_raster(packet,true) || !glyph_raster_mode_matches(key.options.mode,packet.info.kind)) return TEXT_FAILED~;
        if (packet.info.mask_bytes>LINE_RASTER_WORK_BYTES-work.bytes) return TEXT_FULL~;
        grow_line_raster_work(work);
        LineRasterEntry* entry=mem::new(LineRasterEntry); entry.key=key;
        entry.raster={key.options,packet.info,packet.layers,packet.masks,platform::thread_id(),next_glyph_snapshot_identity+(ulong)work.count};
        packet.masks={}; work.bytes+=entry.raster.info.mask_bytes;
        work.pending[work.count++]=entry; source=&entry.raster;
    }
    grow_line_raster_work(work);
    uint index=work.used++; work.sources[index]=source; work.keys[index]=key;
    plan_line_raster_slots(work);
    return index;
}
fn void commit_line_rasters(TextLineData* ignored,LineRasterWork* work) @private
{
    if (!work.target) return;
    // Bounded generations age only committed work. Failed raster/Atlas work
    // leaves the complete retained cache, including eviction order, untouched.
    foreach (i,&entry : work.target.entries[:work.target.count])
    { if (work.pinned[i]) { entry.age=0; } else if (entry.age<64) { entry.age++; } }
    foreach (i,entry : work.pending[work.first:work.retained])
    {
        uint slot=work.slots[i];
        if (slot<work.target.count) { work.target.entries[slot].raster.dispose(); }
        else { work.target.count++; }
        work.target.entries[slot]=*entry; entry.raster.masks={};
    }
    next_glyph_snapshot_identity+=(ulong)work.count;
    work.owner.rasters=work.target; work.fresh=false;
}

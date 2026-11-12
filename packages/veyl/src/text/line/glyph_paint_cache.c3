// Private immutable per-line raster packets. Foreground/integer position are
// late paint inputs; cache keys include physical font/glyph and exact raster
// options. Missing masks/IDs/cache entries remain private until bulk commit.
module text;
import text::backend @public, platform;
struct LineRasterKey @private { uint font,glyph; GlyphRasterOptions options; }
struct LineRasterEntry @private { LineRasterKey key; GlyphSnapshotData raster; }
struct LineRasterCache @private { LineRasterEntry[64] entries; uint count; }
struct LineRasterWork @private
{
    TextLineData* owner;
    LineRasterCache* target; bool fresh;
    LineRasterEntry[64] pending; uint count;
    GlyphSnapshotData*[64] sources; LineRasterKey[64] keys; uint used;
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
    foreach (&entry : self.pending[:self.count]) entry.raster.dispose();
    if (self.fresh) mem::free(self.target);
    *self={};
}
fn uint? stage_line_raster(TextLineData* data,LineRasterWork* work,LineRasterKey key) @private
{
    // Length-only views retain exactly the same physical glyphs. Keep raster
    // identity and mask ownership at their pinned root, including lazy fills.
    if (data.source.system) data=line_resource(data.source)!;
    foreach (i,existing : work.keys[:work.used]) if (same_raster_key(existing,key)) return (uint)i;
    if (work.used==64) return TEXT_FULL~;
    if (!key.options.valid()) return INVALID_TEXT~;
    if (!work.target)
    {
        work.owner=data;
        work.target=data.rasters;
        if (!work.target) { work.target=mem::new(LineRasterCache); work.fresh=true; }
    }
    GlyphSnapshotData* source;
    foreach (&entry : work.target.entries[:work.target.count])
    { if (same_raster_key(entry.key,key)) { source=&entry.raster; break; } }
    if (!source)
    {
        if (work.count>=64-work.target.count) return TEXT_FULL~;
        if (next_glyph_snapshot_identity==ulong::max || (ulong)work.count>=ulong::max-next_glyph_snapshot_identity) return GLYPH_IDENTITY_EXHAUSTED~;
        LineFontInfo font=line_shaped_font(data,key.font)!;
        if (key.glyph>=font.glyph_count) return INVALID_GLYPH_ID~;
        backend::GlyphRasterData* packet=mem::new(backend::GlyphRasterData);
        defer { packet.close(); mem::free(packet); }
        glyph_raster_status(data.layout.shaped_glyph_raster(key.font,key.glyph,key.options,true,packet))!;
        if (!valid_glyph_raster(packet,true)) return TEXT_FAILED~;
        LineRasterEntry* entry=&work.pending[work.count]; entry.key=key;
        entry.raster={key.options,packet.info,packet.layers,packet.masks,platform::thread_id(),next_glyph_snapshot_identity+(ulong)work.count};
        packet.masks={}; work.count++; source=&entry.raster;
    }
    uint index=work.used++; work.sources[index]=source; work.keys[index]=key;
    return index;
}
fn void commit_line_rasters(TextLineData* ignored,LineRasterWork* work) @private
{
    if (!work.target) return;
    foreach (&entry : work.pending[:work.count])
    { work.target.entries[work.target.count++]=*entry; entry.raster.masks={}; }
    next_glyph_snapshot_identity+=(ulong)work.count;
    work.count=0; work.owner.rasters=work.target; work.fresh=false;
}

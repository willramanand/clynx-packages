// Source-independent A8 glyph tiles. A successful upload retains copied bytes
// and layer values, never a source lease. Upload and Scene paint are separate
// transactions. Selected GPUI atlas concepts: Zed Industries, Apache-2.0.
module text;
import platform, std::math;
excuse { STALE_GLYPH_SPRITE, GLYPH_ATLAS_MOVED }
struct GlyphSprite { ulong atlas,epoch; uint index; }
struct GlyphSpriteInfo { GlyphRasterInfo raster; GlyphRasterOptions options; }
struct GlyphAtlasLayer @private { GlyphRasterLayer raster; uint x,y; }
struct GlyphAtlasEntry @private
{
    ulong source; GlyphSpriteInfo info; GlyphAtlasLayer[GLYPH_RASTER_LAYER_LIMIT] layers;
}
struct GlyphAtlasStorage @private
{
    Atlas* anchor; ulong identity,epoch; uint count; GlyphAtlasEntry[64] entries;
}
ulong next_glyph_atlas_identity=1;
fn void? glyph_atlas_ok(Atlas* atlas) @private
{
    if (atlas.thread!=platform::thread_id()) return WRONG_THREAD~;
    if (!atlas.glyphs.anchor)
    {
        if (atlas.glyphs.identity || atlas.glyphs.epoch || atlas.glyphs.count) return INVALID_TEXT~;
        return;
    }
    if (atlas.glyphs.anchor!=atlas) return GLYPH_ATLAS_MOVED~;
    if (!atlas.glyphs.identity || !atlas.glyphs.epoch || atlas.glyphs.count>atlas.glyphs.entries.len) return INVALID_TEXT~;
}
// Called before color_reset: failure cannot expire only one kind of handle.
fn void? glyph_reset_preflight(Atlas* atlas) @private
{
    if (!atlas.glyphs.anchor)
    {
        if (atlas.glyphs.identity || atlas.glyphs.epoch || atlas.glyphs.count) return INVALID_TEXT~;
        return;
    }
    glyph_atlas_ok(atlas)!;
    if (atlas.glyphs.epoch==ulong::max) return GLYPH_IDENTITY_EXHAUSTED~;
}
fn void glyph_reset_commit(Atlas* atlas) @private
{ if (atlas.glyphs.anchor) { atlas.glyphs.epoch++; atlas.glyphs.count=0; } }
fn GlyphAtlasEntry*? glyph_sprite_resource(Atlas* atlas,GlyphSprite sprite) @private
{
    glyph_atlas_ok(atlas)!;
    if (!atlas.glyphs.anchor || sprite.atlas!=atlas.glyphs.identity || sprite.epoch!=atlas.glyphs.epoch || sprite.index>=atlas.glyphs.count) return STALE_GLYPH_SPRITE~;
    return &atlas.glyphs.entries[sprite.index];
}
fn GlyphSpriteInfo? Atlas.glyph_sprite_info(&self,GlyphSprite sprite) => glyph_sprite_resource(self,sprite)!.info;
// Private batch plan: only prospective entries/placements are copied, never Atlas.
struct GlyphAtlasBatch @private
{
    GlyphAtlasEntry[64] entries; GlyphSnapshotData*[64] sources;
    uint[64] indices; uint count,x,y,shelf;
}
fn void? stage_glyph_batch(Atlas* atlas,GlyphSnapshotData*[] sources,GlyphAtlasBatch* plan) @private
{
    glyph_atlas_ok(atlas)!;
    if (sources.len>64) return TEXT_FULL~;
    plan.x=atlas.x; plan.y=atlas.y; plan.shelf=atlas.shelf_height;
    if (plan.x>WIDTH || plan.y>HEIGHT || plan.shelf>HEIGHT || plan.shelf>HEIGHT-plan.y) return INVALID_TEXT~;
    foreach (i,source : sources)
    {
        bool found=false;
        foreach (j,&entry : atlas.glyphs.entries[:atlas.glyphs.count])
        { if (entry.source==source.identity) { plan.indices[i]=(uint)j; found=true; break; } }
        if (found) continue;
        foreach (j,&entry : plan.entries[:plan.count])
        { if (entry.source==source.identity) { plan.indices[i]=atlas.glyphs.count+(uint)j; found=true; break; } }
        if (found) continue;
        if (plan.count>=64-atlas.glyphs.count) return TEXT_FULL~;
        if (!atlas.glyphs.anchor && next_glyph_atlas_identity==ulong::max) return GLYPH_IDENTITY_EXHAUSTED~;
        GlyphAtlasEntry* staged=&plan.entries[plan.count]; staged.source=source.identity; staged.info={source.info,source.options};
        foreach (j,layer : source.layers[:source.info.layers])
        {
            uint w=layer.bounds.width+2; uint h=layer.bounds.height+2;
            if (w>WIDTH || h>HEIGHT) return TEXT_FULL~;
            if (w>WIDTH-plan.x) { plan.x=0; plan.y+=plan.shelf; plan.shelf=0; }
            if (h>HEIGHT-plan.y) return TEXT_FULL~;
            staged.layers[j]={layer,plan.x+1,plan.y+1}; plan.x+=w; plan.shelf=math::max(plan.shelf,h);
        }
        plan.sources[plan.count]=source; plan.indices[i]=atlas.glyphs.count+plan.count; plan.count++;
    }
}
fn void commit_glyph_batch(Atlas* atlas,GlyphAtlasBatch* plan) @private
{
    if (!plan.count) return;
    foreach (i,&entry : plan.entries[:plan.count])
    {
        GlyphSnapshotData* source=plan.sources[i];
        foreach (tile : entry.layers[:source.info.layers])
        {
            uint w=tile.raster.bounds.width; uint h=tile.raster.bounds.height;
            for (uint row=0;row<h+2;row++) for (uint col=0;col<w+2;col++)
            {
                char value=0;
                if (row && col && row<=h && col<=w) value=source.masks[tile.raster.offset+(row-1)*w+col-1];
                atlas.pixels[(tile.y-1+row)*WIDTH+tile.x-1+col]=value;
            }
        }
    }
    if (!atlas.glyphs.anchor)
    { atlas.glyphs.anchor=atlas; atlas.glyphs.identity=next_glyph_atlas_identity++; atlas.glyphs.epoch=1; }
    foreach (entry : plan.entries[:plan.count]) atlas.glyphs.entries[atlas.glyphs.count++]=entry;
    atlas.x=plan.x; atlas.y=plan.y; atlas.shelf_height=plan.shelf;
}
fn GlyphSprite? Atlas.prepare_glyph(&self,GlyphRasterSnapshot snapshot)
{
    glyph_atlas_ok(self)!;
    GlyphSnapshotData*[1] sources={glyph_snapshot_resource(snapshot)!};
    GlyphAtlasBatch* plan=mem::new(GlyphAtlasBatch); defer mem::free(plan);
    stage_glyph_batch(self,sources[..],plan)!;
    commit_glyph_batch(self,plan);
    return {self.glyphs.identity,self.glyphs.epoch,plan.indices[0]};
}

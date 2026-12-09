// Source-independent A8 and RGB0 glyph tiles. A successful upload retains copied bytes
// and layer values, never a source lease. Upload and Scene paint are separate
// transactions. Selected GPUI atlas concepts: Zed Industries, Apache-2.0.
module text;
import platform, std::math;
import image @public;
excuse { STALE_GLYPH_SPRITE, GLYPH_ATLAS_MOVED }
struct GlyphSprite { ulong atlas,epoch; uint index; }
struct GlyphSpriteInfo { GlyphRasterInfo raster; GlyphRasterOptions options; }
const uint GLYPH_ATLAS_ENTRY_LIMIT=512;
const uint GLYPH_ATLAS_LAYER_LIMIT=1024;
const uint GLYPH_ATLAS_BATCH_LIMIT=SHAPED_GLYPH_LIMIT;
struct GlyphAtlasLayer @private { GlyphRasterLayer raster; uint x,y; }
struct GlyphAtlasEntry @private
{
    ulong source; image::Run image_tile; GlyphSpriteInfo info; uint first_layer,layer_count;
    // Paint-time COLR bitmap: no source/native owner, opacity, or position.
    image::Run emoji_tile; SubpixelSettings emoji_settings; bool emoji_cached;
}
struct GlyphAtlasStorage @private
{
    Atlas* anchor; ulong identity,epoch; uint count,layer_count; GlyphAtlasEntry[GLYPH_ATLAS_ENTRY_LIMIT] entries;
    GlyphAtlasLayer[GLYPH_ATLAS_LAYER_LIMIT] layers;
}
ulong next_glyph_atlas_identity=1;
fn void? glyph_atlas_ok(Atlas* atlas) @private
{
    if (atlas.thread!=platform::thread_id()) return WRONG_THREAD~;
    if (!atlas.glyphs.anchor)
    {
        if (atlas.glyphs.identity || atlas.glyphs.epoch || atlas.glyphs.count || atlas.glyphs.layer_count) return INVALID_TEXT~;
        return;
    }
    if (atlas.glyphs.anchor!=atlas) return GLYPH_ATLAS_MOVED~;
    if (!atlas.glyphs.identity || !atlas.glyphs.epoch || atlas.glyphs.count>atlas.glyphs.entries.len || atlas.glyphs.layer_count>atlas.glyphs.layers.len) return INVALID_TEXT~;
}
// Called before color_reset: failure cannot expire only one kind of handle.
fn void? glyph_reset_preflight(Atlas* atlas) @private
{
    if (!atlas.glyphs.anchor)
    {
        if (atlas.glyphs.identity || atlas.glyphs.epoch || atlas.glyphs.count || atlas.glyphs.layer_count) return INVALID_TEXT~;
        return;
    }
    glyph_atlas_ok(atlas)!;
    if (atlas.glyphs.epoch==ulong::max) return GLYPH_IDENTITY_EXHAUSTED~;
}
fn void glyph_reset_commit(Atlas* atlas) @private
{ if (atlas.glyphs.anchor) { atlas.glyphs.epoch++; atlas.glyphs.count=0; atlas.glyphs.layer_count=0; } }
fn GlyphAtlasEntry*? glyph_sprite_resource(Atlas* atlas,GlyphSprite sprite) @private
{
    glyph_atlas_ok(atlas)!;
    if (!atlas.glyphs.anchor || sprite.atlas!=atlas.glyphs.identity || sprite.epoch!=atlas.glyphs.epoch || sprite.index>=atlas.glyphs.count) return STALE_GLYPH_SPRITE~;
    return &atlas.glyphs.entries[sprite.index];
}
fn GlyphSpriteInfo? Atlas.glyph_sprite_info(&self,GlyphSprite sprite) => glyph_sprite_resource(self,sprite)!.info;
// Borrowed only for the immediate checked paint; no layer pointers are retained.
fn GlyphAtlasLayer[]? glyph_sprite_layers(Atlas* atlas,GlyphSprite sprite) @private
{
    GlyphAtlasEntry* entry=glyph_sprite_resource(atlas,sprite)!;
    if (entry.layer_count!=entry.info.raster.layers || entry.layer_count>GLYPH_RASTER_LAYER_LIMIT ||
        entry.first_layer>atlas.glyphs.layer_count || entry.layer_count>atlas.glyphs.layer_count-entry.first_layer) return INVALID_TEXT~;
    return atlas.glyphs.layers[entry.first_layer:entry.layer_count];
}
// Private batch plan: only prospective entries/placements are copied, never Atlas.
struct GlyphAtlasBatch @private
{
    GlyphAtlasEntry[GLYPH_ATLAS_ENTRY_LIMIT] entries; GlyphSnapshotData*[GLYPH_ATLAS_ENTRY_LIMIT] sources;
    GlyphAtlasLayer[GLYPH_ATLAS_LAYER_LIMIT] layers;
    uint[] indices; uint count,layer_count,x,y,shelf; image::GlyphTileBatch images;
}
fn void GlyphAtlasBatch.close(&self) { mem::free(self.indices); *self={}; }
// Identity remains the first lookup. Independently retained lines may produce
// identical immutable packets; compare every value and copied pixel before
// sharing their sprite. No font/native owner or source pointer is retained.
fn bool same_glyph_sprite_info(GlyphSpriteInfo a,GlyphSnapshotData* b) @private
{
    return same_glyph_raster_bounds(a.raster.bounds,b.info.bounds) && a.raster.layers==b.info.layers &&
        a.raster.mask_bytes==b.info.mask_bytes && a.raster.kind==b.info.kind &&
        bitcast(a.options.font_size,uint)==bitcast(b.options.font_size,uint) &&
        bitcast(a.options.scale,uint)==bitcast(b.options.scale,uint) && a.options.phase.x==b.options.phase.x &&
        a.options.phase.y==b.options.phase.y && a.options.palette==b.options.palette && a.options.mode==b.options.mode;
}
fn bool same_glyph_raster_layer(GlyphRasterLayer a,GlyphRasterLayer b) @private
{
    return same_glyph_raster_bounds(a.bounds,b.bounds) && a.offset==b.offset && a.length==b.length && a.foreground==b.foreground &&
        bitcast(a.color.r,uint)==bitcast(b.color.r,uint) && bitcast(a.color.g,uint)==bitcast(b.color.g,uint) &&
        bitcast(a.color.b,uint)==bitcast(b.color.b,uint) && bitcast(a.color.a,uint)==bitcast(b.color.a,uint);
}
fn bool same_staged_glyph(GlyphSnapshotData* a,GlyphSnapshotData* b) @private
{
    if (!same_glyph_sprite_info({a.info,a.options},b)) return false;
    foreach (i,layer : a.layers[:a.info.layers]) if (!same_glyph_raster_layer(layer,b.layers[i])) return false;
    foreach (i,value : a.masks) if (value!=b.masks[i]) return false;
    return true;
}
fn bool? same_copied_glyph(Atlas* atlas,GlyphAtlasEntry* entry,GlyphSnapshotData* source,image::Atlas* images) @private
{
    if (!same_glyph_sprite_info(entry.info,source)) return false;
    GlyphAtlasLayer[] layers=glyph_sprite_layers(atlas,{atlas.glyphs.identity,atlas.glyphs.epoch,(uint)(entry-&atlas.glyphs.entries[0])})!;
    foreach (i,tile : layers) if (!same_glyph_raster_layer(tile.raster,source.layers[i])) return false;
    if (source.info.kind==GlyphRasterKind.SUBPIXEL)
    {
        if (!images) return GLYPH_RASTER_UNSUPPORTED~;
        image::validate_glyph_tile(images,entry.image_tile)!;
        image::Run tile=entry.image_tile;
        if (tile.width!=source.info.bounds.width || tile.height!=source.info.bounds.height) return INVALID_TEXT~;
        for (uint row=0;row<tile.height;row++) for (uint col=0;col<tile.width*4;col++)
        { if (images.pixels[((tile.y+row)*image::WIDTH+tile.x)*4+col]!=source.masks[row*tile.width*4+col]) return false; }
    }
    else
    {
      foreach (tile : layers)
      {
        uint w=tile.raster.bounds.width; uint h=tile.raster.bounds.height;
        if (tile.x>WIDTH || tile.y>HEIGHT || w>WIDTH-tile.x || h>HEIGHT-tile.y) return INVALID_TEXT~;
        for (uint row=0;row<h;row++) for (uint col=0;col<w;col++)
        { if (atlas.pixels[(tile.y+row)*WIDTH+tile.x+col]!=source.masks[tile.raster.offset+row*w+col]) return false; }
      }
    }
    return true;
}
fn void? stage_glyph_batch(Atlas* atlas,GlyphSnapshotData*[] sources,GlyphAtlasBatch* plan,image::Atlas* images=null) @private
{
    glyph_atlas_ok(atlas)!;
    if (sources.len>GLYPH_ATLAS_BATCH_LIMIT) return TEXT_FULL~;
    // Indices describe all sources, including content aliases. Prospective
    // copied resources remain bounded by the Atlas's existing entry budget.
    mem::free(plan.indices); plan.indices=mem::new_array(uint,sources.len);
    plan.x=atlas.x; plan.y=atlas.y; plan.shelf=atlas.shelf_height;
    if (plan.x>WIDTH || plan.y>HEIGHT || plan.shelf>HEIGHT || plan.shelf>HEIGHT-plan.y) return INVALID_TEXT~;
    foreach (i,source : sources)
    {
        if (!source || !source.identity || !source.options.valid() || source.info.layers>GLYPH_RASTER_LAYER_LIMIT ||
            !valid_glyph_raster_values(source.info,source.layers[:source.info.layers],source.masks,true) ||
            !glyph_raster_mode_matches(source.options.mode,source.info.kind)) return INVALID_TEXT~;
        if (source.thread!=platform::thread_id()) return WRONG_THREAD~;
        bool found=false;
        foreach (j,&entry : atlas.glyphs.entries[:atlas.glyphs.count])
        { if (entry.source==source.identity)
          {
              if (entry.info.raster.kind==GlyphRasterKind.SUBPIXEL)
              { if (!images) return GLYPH_RASTER_UNSUPPORTED~; image::validate_glyph_tile(images,entry.image_tile)!; }
              plan.indices[i]=(uint)j; found=true; break;
          } }
        if (found) continue;
        foreach (j,&entry : plan.entries[:plan.count])
        { if (entry.source==source.identity) { plan.indices[i]=atlas.glyphs.count+(uint)j; found=true; break; } }
        if (found) continue;
        foreach (j,&entry : atlas.glyphs.entries[:atlas.glyphs.count])
        { if (same_copied_glyph(atlas,entry,source,images)!) { plan.indices[i]=(uint)j; found=true; break; } }
        if (found) continue;
        foreach (j,pending : plan.sources[:plan.count])
        { if (same_staged_glyph(pending,source)) { plan.indices[i]=atlas.glyphs.count+(uint)j; found=true; break; } }
        if (found) continue;
        if (plan.count>=GLYPH_ATLAS_ENTRY_LIMIT-atlas.glyphs.count) return TEXT_FULL~;
        if (!atlas.glyphs.anchor && next_glyph_atlas_identity==ulong::max) return GLYPH_IDENTITY_EXHAUSTED~;
        if (source.info.layers>GLYPH_RASTER_LAYER_LIMIT || source.info.layers>GLYPH_ATLAS_LAYER_LIMIT-atlas.glyphs.layer_count-plan.layer_count) return TEXT_FULL~;
        GlyphAtlasEntry* staged=&plan.entries[plan.count]; staged.source=source.identity; staged.info={source.info,source.options};
        staged.first_layer=plan.layer_count; staged.layer_count=source.info.layers;
        if (source.info.kind==GlyphRasterKind.SUBPIXEL)
        {
            if (!images) return GLYPH_RASTER_UNSUPPORTED~;
            if (!plan.images.atlas) image::stage_glyph_tiles(images,&plan.images)!;
            GlyphRasterLayer layer=source.layers[0];
            staged.image_tile=image::reserve_glyph_tile(&plan.images,layer.bounds.width,layer.bounds.height)!;
            plan.layers[plan.layer_count]={layer,staged.image_tile.x,staged.image_tile.y};
        }
        else
        {
            foreach (j,layer : source.layers[:source.info.layers])
            {
                uint w=layer.bounds.width+2; uint h=layer.bounds.height+2;
                if (w>WIDTH || h>HEIGHT) return TEXT_FULL~;
                if (w>WIDTH-plan.x) { plan.x=0; plan.y+=plan.shelf; plan.shelf=0; }
                if (h>HEIGHT-plan.y) return TEXT_FULL~;
                plan.layers[plan.layer_count+(uint)j]={layer,plan.x+1,plan.y+1}; plan.x+=w; plan.shelf=math::max(plan.shelf,h);
            }
        }
        plan.layer_count+=source.info.layers;
        plan.sources[plan.count]=source; plan.indices[i]=atlas.glyphs.count+plan.count; plan.count++;
    }
}
fn void commit_glyph_batch(Atlas* atlas,GlyphAtlasBatch* plan) @private
{
    if (!plan.count) return;
    foreach (i,&entry : plan.entries[:plan.count])
    {
        GlyphSnapshotData* source=plan.sources[i];
        if (source.info.kind==GlyphRasterKind.SUBPIXEL)
        {
            image::Run tile=entry.image_tile; uint w=tile.width; uint h=tile.height;
            for (uint row=0;row<h+2;row++) for (uint col=0;col<w+2;col++) for (uint channel=0;channel<4;channel++)
            {
                char value=0;
                if (row && col && row<=h && col<=w) value=source.masks[((row-1)*w+col-1)*4+channel];
                plan.images.atlas.pixels[((tile.y-1+row)*image::WIDTH+tile.x-1+col)*4+channel]=value;
            }
        }
        else
        {
            foreach (tile : plan.layers[entry.first_layer:entry.layer_count])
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
    }
    image::commit_glyph_tiles(&plan.images);
    if (!atlas.glyphs.anchor)
    { atlas.glyphs.anchor=atlas; atlas.glyphs.identity=next_glyph_atlas_identity++; atlas.glyphs.epoch=1; }
    uint layer_base=atlas.glyphs.layer_count;
    foreach (layer : plan.layers[:plan.layer_count]) atlas.glyphs.layers[atlas.glyphs.layer_count++]=layer;
    foreach (entry : plan.entries[:plan.count])
    { entry.first_layer+=layer_base; atlas.glyphs.entries[atlas.glyphs.count++]=entry; }
    atlas.x=plan.x; atlas.y=plan.y; atlas.shelf_height=plan.shelf;
}
fn GlyphSprite? Atlas.prepare_glyph(&self,GlyphRasterSnapshot snapshot,image::Atlas* images=null)
{
    glyph_atlas_ok(self)!;
    GlyphSnapshotData*[1] sources={glyph_snapshot_resource(snapshot)!};
    GlyphAtlasBatch* plan=mem::new(GlyphAtlasBatch); defer { plan.close(); mem::free(plan); }
    stage_glyph_batch(self,sources[..],plan,images)!;
    commit_glyph_batch(self,plan);
    return {self.glyphs.identity,self.glyphs.epoch,plan.indices[0]};
}

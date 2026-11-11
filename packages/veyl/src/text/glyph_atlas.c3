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
fn GlyphSprite? Atlas.prepare_glyph(&self,GlyphRasterSnapshot snapshot)
{
    glyph_atlas_ok(self)!;
    GlyphSnapshotData* source=glyph_snapshot_resource(snapshot)!;
    foreach (i,&entry : self.glyphs.entries[:self.glyphs.count])
    {
        if (entry.source==source.identity) return {self.glyphs.identity,self.glyphs.epoch,(uint)i};
    }
    if (self.glyphs.count==self.glyphs.entries.len) return TEXT_FULL~;
    if (!self.glyphs.anchor && next_glyph_atlas_identity==ulong::max) return GLYPH_IDENTITY_EXHAUSTED~;
    // Existing text paths share this shelf. Guard arithmetic before staging.
    if (self.x>WIDTH || self.y>HEIGHT || self.shelf_height>HEIGHT || self.shelf_height>HEIGHT-self.y) return INVALID_TEXT~;
    GlyphAtlasEntry* staged=mem::new(GlyphAtlasEntry); defer mem::free(staged);
    staged.source=source.identity; staged.info={source.info,source.options};
    uint x=self.x; uint y=self.y; uint shelf=self.shelf_height;
    foreach (i,layer : source.layers[:source.info.layers])
    {
        uint w=layer.bounds.width+2; uint h=layer.bounds.height+2;
        if (w>WIDTH || h>HEIGHT) return TEXT_FULL~;
        if (w>WIDTH-x) { x=0; y+=shelf; shelf=0; }
        if (h>HEIGHT-y) return TEXT_FULL~;
        staged.layers[i]={layer,x+1,y+1};
        x+=w; shelf=math::max(shelf,h);
    }
    // No fallible operation follows: initialize guard border and body together.
    foreach (tile : staged.layers[:source.info.layers])
    {
        uint w=tile.raster.bounds.width; uint h=tile.raster.bounds.height;
        for (uint row=0;row<h+2;row++) for (uint col=0;col<w+2;col++)
        {
            char value=0;
            if (row && col && row<=h && col<=w) value=source.masks[tile.raster.offset+(row-1)*w+col-1];
            self.pixels[(tile.y-1+row)*WIDTH+tile.x-1+col]=value;
        }
    }
    if (!self.glyphs.anchor)
    { self.glyphs.anchor=self; self.glyphs.identity=next_glyph_atlas_identity++; self.glyphs.epoch=1; }
    uint index=self.glyphs.count++;
    self.glyphs.entries[index]=*staged;
    self.x=x; self.y=y; self.shelf_height=shelf;
    return {self.glyphs.identity,self.glyphs.epoch,index};
}

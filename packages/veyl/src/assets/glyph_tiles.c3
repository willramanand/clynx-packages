// Private shelf reservations for source-independent RGB0 glyph copies. Text
// owns tile metadata; the image Atlas owns the existing shared pixel storage.
module image;
import platform, std::math;
struct GlyphTileBatch @private
{
    Atlas* atlas; uint x,y,shelf; ulong identity,epoch; bool fresh;
}
fn void? stage_glyph_tiles(Atlas* atlas,GlyphTileBatch* plan) @private
{
    if (!atlas) return STALE_RUN~;
    if (atlas.anchor) { atlas_ok(atlas)!; }
    else
    {
        if (atlas.identity || atlas.epoch || atlas.count || atlas.x || atlas.y || atlas.shelf) return STALE_RUN~;
        if (next_atlas_identity==ulong::max) return IDENTITY_EXHAUSTED~;
        plan.fresh=true;
    }
    plan.atlas=atlas; plan.x=atlas.x; plan.y=atlas.y; plan.shelf=atlas.shelf;
    plan.identity=plan.fresh ? next_atlas_identity : atlas.identity; plan.epoch=plan.fresh ? 1 : atlas.epoch;
    if (plan.x>WIDTH || plan.y>HEIGHT || plan.shelf>HEIGHT-plan.y) return CAPACITY~;
}
fn Run? reserve_glyph_tile(GlyphTileBatch* plan,uint width,uint height) @private
{
    uint w=width+2; uint h=height+2;
    if (w>WIDTH || h>HEIGHT) return CAPACITY~;
    if (w>WIDTH-plan.x) { plan.x=0; plan.y+=plan.shelf; plan.shelf=0; }
    if (h>HEIGHT-plan.y) return CAPACITY~;
    Run result={plan.x+1,plan.y+1,width,height,plan.identity,plan.epoch,0};
    plan.x+=w; plan.shelf=math::max(plan.shelf,h); return result;
}
fn void commit_glyph_tiles(GlyphTileBatch* plan) @private
{
    if (!plan.atlas) return;
    Atlas* atlas=plan.atlas;
    if (plan.fresh)
    {
        atlas.anchor=atlas; atlas.identity=next_atlas_identity++; atlas.epoch=1; atlas.thread=platform::thread_id();
    }
    atlas.x=plan.x; atlas.y=plan.y; atlas.shelf=plan.shelf;
}
fn void? validate_glyph_tile(Atlas* atlas,Run run) @private
{
    atlas_ok(atlas)!;
    if (run.page || run.atlas!=atlas.identity || run.epoch!=atlas.epoch || run.x>WIDTH || run.y>HEIGHT ||
        run.width>WIDTH-run.x || run.height>HEIGHT-run.y) return STALE_RUN~;
}

// Opt-in retained mesh-union rasterization. CPU masks belong to the Path's
// checked resource; Scene placements independently retain copied Atlas bytes.
module ui::path;
import std::math;
const AA_CACHE_LIMIT=8;
const AA_CACHE_BYTES=4*1024*1024;
excuse { AA_IDENTITY_EXHAUSTED, STALE_AA_SCENE }
struct AACacheInfo { uint masks; usz bytes; ulong rasterizations,hits; }
struct AAKey @private { float scale,phase_x,phase_y; }
struct AAInfo @private { int x,y; uint width,height; }
struct AAMask @private { AAKey key; AAInfo info; char[] pixels; ulong serial,stamp; bool alive; }
struct AAStorage @private {
    AAMask[AA_CACHE_LIMIT] masks;
    uint count; usz bytes; ulong serial,clock,epoch,rasterizations,hits;
}
struct AAPlan @private {
    Resource* source; AAMask staged; AAMask* mask;
    bool[AA_CACHE_LIMIT] evict; bool fresh;
    uint slot,count; usz bytes; ulong clock;
}
fn void AAStorage.dispose(&self)
{ foreach(&mask:self.masks)mem::free(mask.pixels);*self={}; }
fn void AAPlan.dispose(&self) { mem::free(self.staged.pixels);self.staged.pixels={}; }
fn bool same_aa_key(AAKey a,AAKey b) @private => a.scale==b.scale && a.phase_x==b.phase_x && a.phase_y==b.phase_y;
fn bool valid_aa_key(AAKey key) @private => math::is_finite(key.scale) && key.scale>0 && key.scale<=8 && math::is_finite(key.phase_x) && key.phase_x>=0 && key.phase_x<1 && math::is_finite(key.phase_y) && key.phase_y>=0 && key.phase_y<1;
fn ulong aa_epoch(AAStorage* cache) @private => cache.epoch ? cache.epoch : 1;
fn AACacheInfo? Path.aa_cache_info(self)
{ AAStorage* cache=&resource(self)!.aa;return {cache.count,cache.bytes,cache.rasterizations,cache.hits}; }
// Clears CPU masks only. Existing copied Scene paint remains drawable. A new
// epoch prevents a later preparation from aliasing old Scene placement keys.
fn void? Path.clear_aa_cache(self)
{
    AAStorage* cache=&resource(self)!.aa;
    ulong epoch=aa_epoch(cache);if(epoch==ulong::max)return AA_IDENTITY_EXHAUSTED~;
    foreach(&mask:cache.masks){mem::free(mask.pixels);*mask={};}
    cache.count=0;cache.bytes=0;cache.clock=0;cache.epoch=epoch+1;
}

// Immutable copied grayscale/COLR/RGB0 packets; explicit main-thread leases. Selected
// GPUI glyph raster concepts: Zed Industries, Apache-2.0. Assignment aliases a
// lease; only clone retains. Registries must remain address-stable and outlive
// every owner/weak value, including after close. No native references are kept.
module text;
import ownership, ownership::lease @public, platform, libc, std::math, text::backend @public;
excuse { GLYPH_REGISTRY_CLOSED, GLYPH_REGISTRY_MOVED, GLYPH_REGISTRY_INITIALIZED, GLYPH_IDENTITY_EXHAUSTED }
struct GlyphSnapshotData @private
{
    GlyphRasterOptions options; GlyphRasterInfo info;
    GlyphRasterLayer[GLYPH_RASTER_LAYER_LIMIT] layers; char[] masks;
    uint thread; ulong identity;
}
fn void GlyphSnapshotData.dispose(&self)
{
    if (self.thread!=platform::thread_id()) libc::abort();
    mem::free(self.masks); *self={};
}
alias GlyphSnapshotLeases=lease::Registry{GlyphSnapshotData};
alias GlyphSnapshotOwner=lease::Owner{GlyphSnapshotData};
alias GlyphSnapshotWeak=lease::Weak{GlyphSnapshotData};
struct GlyphRasterRegistry { GlyphRasterRegistry* anchor; GlyphSnapshotLeases* leases; uint thread; bool closed; }
struct GlyphRasterSnapshot { GlyphRasterRegistry* registry; GlyphSnapshotOwner token; }
struct WeakGlyphRasterSnapshot { GlyphRasterRegistry* registry; GlyphSnapshotWeak token; }
ulong next_glyph_snapshot_identity=1;
fn void? glyph_registry_ok(GlyphRasterRegistry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return GLYPH_REGISTRY_CLOSED~;
    if (registry.anchor!=registry) return GLYPH_REGISTRY_MOVED~;
    if (registry.thread!=platform::thread_id()) return WRONG_THREAD~;
}
fn GlyphSnapshotData*? glyph_snapshot_resource(GlyphRasterSnapshot snapshot) @private
{
    if (!snapshot.registry) return ownership::STALE_HANDLE~;
    glyph_registry_ok(snapshot.registry)!;
    if (!snapshot.registry.leases || snapshot.token.registry!=snapshot.registry.leases) return ownership::STALE_HANDLE~;
    return lease::access{GlyphSnapshotData}(snapshot.token);
}
fn void? GlyphRasterRegistry.init(&self)
{
    if (self.anchor) return GLYPH_REGISTRY_INITIALIZED~;
    self.anchor=self; self.thread=platform::thread_id();
}
fn void? GlyphRasterRegistry.close(&self)
{
    glyph_registry_ok(self)!;
    if (self.leases) { self.leases.close()!; mem::free(self.leases); self.leases=null; }
    self.closed=true;
}
// Transfer a staged packet only after registry admission. On fault the caller
// still owns its staged masks and remains responsible for closing them.
fn GlyphRasterSnapshot? publish_glyph_snapshot(GlyphRasterRegistry* registry,GlyphRasterOptions options,backend::GlyphRasterData* packet) @private
{
    glyph_registry_ok(registry)!;
    if (next_glyph_snapshot_identity==ulong::max) return GLYPH_IDENTITY_EXHAUSTED~;
    if (!registry.leases) registry.leases=mem::new(GlyphSnapshotLeases);
    GlyphSnapshotData* candidate=mem::new(GlyphSnapshotData); defer mem::free(candidate);
    candidate.options=options; candidate.info=packet.info; candidate.layers=packet.layers;
    candidate.masks=packet.masks; candidate.thread=registry.thread; candidate.identity=next_glyph_snapshot_identity;
    GlyphSnapshotOwner token=registry.leases.new(*candidate)!;
    next_glyph_snapshot_identity++; packet.masks={};
    return {registry,token};
}
fn GlyphRasterSnapshot? glyph_raster_snapshot(GlyphRasterRegistry* registry,GlyphRasterOptions options,GlyphRasterInfo info,char[] masks,GlyphRasterLayer[] layers)
{
    glyph_registry_ok(registry)!;
    if (!options.valid() || !valid_glyph_raster_values(info,layers,masks,true) || !glyph_raster_mode_matches(options.mode,info.kind)) return INVALID_TEXT~;
    backend::GlyphRasterData* staged=mem::new(backend::GlyphRasterData);
    defer { staged.close(); mem::free(staged); }
    staged.info=info; foreach (i,layer : layers) staged.layers[i]=layer;
    staged.masks=mem::new_array(char,masks.len);
    foreach (i,byte : masks) staged.masks[i]=byte;
    return publish_glyph_snapshot(registry,options,staged);
}
fn GlyphRasterSnapshot? TextLine.snapshot_shaped_glyph(self,GlyphRasterRegistry* registry,ShapedFontId font,ShapedGlyphId glyph,GlyphRasterOptions options)
{
    glyph_registry_ok(registry)!;
    TextLineData* data=glyph_raster_resource(self,font,glyph,options)!;
    backend::GlyphRasterData* staged=mem::new(backend::GlyphRasterData);
    defer { staged.close(); mem::free(staged); }
    glyph_raster_status(data.layout.shaped_glyph_raster(font.index,glyph.value,options,true,staged))!;
    if (!valid_glyph_raster(staged,true) || !glyph_raster_mode_matches(options.mode,staged.info.kind)) return TEXT_FAILED~;
    return publish_glyph_snapshot(registry,options,staged);
}
fn GlyphRasterInfo? GlyphRasterSnapshot.info(self) => glyph_snapshot_resource(self)!.info;
fn GlyphRasterOptions? GlyphRasterSnapshot.options(self) => glyph_snapshot_resource(self)!.options;
fn uint? GlyphRasterSnapshot.copy_masks(self,uint start,char[] output)
{
    GlyphSnapshotData* data=glyph_snapshot_resource(self)!;
    if (start>data.info.mask_bytes) return INVALID_TEXT~;
    uint count=(uint)math::min((sz)(data.info.mask_bytes-start),output.len);
    foreach (i,byte : data.masks[start:count]) output[i]=byte;
    return count;
}
fn uint? GlyphRasterSnapshot.copy_layers(self,uint start,GlyphRasterLayer[] output)
{
    GlyphSnapshotData* data=glyph_snapshot_resource(self)!;
    if (start>data.info.layers) return INVALID_TEXT~;
    uint count=(uint)math::min((sz)(data.info.layers-start),output.len);
    foreach (i,layer : data.layers[start:count]) output[i]=layer;
    return count;
}
fn GlyphRasterSnapshot? GlyphRasterSnapshot.clone(self)
{ (void)glyph_snapshot_resource(self)!; return {self.registry,self.token.clone()!}; }
fn GlyphRasterSnapshot GlyphRasterSnapshot.take(&self)
{ GlyphRasterSnapshot result=*self; *self={}; return result; }
fn void? GlyphRasterSnapshot.release(&self)
{ (void)glyph_snapshot_resource(*self)!; self.token.release()!; *self={}; }
fn void GlyphRasterSnapshot.dispose(&self) { if (self.registry) self.release()!!; }
fn WeakGlyphRasterSnapshot? GlyphRasterSnapshot.downgrade(self)
{ (void)glyph_snapshot_resource(self)!; return {self.registry,self.token.downgrade()!}; }
fn GlyphRasterSnapshot? WeakGlyphRasterSnapshot.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    glyph_registry_ok(self.registry)!;
    if (!self.registry.leases || self.token.registry!=self.registry.leases) return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}

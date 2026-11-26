module glyph_snapshot_checks;
import text @public, ownership, std::io, libc;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("GLYPH SNAPSHOT V182 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn text::GlyphRasterSnapshot tiny(text::GlyphRasterRegistry* registry)
{
    char[4] masks={0,64,128,255};
    text::GlyphRasterLayer[1] layers={{{-1,-2,2,2},0,4,{1,1,1,1},true}};
    return text::glyph_raster_snapshot(registry,text::glyph_raster_options(20),{{-1,-2,2,2},1,4,text::GlyphRasterKind.OUTLINE},masks[..],layers[..])!!;
}
fn void run() @noinline
{
    text::GlyphRasterRegistry registry; registry.init()!!;
    check(!registry.leases,"Registry init does not put the64 object payloads on the caller stack");
    char[4] masks={0,64,128,255}; text::GlyphRasterLayer[1] layers={{{-1,-2,2,2},0,4,{1,1,1,1},true}};
    text::GlyphRasterInfo info={{-1,-2,2,2},1,4,text::GlyphRasterKind.OUTLINE};
    text::GlyphRasterOptions options=text::glyph_raster_options(20,1.25f); options.phase.x=3;
    text::GlyphRasterSnapshot snapshot=text::glyph_raster_snapshot(&registry,options,info,masks[..],layers[..])!!;
    ulong identity=text::glyph_snapshot_resource(snapshot)!!.identity;
    masks[1]=7; layers[0].bounds.x=200; options.phase.x=0; info.bounds.x=200;
    char[5] copied={73,73,73,73,73}; text::GlyphRasterLayer[2] metadata; metadata[1].offset=73;
    check(snapshot.copy_masks(1,copied[..])!!==3 && copied[0]==64 && copied[2]==255 && copied[3]==73 &&
        snapshot.copy_layers(0,metadata[..])!!==1 && metadata[0].bounds.x==-1 && metadata[1].offset==73 &&
        snapshot.info()!!.bounds.x==-1 && snapshot.options()!!.phase.x==3,
        "Snapshot copies masks/layers/options and returns bounded chunks without borrowing caller storage");
    copied[0]=73;
    check(@fault_is(snapshot.copy_masks(5,copied[..]),text::INVALID_TEXT) && copied[0]==73 &&
        snapshot.copy_masks(4,copied[..])!!==0 && snapshot.copy_layers(1,metadata[..])!!==0,"Invalid start is atomic; exact-end chunks are empty");
    text::GlyphRasterSnapshot alias_copy=snapshot; text::GlyphRasterSnapshot clone=snapshot.clone()!!;
    text::WeakGlyphRasterSnapshot weak=snapshot.downgrade()!!;
    snapshot.release()!!;
    check(@fault_is(alias_copy.info(),ownership::STALE_HANDLE),"Assignment does not retain an owner lease");
    text::GlyphRasterSnapshot upgraded=weak.upgrade()!!;
    check(text::glyph_snapshot_resource(upgraded)!!.identity==identity,"Clone/weak upgrade retain the same immutable cache identity");
    text::GlyphRasterSnapshot moved=clone.take(); check(@fault_is(clone.info(),ownership::STALE_HANDLE),"Take clears the original owner value");
    check(@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Close refuses outstanding independent leases");
    uint thread=registry.thread; registry.thread++;
    check(@fault_is(moved.info(),text::WRONG_THREAD) && @fault_is(weak.upgrade(),text::WRONG_THREAD),"Thread checks cover owners and weak upgrades in ordinary code"); registry.thread=thread;
    text::GlyphRasterRegistry copied_registry=registry;
    check(@fault_is(copied_registry.close(),text::GLYPH_REGISTRY_MOVED),"Moved registry rejects without touching the original heap");
    moved.dispose(); moved.dispose(); upgraded.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Last release retires immutable buffers and weak upgrades");
    text::GlyphRasterSnapshot replacement=tiny(&registry);
    check(text::glyph_snapshot_resource(replacement)!!.identity!=identity && @fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Slot reuse never reuses snapshot resource identity or revives a weak reference"); replacement.release()!!;
    ulong next=text::next_glyph_snapshot_identity; text::next_glyph_snapshot_identity=ulong::max;
    check(@fault_is(text::glyph_raster_snapshot(&registry,text::glyph_raster_options(20),{},{},{}),text::GLYPH_IDENTITY_EXHAUSTED),"Identity exhaustion refuses publication"); text::next_glyph_snapshot_identity=next;
    // Invalid copied packets cannot publish a lease or change source buffers.
    info={{-1,-2,2,2},1,4,text::GlyphRasterKind.OUTLINE}; layers[0]={{-1,-2,2,2},0,4,{1,1,1,1},true};
    for (uint bad=0;bad<7;bad++)
    {
        text::GlyphRasterInfo malformed=info; text::GlyphRasterLayer[1] local=layers; text::GlyphRasterOptions invalid=text::glyph_raster_options(20);
        switch (bad)
        {
            case 0: malformed.layers=65;
            case 1: malformed.mask_bytes=5;
            case 2: local[0].offset=1;
            case 3: local[0].color.a=bitcast(0x7fc00000U,float);
            case 4: local[0].foreground=false;
            case 5: malformed.bounds.x=0;
            case 6: invalid.phase.x=4;
        }
        check(@fault_is(text::glyph_raster_snapshot(&registry,invalid,malformed,masks[..],local[..]),text::INVALID_TEXT) &&
            text::next_glyph_snapshot_identity==next && masks[1]==7,"Malformed authored packet leaves source/identity untouched");
    }
    text::GlyphRasterSnapshot[64] owners;
    foreach (&owner : owners) *owner=tiny(&registry);
    next=text::next_glyph_snapshot_identity;
    check(@fault_is(text::glyph_raster_snapshot(&registry,text::glyph_raster_options(20),{},{},{}),ownership::CAPACITY) && text::next_glyph_snapshot_identity==next,"Object64 capacity refuses publication without consuming an identity");
    foreach (&owner : owners) owner.release()!!;
    owners[0]=tiny(&registry);
    text::GlyphRasterSnapshot[255] clones; foreach (&owner : clones) *owner=owners[0].clone()!!;
    check(@fault_is(owners[0].clone(),ownership::CAPACITY) && @fault_is(text::glyph_raster_snapshot(&registry,text::glyph_raster_options(20),{},{},{}),ownership::CAPACITY),"Lease256 capacity cleans unpublished candidates and preserves original owner");
    foreach (&owner : clones) owner.release()!!; owners[0].release()!!;
    char[] maximum=mem::new_array(char,text::GLYPH_RASTER_BYTES); defer mem::free(maximum);
    maximum[maximum.len-1]=231;
    text::GlyphRasterLayer[4] large_layers;
    foreach (i,&layer : large_layers) *layer={{0,0,2048,1024},(uint)i*2048*1024,2048*1024,{1,1,1,1},true};
    options=text::glyph_raster_options(20); options.mode=text::GlyphRasterMode.PREFER_COLR;
    text::GlyphRasterSnapshot large=text::glyph_raster_snapshot(&registry,options,{{0,0,2048,1024},4,text::GLYPH_RASTER_BYTES,text::GlyphRasterKind.COLR},maximum,large_layers[..])!!;
    maximum[maximum.len-1]=0; char[1] tail;
    check(large.copy_masks(text::GLYPH_RASTER_BYTES-1,tail[..])!!==1 && tail[0]==231,"Maximum8MiB packet is independently copied without stack-sized staging"); large.release()!!;
    registry.leases.slots[0].generation=ulong::max;
    check(@fault_is(text::glyph_raster_snapshot(&registry,text::glyph_raster_options(20),{},{},{}),ownership::GENERATION_EXHAUSTED),"Exhausted internal object generation cannot publish a candidate");
    registry.close()!!;
    check(!registry.leases && @fault_is(weak.upgrade(),text::GLYPH_REGISTRY_CLOSED) && @fault_is(registry.init(),text::GLYPH_REGISTRY_INITIALIZED),"Close frees heap storage and checked weak values reject without dereferencing freed leases");
    io::printn("Glyph snapshot V182 ownership/copy/capacity checks passed");
}

// Portable copied-display validation. Native enumeration is tested separately.
module display_checks;
import platform::displays @public, std::io, libc;
alias displays=module platform::displays;
fn void check(bool value,String message)
{
    if (!value) { io::eprintfn("DISPLAY V174 CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression,fault expected)
{
    if (catch err=#expression) return err==expected;
    return false;
}
fn Info information(uint index,bool primary=false)
{
    Info result={.bounds={(int)index*1920,0,1920,1080},.work_area={(int)index*1920,0,1920,1040},
        .name_length=3,.preferred_scale_percent=100,.primary=primary};
    result.name_storage[0]='D'; result.name_storage[1]=(char)('0'+index/10); result.name_storage[2]=(char)('0'+index%10);
    return result;
}
fn Snapshot specimen(uint length=2)
{
    Snapshot result={.identity=71,.awareness=DpiAwareness.PER_MONITOR,.length=length};
    for (uint i=0;i<length && i<displays::LIMIT;i++) result.entries[i]=information(i,i==0);
    if (length>1)
    {
        result.entries[1].bounds.x=-1920; result.entries[1].work_area.x=-1920;
        result.entries[1].preferred_scale_percent=150;
    }
    return result;
}
fn void copied_values()
{
    Snapshot source=specimen(); check(source.valid() && source.count()!!==2,"Copied snapshot validates primary, scale and negative monitor coordinates");
    DisplayId first=source.id(0)!!; DisplayId second=source.id(1)!!;
    check(first.index==1 && second.index==2 && source.primary()!!.equals(first),"IDs use checked one-based indexes scoped to snapshot identity");
    Info copied=source.info(second)!!;
    check(copied.bounds.x==-1920 && copied.preferred_scale()!!==1.5f,"Info is a copied value with explicit preferred resource scale");
    Snapshot independent=source; independent.identity++;
    check(@fault_is(independent.info(first),displays::STALE_DISPLAY) && source.info(first)!!.primary,"Another capture cannot interpret an old snapshot ID");
    Snapshot same=source;
    check(same.info(first)!!.primary,"Ordinary copied snapshots retain the same copied ID domain without leases");
    source.entries[1].name_storage[0]='X';
    char[displays::NAME_LIMIT] name;
    check(copied.copy_name(name[..])!!==3 && (String)name[:3]=="D01","Copied Info name remains independent of source edits");
    name[0]=89;
    check(@fault_is(copied.copy_name(name[:2]),displays::CAPACITY) && name[0]==89,"Short name buffer fails before caller writes");
    check(@fault_is(source.id(2),displays::STALE_DISPLAY) && @fault_is(source.info({source.identity,0}),displays::STALE_DISPLAY) &&
        @fault_is(source.info({0,1}),displays::STALE_DISPLAY),"Out-of-range/zero/foreign copied IDs reject");
    Info[3] output; uint written=99;
    source.copy(1,output[..],&written)!!;
    check(written==1 && output[0].bounds.x==-1920,"Chunk copy reports exactly the remaining copied records");
    written=99; source.copy(2,output[:0],&written)!!;
    check(!written,"Empty end chunk performs no record writes");
    written=99;
    check(@fault_is(source.copy(3,output[..],&written),displays::INVALID_SNAPSHOT) && written==99,"Invalid chunk origin preserves count output");
    Snapshot overlap=specimen(3);
    overlap.copy(0,overlap.entries[1:2],&written)!!;
    check(written==2 && overlap.entries[1].name_storage[2]=='0' && overlap.entries[2].name_storage[2]=='1',
        "Overlapping caller slices copy through independent validated scratch");
    Snapshot empty=specimen(0);
    check(empty.count()!!==0 && @fault_is(empty.primary(),displays::NO_PRIMARY) && @fault_is(empty.id(0),displays::STALE_DISPLAY),
        "Empty successful snapshots have no primary or valid display IDs");
}
fn void malformed_values()
{
    Snapshot source=specimen(); Info[2] output; output[0].name_storage[0]=88; uint written=99;
    source.entries[1].preferred_scale_percent=999;
    check(!source.valid() && @fault_is(source.copy(0,output[..],&written),displays::INVALID_SNAPSHOT) && written==99 && output[0].name_storage[0]==88,
        "Later malformed metadata rejects a whole chunk before any caller writes");
    source=specimen(); source.entries[1].primary=true; check(!source.valid(),"Duplicate primary is malformed");
    source=specimen(); source.entries[0].primary=false; check(!source.valid(),"Nonempty missing-primary snapshot is malformed");
    source=specimen(); source.entries[1].name_storage=source.entries[0].name_storage;
    check(!source.valid(),"Duplicate display names are malformed within one capture");
    source=specimen(); source.awareness=bitcast((uint)3,DpiAwareness); check(!source.valid(),"Unknown copied awareness enum rejects");
    source=specimen(); source.length=displays::LIMIT+1; check(!source.valid(),"Oversized copied count rejects before entries are read");
    source=specimen(); source.identity=0; check(!source.valid(),"Unpublished zero identity rejects");
    source=specimen(); source.entries[0].work_area.x=-1; check(!source.valid(),"Work area cannot extend beyond its display");
    source=specimen(); source.entries[0].bounds.width=0; check(!source.valid(),"Empty display rectangles reject");
    source=specimen(); source.entries[0].bounds.x=int::max; check(!source.valid(),"Coordinate extent overflow rejects with wide arithmetic");
    source=specimen(); source.entries[0].name_length=displays::NAME_LIMIT+1; check(!source.valid(),"Oversized name length rejects before byte access");
    source=specimen(); source.entries[0].name_storage[0]=0; check(!source.valid(),"Embedded NUL display names reject");
    source=specimen(); source.entries[0].name_storage[0]=0xff; check(!source.valid(),"Malformed copied UTF8 names reject");
    source=specimen(displays::LIMIT); check(source.valid(),"All64 copied displays fit the fixed snapshot bound");
    ulong before=displays::capture_sequence.load(); displays::capture_sequence.store(ulong::max);
    check(@fault_is(displays::claim_identity(),displays::GENERATION_EXHAUSTED),"Capture identities reject overflow without wrapping");
    displays::capture_sequence.store(before);
}
fn void run()
{
    copied_values(); malformed_values();
    io::printn("Display V174 copied-value checks passed: snapshot IDs, name/chunk copies, geometry, scale, primary, malformed values and overflow");
}

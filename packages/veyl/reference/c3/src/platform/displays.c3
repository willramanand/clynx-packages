// Copied display contracts adapted from pinned GPUI PlatformDisplay/app.rs.
// Zed Industries, Apache-2.0; original C3 snapshots and checked IDs.
module platform::displays;
import platform::displays::adapter @public, text::unicode, std::atomic @public, std::math;
alias adapter=module platform::displays::adapter;
const LIMIT=64;
const NAME_LIMIT=128;
excuse { INVALID_SNAPSHOT, STALE_DISPLAY, CAPACITY, PLATFORM_FAILED, UNAVAILABLE, GENERATION_EXHAUSTED, NO_PRIMARY }
enum DpiAwareness : uint { UNAWARE, SYSTEM, PER_MONITOR }
// Rectangles use the capturing caller's screen-coordinate space. The captured
// awareness identifies its virtualization mode; these are not universal device
// pixels or automatically normalized logical coordinates across monitors.
struct Rect { int x,y; uint width,height; }
struct DisplayId { ulong snapshot; uint index; }
struct Info
{
    Rect bounds,work_area;
    char[NAME_LIMIT] name_storage;
    uint name_length,preferred_scale_percent;
    bool primary;
    bool refresh_interval_known;
    ulong refresh_interval_ns;
}
struct Snapshot { ulong identity; DpiAwareness awareness; uint length; Info[LIMIT] entries; }
Atomic{ulong} capture_sequence @private;
fn ulong? claim_identity() @private
{
    ulong previous=capture_sequence.load();
    while (true)
    {
        if (previous==ulong::max) return GENERATION_EXHAUSTED~;
        if (capture_sequence.compare_exchange(&previous,previous+1)) return previous+1;
    }
}
fn bool scale_valid(uint percent) @private
{
    uint[16] allowed={100,120,125,140,150,160,175,180,200,225,250,300,350,400,450,500};
    foreach (value : allowed) if (percent==value) return true;
    return false;
}
fn bool rect_valid(Rect rect) @private => rect.width>0 && rect.height>0 &&
    (long)rect.x+(long)rect.width<=int::max && (long)rect.y+(long)rect.height<=int::max;
fn bool Info.valid(&self)
{
    // Pinned Windows integer current-mode rates >=2Hz become a rounded
    // Duration, possibly zero at extreme source rates. Unknown is canonical0.
    if(!self.refresh_interval_known && self.refresh_interval_ns)return false;
    if (!rect_valid(self.bounds) || !rect_valid(self.work_area) || !self.name_length || self.name_length>NAME_LIMIT || !scale_valid(self.preferred_scale_percent)) return false;
    if (self.work_area.x<self.bounds.x || self.work_area.y<self.bounds.y ||
        (long)self.work_area.x+(long)self.work_area.width>(long)self.bounds.x+(long)self.bounds.width ||
        (long)self.work_area.y+(long)self.work_area.height>(long)self.bounds.y+(long)self.bounds.height) return false;
    String name=(String)self.name_storage[:self.name_length];
    if (!unicode::valid_utf8(name)) return false;
    foreach (byte : name) if (byte<32 || byte==127) return false;
    return true;
}
fn bool same_name(Info* a,Info* b) @private
{
    if (a.name_length!=b.name_length) return false;
    for (uint i=0;i<a.name_length;i++) if (a.name_storage[i]!=b.name_storage[i]) return false;
    return true;
}
fn bool valid_capture(Snapshot* value) @private
{
    if (!value || value.length>LIMIT || (uint)value.awareness>(uint)DpiAwareness.PER_MONITOR) return false;
    uint primary=0;
    for (uint i=0;i<value.length;i++)
    {
        if (!value.entries[i].valid()) return false;
        if (value.entries[i].primary) primary++;
        for (uint j=0;j<i;j++) if (same_name(&value.entries[i],&value.entries[j])) return false;
    }
    // An empty desktop snapshot is allowed; a nonempty snapshot must identify
    // exactly one primary display. Missing/duplicate primary is malformed.
    return value.length ? primary==1 : primary==0;
}
fn bool Snapshot.valid(&self) => self.identity!=0 && valid_capture(self);
fn void? capture(Snapshot* output)
{
    if (!output) return INVALID_SNAPSHOT~;
    Snapshot* staged=mem::new(Snapshot); defer mem::free(staged);
    adapter::capture(staged)!;
    if (staged.length>LIMIT) return CAPACITY~;
    if (!valid_capture(staged)) return INVALID_SNAPSHOT~;
    staged.identity=claim_identity()!;
    *output=*staged;
}
fn bool DisplayId.equals(self,DisplayId other) => self.snapshot==other.snapshot && self.index==other.index;
fn uint? Snapshot.count(&self)
{
    if (!self.valid()) return INVALID_SNAPSHOT~;
    return self.length;
}
fn DisplayId? Snapshot.id(&self,uint index)
{
    if (!self.valid()) return INVALID_SNAPSHOT~;
    if (index>=self.length) return STALE_DISPLAY~;
    return {self.identity,index+1};
}
fn DisplayId? Snapshot.primary(&self)
{
    if (!self.valid()) return INVALID_SNAPSHOT~;
    for (uint i=0;i<self.length;i++) if (self.entries[i].primary) return (DisplayId){self.identity,i+1};
    return NO_PRIMARY~;
}
fn Info? Snapshot.info(&self,DisplayId id)
{
    if (!self.valid()) return INVALID_SNAPSHOT~;
    if (id.snapshot!=self.identity || !id.index || id.index>self.length) return STALE_DISPLAY~;
    return self.entries[id.index-1];
}
fn void? Snapshot.copy(&self,uint first,Info[] output,uint* written)
{
    if (!self.valid() || !written || first>self.length) return INVALID_SNAPSHOT~;
    uint count=(uint)math::min(output.len,(sz)(self.length-first));
    // Copy through independent scratch to support overlapping caller slices.
    Info[] staged=mem::new_array(Info,count); defer mem::free(staged);
    for (uint i=0;i<count;i++) staged[i]=self.entries[first+i];
    for (uint i=0;i<count;i++) output[i]=staged[i];
    *written=count;
}
fn uint? Info.copy_name(self,char[] output)
{
    if (!self.valid()) return INVALID_SNAPSHOT~;
    if (output.len<self.name_length) return CAPACITY~;
    for (uint i=0;i<self.name_length;i++) output[i]=self.name_storage[i];
    return self.name_length;
}
// Preferred monitor resource scale. This does not establish a window's actual
// DPI or authorize applying one monitor scale to global desktop coordinates.
fn float? Info.preferred_scale(self)
{
    if (!self.valid()) return INVALID_SNAPSHOT~;
    return (float)self.preferred_scale_percent/100;
}

module platform::displays::adapter @private;
// Target-selected capture writes only independent unpublished copied values.

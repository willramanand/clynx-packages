// Private bridge for transactional element frames. No native ABI or borrowed
// model pointer is part of the public list API.
module ui::list;
import gpui @public, ownership::lease @public;
struct Capture @private
{
    State owner; Data* data; bool changed, provisional;
    uint provisional_count;
    bool[ITEM_LIMIT] provisional_rows;
}
fn Capture*? capture(State state, gpui::App* app) @private
{
    Data* old=write_access(state)!;
    if (state.registry.app != app || state.registry.app_identity != app.identity) return gpui::WRONG_APP~;
    State pin=state.clone()!; defer catch pin.release()!!;
    Capture* result=mem::new(Capture); result.owner=pin.take();
    result.data=mem::new(Data); *result.data=*old;
    lease::access{Resource}(result.owner.token)!.captured=true;
    return result;
}
fn void? capture_changed(Capture* capture) @private
{
    if (!capture.changed)
    {
        if (capture.data.revision == ulong::max) return GENERATION_EXHAUSTED~;
        capture.data.revision++; capture.changed=true;
    }
}
fn void? capture_width(Capture* capture, float width, bool unconstrained) @private
{
    if (capture.data.layout_known && capture.data.layout_width == width && capture.data.layout_unconstrained == unconstrained) return;
    capture_changed(capture)!;
    capture.data.layout_width=width; capture.data.layout_known=true; capture.data.layout_unconstrained=unconstrained;
    capture.provisional=false; capture.provisional_count=0; capture.provisional_rows={};
    for (uint i=0;i<capture.data.count;i++) capture.data.items[i].measured=false;
    rebuild(capture.data)!;
}
fn void? capture_measure(Capture* capture, uint index, Size size, bool ready=true) @private
{
    if (!valid_size(size)) return INVALID_SIZE~;
    bool predicate=measurement_ready(capture,index)!;ready=ready && predicate;
    if (capture.provisional_rows[index] != !ready)
    {
        if (ready) { capture.provisional_count--; }
        else { capture.provisional_count++; }
        capture.provisional_rows[index]=!ready;
    }
    capture.provisional=capture.provisional_count > 0;
    Item* item=&capture.data.items[index];
    if (item.known && item.measured == ready && item.size.width == size.width && item.size.height == size.height) return;
    capture_changed(capture)!;
    item.size=size; item.known=true; item.measured=ready;
    rebuild(capture.data)!;
}
fn void drop_capture(Capture** pointer, bool commit=false) @private
{
    Capture* capture=*pointer; if (!capture) return;
    Resource* resource=lease::access{Resource}(capture.owner.token)!!;
    if (commit && capture.changed)
    {
        mem::free(resource.data); resource.data=capture.data; capture.data=null;
        capture.owner.registry.app.invalidate()!!;
    }
    mem::free(capture.data); resource.captured=false;
    capture.owner.release()!!; mem::free(capture); *pointer=null;
}

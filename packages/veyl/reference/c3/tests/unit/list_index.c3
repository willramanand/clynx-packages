module list_index_checks;
import gpui, ownership, ui::list, std::math, std::io, libc;
alias li=module ui::list;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("LIST INDEX CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void cache_and_lookup(gpui::App* app)
{
    li::Registry registry; registry.init(app)!!; li::State state=registry.create(6)!!;
    li::Summary summary=state.summary()!!;
    check(summary.count == 6 && summary.unknown == 6 && !summary.height && !summary.measured,"New rows are unknown, not measured zero-height rows");
    check(@fault_is(state.locate(0),li::UNKNOWN_HEIGHT) && @fault_is(state.prefix_height(1),li::UNKNOWN_HEIGHT) &&
        !state.prefix_height(0)!!,"Unknown height rejects geometry without hiding unknown rows as zero");
    li::Item[6] old; state.copy_items(0,6,old[..])!!;
    state.hint_uniform_height(10)!!;
    check(state.summary()!!.height == 60 && !state.summary()!!.unknown && !state.summary()!!.measured && state.item(0)!!.known,
        "Uniform hints provide estimated geometry without claiming actual measurement");
    li::Size[6] sizes={{20,0},{60,10},{30,0},{40,25},{10,5},{0,0}};
    state.cache_measurements(0,sizes[..])!!; sizes[1]={99,99};
    summary=state.summary()!!;
    check(summary.height == 40 && summary.width == 60 && summary.measured == 6 && !summary.unknown && state.item(1)!!.size.height == 10,
        "Measurement owns copied dimensions and aggregates max width, measured count and varying heights");
    check(state.locate(0)!!.index == 1 && state.locate(10)!!.index == 3 && state.locate(34.5)!!.index == 3 &&
        state.locate(34.5)!!.offset == 24.5 && state.locate(35)!!.index == 4 && state.locate(40)!!.index == 6,
        "Half-open height lookup skips zero-height rows and selects next positive row at exact boundaries");
    check(state.prefix_height(3)!! == 10 && state.pixel_offset({3,24.5})!! == 34.5 && state.pixel_offset({6,0})!! == 40 &&
        state.range_summary(1,4)!!.height == 35 && state.range_summary(1,4)!!.width == 60 && state.range_summary(1,4)!!.count == 3,
        "Indexed prefix/range summaries and positive item-relative offsets agree");
    for (uint i=0;i<40;i++)
    {
        double value=(double)i+0.25; li::Position position=state.locate(value)!!;
        check(state.pixel_offset(position)!! == value,"Every tested fractional pixel position round-trips through the height index");
    }
    li::ItemId id=state.item(3)!!.id; state.remeasure_items(1,4)!!;
    check(state.summary()!!.measured == 3 && state.summary()!!.height == 40 && state.item(3)!!.known && !state.item(3)!!.measured &&
        state.item(3)!!.id.equals(id),"Range remeasurement preserves hints, dimensions and surviving identity");
    li::Size[1] provisional={{88,30}}; state.cache_measurements(3,provisional[..],false)!!;
    check(!state.item(3)!!.measured && state.item(3)!!.known && state.summary()!!.height == 45 && state.summary()!!.width == 88,
        "Not-ready measurements replace geometry as hints without claiming cached readiness");
    state.hint_uniform_height(100)!!;
    check(!state.summary()!!.measured && state.summary()!!.height == 45 && state.item(0)!!.size.height == 0 && state.item(3)!!.size.height == 30,
        "Applying uniform hints preserves measured or provisional known sizes, including true zeros");
    state.splice(2,4,3)!!;
    check(state.summary()!!.count == 7 && state.summary()!!.unknown == 3 && state.item(0)!!.id.equals(old[0].id) &&
        state.item(1)!!.id.equals(old[1].id) && state.item(5)!!.id.equals(old[4].id) && state.item(6)!!.id.equals(old[5].id) &&
        !state.item(2)!!.id.equals(id),"Splice preserves prefix/suffix identity and sizes, allocating fresh unknown inserted rows");
    check(state.prefix_height(2)!! == 10 && @fault_is(state.prefix_height(3),li::UNKNOWN_HEIGHT),"Known prefix remains queryable before an unknown inserted row");
    state.hint_uniform_height(7)!!;
    check(state.summary()!!.height == 36 && !state.summary()!!.unknown && state.item(5)!!.size.height == 5,"Uniform hint fills only unknown inserted rows");
    li::ItemId removed=state.item(0)!!.id; state.reset_with_uniform_height(4,2.5)!!;
    check(state.summary()!!.count == 4 && state.summary()!!.height == 10 && !state.summary()!!.measured && !state.item(0)!!.id.equals(removed),
        "Reset with hints replaces all identity and publishes a complete new cache atomically");
    state.remeasure()!!; state.reset(0)!!;
    check(!state.summary()!!.count && !state.prefix_height(0)!! && state.locate(0)!!.index == 0 && !state.pixel_offset({0,0})!!,
        "Empty index supports end sentinel and zero geometry");
    state.reset_with_uniform_height(4,0)!!;
    check(!state.summary()!!.unknown && state.locate(0)!!.index == 4,"All known zero-height rows produce only the end sentinel");
    state.release()!!; registry.close()!!;
}
fn void atomic_failures(gpui::App* app)
{
    li::Registry registry; registry.init(app)!!; li::State state=registry.create(4)!!; state.hint_uniform_height(10)!!;
    (void)app.take_redraw()!!;
    ulong revision=state.revision()!!; li::ItemId id=state.item(0)!!.id;
    li::Size[2] invalid={{99,25},{30,-1}};
    check(@fault_is(state.cache_measurements(0,invalid[..]),li::INVALID_SIZE) && state.revision()!! == revision && state.summary()!!.height == 40 &&
        state.item(0)!!.id.equals(id) && !state.summary()!!.measured,"Invalid later batch dimension cannot publish earlier values or revision");
    invalid[1]={30,bitcast(0x7f800000U,float)};
    check(@fault_is(state.cache_measurements(0,invalid[..]),li::INVALID_SIZE),"Infinite height rejects before publication");
    invalid[1]={bitcast(0x7fc00000U,float),5};
    check(@fault_is(state.cache_measurements(0,invalid[..]),li::INVALID_SIZE),"NaN width rejects before publication");
    li::Size[2] extreme={{1,1e30f},{1,1}};
    check(@fault_is(state.cache_measurements(0,extreme[..]),li::PRECISION) && state.revision()!! == revision && state.summary()!!.height == 40,
        "Unresolvable positive heights reject the whole candidate without damaging the prior index");
    li::Size[2] fractional_scale={{1,9007199254740992.0f},{1,2.5}};
    check(@fault_is(state.cache_measurements(0,fractional_scale[..]),li::PRECISION) && state.revision()!! == revision && state.summary()!!.height == 40,
        "Aggregate precision rejects a positive row whose fractional height would round at a large prefix");
    check(@fault_is(state.splice(3,2,0),li::INVALID_RANGE) && @fault_is(state.splice(0,5,0),li::INVALID_RANGE) &&
        @fault_is(state.splice(0,0,uint::max),li::CAPACITY) && @fault_is(state.reset(uint::max),li::CAPACITY) &&
        @fault_is(state.reset_with_uniform_height(3,-1),li::INVALID_SIZE) && @fault_is(state.hint_uniform_height(-1),li::INVALID_SIZE) &&
        @fault_is(state.remeasure_items(0,5),li::INVALID_RANGE) && @fault_is(state.cache_measurements(4,extreme[..]),li::INVALID_RANGE),
        "Invalid ranges/counts/heights reject checked edits before model publication");
    li::Item[1] output={{{777},{8,9},true,true}};
    check(@fault_is(state.copy_items(0,4,output[..]),li::CAPACITY) && output[0].id.value == 777 && output[0].size.height == 9,
        "Insufficient caller output remains untouched");
    check(@fault_is(state.locate(-1),li::INVALID_RANGE) && @fault_is(state.locate(41),li::INVALID_RANGE) && @fault_is(state.locate(bitcast(0x7fc00000U,float)),li::INVALID_RANGE) &&
        @fault_is(state.pixel_offset({4,1}),li::INVALID_RANGE) && @fault_is(state.pixel_offset({0,11}),li::INVALID_RANGE) &&
        @fault_is(state.pixel_offset({uint::max,0}),li::INVALID_RANGE) && @fault_is(state.range_summary(3,2),li::INVALID_RANGE),
        "Invalid position, end-sentinel offset and query range reject");
    li::Size[1] empty; state.splice(2,2,0)!!; state.cache_measurements(4,empty[:0])!!; state.remeasure_items(2,2)!!;
    check(state.revision()!! == revision && state.item(0)!!.id.equals(id) && !app.take_redraw()!!,
        "Failed edits and empty edit ranges do not consume revision, identity or App invalidation");
    state.reset_with_uniform_height(li::ITEM_LIMIT,1.25)!!;
    check(state.summary()!!.height == 5120 && state.locate(5119.5)!!.index == 4095 && state.locate(5119.5)!!.offset == 0.75 && app.take_redraw()!!,
        "Full index capacity supports last-row fractional lookup");
    check(@fault_is(state.splice(0,0,1),li::CAPACITY) && state.summary()!!.count == li::ITEM_LIMIT,"Full model preserves old cache on insertion overflow");
    state.splice(0,li::ITEM_LIMIT,0)!!; state.reset(1)!!;
    check(!state.item(0)!!.id.equals(id) && state.summary()!!.unknown == 1,"Deleting/resetting cannot revive retired model-local IDs");
    state.reset_with_uniform_height(li::ITEM_LIMIT,16777216)!!;
    check(state.summary()!!.height == 68719476736.0 && state.locate(68719476735.5)!!.index == 4095 &&
        state.locate(68719476735.5)!!.offset == 16777215.5 && state.pixel_offset({4095,16777215.5})!! == 68719476735.5,
        "Double index preserves nearby fractional position beyond float pixel-offset precision without claiming renderer support");
    state.reset(2)!!; li::Size[2] precise={{1,1125899906842624.0f},{1,1.25}};
    state.cache_measurements(0,precise[..])!!;
    check(state.summary()!!.height == 1125899906842625.25 && state.prefix_height(2)!! == state.summary()!!.height &&
        state.locate(1125899906842624.5)!!.index == 1 && state.locate(1125899906842624.5)!!.offset == 0.5,
        "Representable fractional cached heights remain exact at a large prefix");
    float tiny=bitcast(1U,float); state.reset_with_uniform_height(4,tiny)!!;
    check(state.summary()!!.height == (double)tiny*4 && state.locate((double)tiny*1.5)!!.index == 1 &&
        state.locate((double)tiny*1.5)!!.offset == (double)tiny/2,"Subnormal float heights retain their binary quantum in the double index");
    state.release()!!; registry.close()!!;
}
fn void ownership_checks(gpui::App* app)
{
    li::Registry registry; registry.init(app)!!; uint resources=app.live_resources;
    check(@fault_is(registry.init(app),gpui::ALREADY_INITIALIZED) && app.live_resources == resources,"Duplicate registry init does not attach App twice");
    li::State state=registry.create(2)!!; li::State copied=state; li::State clone=state.clone()!!; li::Weak weak=state.downgrade()!!;
    check(@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Registry cannot close around live index leases");
    li::Registry moved=registry;
    check(@fault_is(moved.create(0),ownership::REGISTRY_MOVED) && @fault_is(moved.close(),ownership::REGISTRY_MOVED),"Copied registry rejects address authority");
    li::Registry other; other.init(app)!!; li::State foreign=state; foreign.registry=&other;
    check(@fault_is(foreign.summary(),ownership::STALE_HANDLE),"Foreign wrapper/token pairing rejects before index payload access");
    uint thread=app.thread; app.thread++;
    check(@fault_is(state.summary(),gpui::WRONG_THREAD) && @fault_is(state.reset(1),gpui::WRONG_THREAD) &&
        @fault_is(state.release(),gpui::WRONG_THREAD) && @fault_is(state.clone(),gpui::WRONG_THREAD) && @fault_is(weak.upgrade(),gpui::WRONG_THREAD),
        "Query/mutation/release/clone/weak paths retain explicit App-thread guards"); app.thread=thread;
    ulong identity=registry.app_identity; registry.app_identity++;
    check(@fault_is(state.summary(),gpui::WRONG_APP),"Reused App storage cannot adopt old index authority"); registry.app_identity=identity;
    state.release()!!;
    check(@fault_is(copied.summary(),ownership::STALE_HANDLE) && clone.summary()!!.count == 2,"Assignment aliases a retired lease while explicit clone remains live");
    li::State upgraded=weak.upgrade()!!; li::State taken=upgraded.take();
    check(@fault_is(upgraded.summary(),ownership::STALE_HANDLE) && taken.summary()!!.count == 2,"Take explicitly clears its source");
    clone.release()!!; taken.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Final lease retirement destroys index and rejects weak upgrade");
    li::State reused=registry.create(0)!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Slot reuse cannot revive old index weak authority"); reused.release()!!;
    li::State[64] owners; foreach (&owner : owners) *owner=registry.create(0)!!;
    check(@fault_is(registry.create(0),ownership::CAPACITY),"Resource registry capacity failure cleans the candidate index allocation");
    foreach (&owner : owners) owner.release()!!;
    other.close()!!; registry.close()!!;
    check(@fault_is(weak.upgrade(),li::REGISTRY_CLOSED),"Closed registry rejects weak access while registry storage remains alive");
}
// Deterministic edits compared with an independently maintained linear model.
fn void reference_edits(gpui::App* app)
{
    li::Registry registry; registry.init(app)!!; li::State state=registry.create(0)!!;
    li::Size[96] reference; uint count=0; uint random=17;
    for (uint step=0;step<240;step++)
    {
        random=random*1664525+1013904223;
        uint first=count ? random%(count+1) : 0;
        uint remove=math::min(count-first,(random>>8)%4);
        uint insert=(random>>16)%4;
        if (count-remove+insert > 90) insert=0;
        li::Size[96] next;
        for (uint i=0;i<first;i++) next[i]=reference[i];
        for (uint i=0;i<insert;i++) next[first+i]={(float)((step+i)%13),(float)((step*3+i)%9)*0.25f};
        for (uint i=first+remove;i<count;i++) next[first+insert+i-first-remove]=reference[i];
        state.splice(first,first+remove,insert)!!;
        count=count-remove+insert; reference=next;
        state.cache_measurements(0,reference[:count])!!;
        double height=0; float width=0;
        for (uint i=0;i<count;i++)
        {
            check(state.prefix_height(i)!! == height,"Indexed prefix agrees with independent linear splice model");
            if (reference[i].height > 0)
            {
                li::Position location=state.locate(height+(double)reference[i].height/2)!!;
                check(location.index == i && location.offset == (double)reference[i].height/2,"Indexed search agrees with positive reference row after edits");
            }
            height+=reference[i].height; width=math::max(width,reference[i].width);
        }
        li::Summary summary=state.summary()!!;
        check(summary.count == count && summary.measured == count && !summary.unknown && summary.height == height && summary.width == width &&
            state.locate(height)!!.index == count,"Root aggregate and end sentinel agree after deterministic mixed splices");
        uint a=count/3; uint b=count*2/3; double range_height=0; float range_width=0;
        for (uint i=a;i<b;i++) { range_height+=reference[i].height; range_width=math::max(range_width,reference[i].width); }
        li::Summary range=state.range_summary(a,b)!!;
        check(range.count == b-a && range.measured == b-a && !range.unknown && range.height == range_height && range.width == range_width,
            "Non-prefix range summary agrees with independent linear reference after mixed edits");
    }
    state.release()!!; registry.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!; cache_and_lookup(&app); atomic_failures(&app); reference_edits(&app); ownership_checks(&app); app.close()!!;
    li::run_index_generation_checks();
    io::printn("List index V111 checks passed: copied variable heights/hints, zero/unknown distinction, prefix/search, stable splice/reset identities, atomic failure and explicit lifetime guards");
}

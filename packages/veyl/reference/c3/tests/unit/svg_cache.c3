module svg_cache_checks;
import svg @public, assets @public, assets::provider, image @public, render::svg::raw @public, ownership, gpui, ui, ui::elements, std::io, libc;
alias raw=module render::svg::raw;
alias provider=module assets::provider;
alias el=module ui::elements;
const String RED="<svg xmlns='http://www.w3.org/2000/svg' width='8' height='8'><rect width='8' height='8' fill='red' opacity='.5'/></svg>";
const String BLUE="<svg xmlns='http://www.w3.org/2000/svg' width='8' height='8'><rect width='8' height='8' fill='blue'/></svg>";
excuse { LOAD_FAILED }
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("SVG CACHE V138 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn ulong id(image::Owner owner) => image::resource(owner)!!.identity;
fn char channel(image::Owner owner,uint index)
{ char[1024] bytes; (void)owner.copy_rgba(bytes[..])!!; return bytes[index]; }
struct Rig
{
    assets::SourceRegistry sources;
    svg::Registry vectors;
    image::Registry images;
    assets::WeakSource weak;
    svg::Cache cache;
}
fn Rig* open(svg::CacheLimits limits={16,32})
{
    Rig* rig=mem::new(Rig); rig.sources.init()!!; rig.vectors.init()!!; rig.images.init()!!;
    assets::Item[4] items={{"a.svg",(char[])RED},{"b.svg",(char[])BLUE},{"c.svg",(char[])BLUE},{"bad.svg",(char[])"<svg>"}};
    assets::Source source=assets::memory(&rig.sources,items[..])!!; rig.weak=source.downgrade()!!;
    rig.cache.init(source,&rig.vectors,&rig.images,limits)!!; source.release()!!;
    return rig;
}
fn void close(Rig* rig)
{
    rig.cache.close()!!;
    if (!rig.vectors.closed) rig.vectors.close()!!;
    if (!rig.images.closed) rig.images.close()!!;
    if (!rig.sources.closed) rig.sources.close()!!;
    mem::free(rig);
}
fn void basics()
{
    usz native=raw::live(); Rig* rig=open();
    image::Owner first=rig.cache.rasterize("a.svg",{8,8})!!;
    image::Owner same=rig.cache.rasterize("a.svg",{8,8})!!;
    check(id(first) == id(same) && first.token.lease != same.token.lease,"Hit returns independent image lease with same immutable identity");
    image::Owner mask=rig.cache.rasterize("a.svg",{8,8},svg::Mode.ALPHA)!!;
    image::Owner size=rig.cache.rasterize("a.svg",{16,8})!!;
    svg::CacheStats stats=rig.cache.stats()!!;
    check(stats.loads == 1 && stats.parses == 1 && stats.rasters == 3 && stats.hits == 1 && raw::live() == native+1,"Modes/sizes share one parsed source; exact hit avoids loading and rasterization");
    check(id(mask) != id(first) && id(size) != id(first) && channel(first,0) == 255 && !channel(first,1) && channel(mask,1) == 255 && channel(mask,3) == 128,"Exact mode and size keys preserve color/alpha contract");
    ulong clock=rig.cache.clock;
    check(@fault_is(rig.cache.rasterize("missing",{8,8}),assets::MISSING) && @fault_is(rig.cache.rasterize("bad.svg",{8,8}),svg::INVALID_SVG),"Missing and malformed sources propagate without caching partial output");
    check(rig.cache.clock == clock && raw::live() == native+1,"Failed miss preserves parsed entries and LRU");
    image::Owner after=rig.cache.rasterize("a.svg",{8,8})!!; check(id(after) == id(first),"Failed load preserves previous image identity"); after.release()!!;
    check(@fault_is(rig.vectors.close(),ownership::OWNERS_REMAIN) && @fault_is(rig.sources.close(),ownership::OWNERS_REMAIN),"Cache explicitly owns source and parsed document");
    check(rig.cache.invalidate("a.svg")!! && !rig.cache.invalidate("a.svg")!! && raw::live() == native,"Explicit invalidation retires document and all mode/size variants");
    check(first.size()!!.width == 8 && mask.size()!!.width == 8 && size.size()!!.width == 16,"Returned images survive invalidation");
    rig.cache.close()!!; rig.cache.close()!!;
    check(@fault_is(rig.weak.upgrade(),ownership::STALE_HANDLE) && @fault_is(rig.images.close(),ownership::OWNERS_REMAIN),"Close releases provider but returned images remain independently owned");
    check(@fault_is(rig.cache.stats(),svg::CACHE_CLOSED),"Closed cache is a checked tombstone");
    first.release()!!; same.release()!!; mask.release()!!; size.release()!!; close(rig);
}
fn void eviction()
{
    usz native=raw::live(); Rig* rig=open({2,1});
    image::Owner a=rig.cache.rasterize("a.svg",{8,8})!!;
    image::Owner b=rig.cache.rasterize("b.svg",{8,8})!!;
    image::Owner again=rig.cache.rasterize("a.svg",{8,8})!!;
    svg::CacheStats stats=rig.cache.stats()!!;
    check(id(a) != id(again) && stats.loads == 2 && stats.parses == 2 && stats.rasters == 3 && raw::live() == native+2,"Raster LRU reuses parsed document without another provider load");
    a.release()!!; b.release()!!; again.release()!!; close(rig);
    rig=open({1,2});
    a=rig.cache.rasterize("a.svg",{8,8})!!; image::Weak weak=a.downgrade()!!;
    image::Owner big=rig.cache.rasterize("a.svg",{16,8})!!;
    b=rig.cache.rasterize("b.svg",{8,8})!!;
    check(raw::live() == native+1 && rig.cache.stats()!!.evictions == 3,"Document LRU drops every paired raster entry");
    check(channel(a,0) == 255 && big.size()!!.width == 16,"Evicted image snapshots remain valid");
    a.release()!!; check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Paired raster cache no longer retains evicted image");
    again=rig.cache.rasterize("a.svg",{8,8})!!;
    check(rig.cache.stats()!!.loads == 3 && raw::live() == native+1,"Evicted document loads again and releases replacement");
    big.release()!!; b.release()!!; again.release()!!; close(rig);
    rig=open({2,2});
    a=rig.cache.rasterize("a.svg",{8,8})!!; b=rig.cache.rasterize("b.svg",{8,8})!!;
    again=rig.cache.rasterize("a.svg",{8,8})!!; again.release()!!;
    image::Owner c=rig.cache.rasterize("c.svg",{8,8})!!;
    again=rig.cache.rasterize("a.svg",{8,8})!!;
    check(id(again) == id(a) && rig.cache.stats()!!.loads == 3,"Raster hits refresh document LRU before unrelated miss");
    a.release()!!; b.release()!!; c.release()!!; again.release()!!; close(rig);
    check(raw::live() == native,"LRU scenarios balance native parsed lifetimes");
}
fn void large_pages()
{
    usz native=raw::live(); Rig* rig=open();
    image::Atlas* atlas=mem::new(image::Atlas); defer mem::free(atlas); atlas.reset()!!;
    check(!atlas.pages()!!.len && !atlas.extra_bytes,"Unrequested large SVG storage does not enlarge the default atlas");
    image::Owner color=rig.cache.rasterize("a.svg",{1024,768})!!;
    image::Owner same=rig.cache.rasterize("a.svg",{1024,768})!!;
    image::Owner mask=rig.cache.rasterize("a.svg",{768,1024},svg::Mode.ALPHA)!!;
    check(id(color) == id(same) && rig.cache.stats()!!.loads == 1 && rig.cache.stats()!!.rasters == 2,"Large SVG cache keys deduplicate exact sizes and share the parsed document across modes");
    ulong clock=rig.cache.clock;
    check(@fault_is(rig.cache.rasterize("b.svg",{image::MAX_DIMENSION+1,768}),svg::INVALID_SVG) && rig.cache.clock == clock && rig.cache.stats()!!.loads == 1,"Oversized cache requests reject before provider work or LRU mutation");
    image::Run color_run=atlas.prepare(color)!!;
    image::Run same_run=atlas.prepare(same)!!;
    image::Run mask_run=atlas.prepare(mask)!!;
    check(color_run.page == 1 && same_run.page == 1 && mask_run.page == 2 && atlas.pages()!!.len == 2 && atlas.extra_bytes == 2*1024*768*4,"Large SVGs use bounded lazy pages and immutable image identity deduplication");
    rig.cache.close()!!; rig.sources.close()!!;
    check(raw::live() == native && @fault_is(rig.weak.upgrade(),assets::REGISTRY_CLOSED),"Cache close releases parsed trees and provider pins independently of returned rasters");
    check(color.size()!!.width == 1024 && mask.size()!!.height == 1024,"Returned large rasters survive source and cache close");
    color.release()!!; same.release()!!; mask.release()!!; rig.images.close()!!;
    image::Page page=atlas.page(color_run.page)!!;
    check(page.width == 1024 && page.height == 768 && page.pixels[0] == 255 && page.pixels[3] == 128,"Lazy page pixels survive all SVG/image source owners");
    page=atlas.page(mask_run.page)!!;
    check(page.width == 768 && page.height == 1024 && page.pixels[1] == 255 && page.pixels[3] == 128,"Alpha raster keeps its exact separate page geometry and pixels");
    atlas.reset()!!;
    check(!atlas.pages()!!.len && !atlas.extra_bytes && @fault_is(atlas.validate(color_run),image::STALE_RUN),"Atlas reset retires large SVG page storage and run provenance");
    atlas.close()!!; close(rig);
}
fn void failures()
{
    usz native=raw::live(); Rig* rig=open({1,1});
    image::Owner a=rig.cache.rasterize("a.svg",{8,8})!!;
    image::Owner[] fill=mem::new_array(image::Owner,63); defer mem::free(fill); char[4] white={255,255,255,255};
    foreach (&value : fill) *value=image::rgba(&rig.images,1,1,white[..])!!;
    ulong clock=rig.cache.clock;
    check(@fault_is(rig.cache.rasterize("b.svg",{1024,768}),ownership::CAPACITY) && rig.cache.clock == clock && raw::live() == native+1,"Full image registry fails large raster admission before eviction and releases temporary parsed source");
    image::Owner still=rig.cache.rasterize("a.svg",{8,8})!!; check(id(still) == id(a),"Failed miss retains valid cached raster"); still.release()!!;
    fill[0].release()!!; image::Owner b=rig.cache.rasterize("b.svg",{1024,768})!!;
    foreach (&value : fill) if (value.registry) value.release()!!;
    a.release()!!; b.release()!!; close(rig);
    rig=open({1,1});
    image::Owner seed=image::rgba(&rig.images,1,1,white[..])!!;
    image::Owner[] clones=mem::new_array(image::Owner,254); defer mem::free(clones);
    foreach (&value : clones) *value=seed.clone()!!;
    check(@fault_is(rig.cache.rasterize("a.svg",{1024,768}),ownership::CAPACITY) && raw::live() == native && !rig.cache.clock,"Caller output-lease failure rolls back both new large image and parsed document");
    clones[0].release()!!; a=rig.cache.rasterize("a.svg",{1024,768})!!;
    clock=rig.cache.clock;
    check(@fault_is(rig.cache.rasterize("a.svg",{1024,768}),ownership::CAPACITY) && rig.cache.clock == clock,"Large raster hit clone admission failure preserves cache/LRU");
    foreach (&value : clones) if (value.registry) value.release()!!;
    seed.release()!!; a.release()!!; close(rig);
    rig=open({1,1});
    svg::Document[] documents=mem::new_array(svg::Document,64); defer mem::free(documents);
    foreach (&value : documents) *value=svg::parse(&rig.vectors,RED)!!;
    check(@fault_is(rig.cache.rasterize("a.svg",{8,8}),ownership::CAPACITY) && raw::live() == native+64 && !rig.cache.clock,"Full parsed registry retires unpublished native tree and preserves empty cache");
    documents[0].release()!!; a=rig.cache.rasterize("a.svg",{8,8})!!;
    foreach (&value : documents) if (value.registry) value.release()!!;
    a.release()!!; close(rig); check(raw::live() == native,"Failed allocations and retry leave no parsed ownership behind");
}
struct Trace { svg::Cache* cache; bool blue,fail,closed_in_dispose; uint loads,drops; }
struct Model { Trace* trace; }
fn void Model.dispose(&self)
{ self.trace.drops++; self.trace.closed_in_dispose=@fault_is(self.trace.cache.stats(),svg::CACHE_CLOSED); }
fn bool? load(Model* value,assets::Name path,assets::LoadContext context)
{
    Trace* trace=value.trace; trace.loads++;
    check(@fault_is(trace.cache.rasterize("a.svg",{8,8}),svg::CACHE_BUSY) && @fault_is(trace.cache.invalidate("a.svg"),svg::CACHE_BUSY),"Provider cannot reenter lookup/invalidation");
    check(@fault_is(trace.cache.clear(),svg::CACHE_BUSY) && @fault_is(trace.cache.close(),svg::CACHE_BUSY) && @fault_is(trace.cache.stats(),svg::CACHE_BUSY),"Provider cannot mutate lifecycle or inspect staging");
    context.write((char[])(trace.blue ? BLUE : RED))!;
    if (trace.fail) return LOAD_FAILED~;
    return true;
}
fn void? list(Model* value,assets::Name path,assets::ListContext context) {}
fn void callbacks()
{
    usz native=raw::live();
    assets::SourceRegistry* sources=mem::new(assets::SourceRegistry); defer mem::free(sources); sources.init()!!;
    svg::Registry* vectors=mem::new(svg::Registry); defer mem::free(vectors); vectors.init()!!;
    image::Registry* images=mem::new(image::Registry); defer mem::free(images); images.init()!!;
    svg::Cache* cache=mem::new(svg::Cache); defer mem::free(cache);
    Trace trace={.cache=cache,.fail=true}; Model model={&trace};
    assets::Source source=provider::adopt{Model}(sources,&model,{&load,&list})!!;
    cache.init(source,vectors,images)!!; source.release()!!;
    check(@fault_is(cache.rasterize("a.svg",{8,8}),LOAD_FAILED) && raw::live() == native && !cache.clock,"Faulted provider output does not publish cached document/raster");
    trace.fail=false; image::Owner red=cache.rasterize("a.svg",{8,8})!!;
    trace.blue=true; image::Owner old=cache.rasterize("a.svg",{8,8})!!;
    check(id(old) == id(red) && trace.loads == 2 && channel(old,0) == 255,"Provider changes require explicit invalidation; hit does not invoke source");
    check(cache.invalidate("a.svg")!!,"Named invalidation succeeds"); image::Owner blue=cache.rasterize("a.svg",{8,8})!!;
    check(id(blue) != id(red) && channel(blue,2) == 255 && !channel(blue,0) && trace.loads == 3,"Invalidation loads updated bytes without changing old image snapshots");
    cache.clear()!!; check(raw::live() == native && red.size()!!.width == 8,"Clear releases cache owners, keeping returned snapshots");
    cache.close()!!; check(trace.drops == 1 && trace.closed_in_dispose,"Cache tombstone precedes provider disposal reentry");
    red.release()!!; old.release()!!; blue.release()!!;
    sources.close()!!; vectors.close()!!; images.close()!!;
}
fn void guards()
{
    Rig* rig=open();
    svg::Cache* moved=mem::new(svg::Cache); defer mem::free(moved); *moved=rig.cache;
    check(@fault_is(moved.clear(),svg::CACHE_MOVED) && @fault_is(moved.close(),svg::CACHE_MOVED),"Copied cache cannot acquire cleanup authority");
    uint thread=rig.cache.thread; rig.cache.thread=0;
    check(@fault_is(rig.cache.stats(),svg::WRONG_THREAD),"Runtime cache thread guard"); rig.cache.thread=thread;
    svg::Mode bad; *((uint*)&bad)=2;
    check(@fault_is(rig.cache.rasterize("a.svg",{8,8},bad),svg::INVALID_SVG) && @fault_is(rig.cache.rasterize("a.svg",{0,8}),svg::INVALID_SVG) && !rig.cache.clock,"Invalid requests reject before load/work");
    rig.cache.clock=ulong::max;
    check(@fault_is(rig.cache.rasterize("a.svg",{8,8}),assets::SERIAL_EXHAUSTED),"LRU clock cannot wrap"); rig.cache.clock=0;
    rig.vectors.close()!!; rig.images.close()!!;
    check(@fault_is(rig.cache.rasterize("a.svg",{8,8}),svg::REGISTRY_CLOSED),"Closed external store rejects before provider");
    rig.cache.clear()!!; close(rig);
    assets::SourceRegistry* sources=mem::new(assets::SourceRegistry); defer mem::free(sources); sources.init()!!;
    svg::Registry* vectors=mem::new(svg::Registry); defer mem::free(vectors); vectors.init()!!;
    image::Registry* images=mem::new(image::Registry); defer mem::free(images); images.init()!!;
    svg::Cache* cache=mem::new(svg::Cache); defer mem::free(cache);
    assets::Source source=assets::empty(sources)!!;
    check(@fault_is(cache.init(source,vectors,images,{0,1}),svg::INVALID_CACHE) && !cache.anchor,"Invalid cache limits preserve unopened state");
    assets::Source[] clones=mem::new_array(assets::Source,255); defer mem::free(clones);
    foreach (&value : clones) *value=source.clone()!!;
    check(@fault_is(cache.init(source,vectors,images),ownership::CAPACITY) && !cache.anchor,"Source pin failure preserves unopened cache and caller source");
    foreach (&value : clones) value.release()!!;
    cache.init(source,vectors,images)!!; source.release()!!; cache.close()!!;
    sources.close()!!; vectors.close()!!; images.close()!!;
}
fn void frames()
{
    usz native=raw::live(); Rig* rig=open();
    image::Owner picture=rig.cache.rasterize("a.svg",{8,8})!!;
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    tree.@frame({0,0,40,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,40).picture(picture,el::ImageFit.STRETCH).on_click((ui::Action)1))!!;
        picture.release()!!; rig.cache.close()!!;
        check(raw::live() == native,"Cache can retire parsed source during an admitted image frame");
        frame.finish()!!;
    }!!;
    check(tree.quads()!!.len == 1 && tree.quads()!![0].image_mode == 1 && tree.image_pixels()!![0] == 255 && tree.image_pixels()!![3] == 128,"Frame snapshot renders after caller and cache owners retire");
    check(tree.hit(2,2)!!.action == (ui::Action)1,"Cached source does not change image hit behavior");
    tree.close()!!; app.close()!!; close(rig);
}
fn void run()
{
    basics(); eviction(); large_pages(); failures(); callbacks(); guards(); frames();
    io::printn("SVG cache V138 checks passed: provider/parse/raster deduplication, exact keys, independent output leases, paired LRU/invalidation, callback guards, atomic resource admission and native cleanup");
}

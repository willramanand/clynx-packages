// Authored SVG color regions supply the oracle, independently of CPU raster
// bytes. Actual offscreen GPU readback; no window, surface or presentation.
module svg_large_pixel_checks;
import gpu @public,wgpu::raw @public,svg,assets,image,ui,std::io,std::math,libc;
const W=64;
const H=48;
const String REGIONS="<svg xmlns='http://www.w3.org/2000/svg' width='4' height='3'><rect width='2' height='3' fill='#ff0000'/><rect x='2' width='2' height='1.5' fill='#0000ff' opacity='.5'/><rect x='2' y='1.5' width='2' height='1.5' fill='#00ff00'/></svg>";
const String CYAN="<svg xmlns='http://www.w3.org/2000/svg' width='3' height='4'><rect width='3' height='4' fill='#00ffff'/></svg>";
const String YELLOW="<svg xmlns='http://www.w3.org/2000/svg' width='3' height='4'><rect width='3' height='4' fill='#ffff00'/></svg>";
uint comparisons;
fn void check(bool value,String message)
{if(!value){io::eprintfn("LARGE SVG GPU CHECK FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch error=#expression)return error==expected;return false;}
fn void pixel(char[] bytes,uint x,uint y,char[4] expected)
{
    sz offset=((sz)y*W+x)*4;
    foreach(channel,value:expected)
    {
        comparisons++;
        int actual=bytes[offset+channel];
        if(math::abs(actual-(int)value)>1)
        {
            io::eprintfn("Large SVG pixel %d,%d channel %d: %d versus %d",x,y,channel,actual,(uint)value);
            check(false,"Authored region/clip/alpha channels match actual GPU output");
        }
    }
}
struct Sources
{
    assets::SourceRegistry sources;
    svg::Registry vectors;
    image::Registry images;
    svg::Cache cache;
}
// The returned run borrows only the frame atlas. Every provider, parsed SVG,
// cache entry and image owner has retired before the GPU sees its copied page.
fn image::Run prepare(ui::Scene* scene,String content,image::Size size)
{
    Sources* sources=mem::new(Sources);defer mem::free(sources);
    sources.sources.init()!!;sources.vectors.init()!!;sources.images.init()!!;
    assets::Item[1] items={{"probe.svg",(char[])content}};
    assets::Source provider=assets::memory(&sources.sources,items[..])!!;
    sources.cache.init(provider,&sources.vectors,&sources.images,{1,1})!!;provider.release()!!;
    image::Owner raster=sources.cache.rasterize("probe.svg",size)!!;
    image::Owner hit=sources.cache.rasterize("probe.svg",size)!!;
    image::Run run=scene.images.prepare(raster)!!;
    image::Run same=scene.images.prepare(hit)!!;
    check(run.page && same.page==run.page && sources.cache.stats()!!.rasters==1 && sources.cache.stats()!!.hits==1,"Production cache hit and atlas identity reuse one exact large lazy page");
    sources.cache.close()!!;raster.release()!!;hit.release()!!;
    sources.sources.close()!!;sources.vectors.close()!!;sources.images.close()!!;
    return run;
}
fn void? run(String backend,gpu::PixelBackend selected)
{
    uint before=comparisons;
    gpu::Offscreen device;gpu::open_offscreen_backend(&device,W,H,selected)!;defer device.close()!!;
    ui::Scene* scene=mem::new(ui::Scene);defer {scene.images.close()!!;mem::free(scene);}scene.images.reset()!;
    char[W*H*4] output;
    image::Run regions=prepare(scene,REGIONS,{1024,768});
    image::Run cyan=prepare(scene,CYAN,{768,1024});
    check(regions.page==1 && cyan.page==2 && scene.images.pages()!!.len==2,"Two independently sized large rasters use distinct lazy pages");
    scene.sprite_run(regions,{0,0,W,H})!;
    device.capture(scene.paint(),output[..],{},scene.images.data()!,{0,0,0,0},scene.images.pages()!)!;
    pixel(output[..],16,12,{255,0,0,255});pixel(output[..],48,12,{0,0,188,128});pixel(output[..],48,36,{0,255,0,255});

    scene.reset();
    scene.@clip({8,8,48,32}){scene.sprite_run(regions,{0,0,W,H},{1,1,1,0.5f})!;}!;
    device.capture(scene.paint(),output[..],{},scene.images.data()!,{0,0,0,0},scene.images.pages()!)!;
    // 188 and 137 are sRGB-encoded linear coverages 1/2 and 1/4;
    // alpha is stored linearly. Probes are far from SVG and clip edges.
    pixel(output[..],16,12,{188,0,0,128});pixel(output[..],48,12,{0,0,137,64});pixel(output[..],48,36,{0,188,0,128});
    pixel(output[..],4,12,{0,0,0,0});pixel(output[..],60,36,{0,0,0,0});pixel(output[..],16,44,{0,0,0,0});

    scene.reset();scene.sprite_run(regions,{0,0,W,H})!;scene.sprite_run(cyan,{32,0,32,H})!;scene.sprite_run(regions,{48,24,16,24})!;
    device.capture(scene.paint(),output[..],{},scene.images.data()!,{0,0,0,0},scene.images.pages()!)!;
    pixel(output[..],16,12,{255,0,0,255});pixel(output[..],40,36,{0,255,255,255});pixel(output[..],60,12,{0,255,255,255});
    pixel(output[..],52,36,{255,0,0,255});pixel(output[..],60,42,{0,255,0,255});

    scene.reset();scene.images.reset()!;
    check(@fault_is(scene.sprite_run(regions,{0,0,W,H}),image::STALE_RUN) && !scene.paint().len,"Atlas epoch retirement rejects old page runs before emitting GPU work");
    image::Run resized=prepare(scene,CYAN,{768,1024});
    check(resized.page==1 && resized.epoch!=regions.epoch,"Retired page slot has a new checked epoch and changed texture geometry");
    scene.sprite_run(resized,{0,0,W,H})!;
    device.capture(scene.paint(),output[..],{},scene.images.data()!,{0,0,0,0},scene.images.pages()!)!;
    pixel(output[..],16,12,{0,255,255,255});pixel(output[..],48,36,{0,255,255,255});

    scene.reset();scene.images.reset()!;
    image::Run replaced=prepare(scene,YELLOW,{768,1024});
    check(replaced.page==1 && replaced.epoch!=resized.epoch && @fault_is(scene.images.validate(resized),image::STALE_RUN),"Same-size page reuse cannot revive the previous run");
    scene.sprite_run(replaced,{0,0,W,H})!;
    device.capture(scene.paint(),output[..],{},scene.images.data()!,{0,0,0,0},scene.images.pages()!)!;
    pixel(output[..],16,12,{255,255,0,255});pixel(output[..],48,36,{255,255,0,255});

    scene.reset();scene.images.reset()!;
    device.capture(scene.paint(),output[..],{},scene.images.data()!,{0,0,0,0},scene.images.pages()!)!;
    pixel(output[..],16,12,{0,0,0,0});pixel(output[..],48,36,{0,0,0,0});
    io::printfn("SVG_LARGE_GPU_RESULT backend=%s frames=%d channel_comparisons=%d mismatches=0",backend,device.captures,comparisons-before);
}
fn int main()
{
    if(catch error=run("Vulkan",{.backend=wgpu::raw::BACKEND_TYPE_VULKAN})){io::eprintfn("Large SVG Vulkan failed: %s",error);return 1;}
    if(catch error=run("DX12",{.backend=wgpu::raw::BACKEND_TYPE_D3_D12})){io::eprintfn("Large SVG DX12 failed: %s",error);return 1;}
    io::printn("Large SVG GPU probes passed; no visible-window, presentation, performance or broad backend qualification");return 0;
}

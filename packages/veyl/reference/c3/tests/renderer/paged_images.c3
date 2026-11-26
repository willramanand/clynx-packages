// Authored RGBA patterns and expected output colors are independent of Atlas
// packing and shader output. No visible native window or presentation.
module paged_image_checks;
import platform::desktop @public,ui::views @public,image,gpu @public,ui,ui::elements @public,gpui,ownership,std::io,libc;
alias el=module ui::elements;
alias views=module ui::views;
alias driver=module platform::desktop;
uint channel_comparisons;
fn void check(bool ok,String message){if(!ok){io::eprintfn("PAGED IMAGE FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch err=#expression)return err==expected;return false;}
fn image::Owner? solid(image::Registry* registry,uint width,uint height,uint color)
{
    char[] bytes=mem::new_array(char,(sz)width*height*4);defer mem::free(bytes);
    for(sz i=0;i<bytes.len;i+=4){bytes[i]=(char)(color>>24);bytes[i+1]=(char)(color>>16);bytes[i+2]=(char)(color>>8);bytes[i+3]=(char)color;}
    return image::rgba(registry,width,height,bytes);
}
fn void pixel(char[] pixels,uint x,uint y,uint r,uint g,uint b,uint a)
{
    sz offset=((sz)y*64+x)*4;channel_comparisons+=4;
    check(pixels[offset]==r&&pixels[offset+1]==g&&pixels[offset+2]==b&&pixels[offset+3]==a,"Authored painter-order/crop/clip output pixel");
}
fn void? late_paint_failure(el::Tree* tree,image::Owner source)
{
    char[600] letters;foreach(&letter:letters)*letter='W';
    tree.@frame({0,0,64,64},el::box((el::Key)1,64).picture(source).label((String)letters[..],0.01f,{1,1,1,1});el::Frame f){f.finish()!;}!;
}
struct PreviousRun {uint x,y,width,height;ulong atlas,epoch;}
struct PreviousCached {ulong identity;PreviousRun run;}
struct PreviousAtlas {PreviousAtlas* anchor;ulong identity,epoch;uint thread,x,y,shelf;char[512*512*4] pixels;PreviousCached[64] cache;uint count;}
fn bool? legacy_draw(void* user,void* target,gpu::Quad[] quads,char[] text,char[] images){return true;}
fn void run(gpu::PixelBackend selected={})
{
    channel_comparisons=0;
    check(gpu::Quad::size==132&&image::Atlas::size-PreviousAtlas::size<1024,"Default inline Atlas metadata delta remains below1KiB, with no extra pixel plane");
    io::printfn("Paged footprints: Quad%d bytes (+4), Atlas%d bytes (+%d); additional static pixel/GPU pages lazy",gpu::Quad::size,image::Atlas::size,image::Atlas::size-PreviousAtlas::size);
    image::Registry registry;registry.init()!!;
    image::Owner red=image::decode(&registry,(char[])$embed("../data/images/large_static.png"))!!;
    image::Owner green=solid(&registry,700,550,0x00ff00ff)!!;
    image::Owner blue=solid(&registry,1,1,0x0000ffff)!!;
    ui::Scene* scene=mem::new(ui::Scene);defer {scene.images.close()!!;mem::free(scene);}
    scene.images.reset()!!;
    image::Run r=scene.images.prepare(red)!!;image::Run g=scene.images.prepare(green)!!;image::Run b=scene.images.prepare(blue)!!;
    check(r.page==1&&g.page==2&&!b.page&&scene.images.extra_count==2,"Large sources create separate lazy pages while small image uses shared page zero");
    red.release()!!;green.release()!!;blue.release()!!;registry.close()!!;
    image::Registry later;later.init()!!;
    scene.sprite_run(r,{0,0,64,64})!!;
    scene.sprite_run(g,{16,0,32,64})!!;
    scene.sprite_run(b,{28,0,8,64})!!;
    scene.@clip({0,32,64,16}){scene.sprite_run(r,{0,0,64,64})!!;}!!;
    check(scene.quads[0].image_page==1&&scene.quads[1].image_page==2&&!scene.quads[2].image_page&&scene.quads[3].image_page==1,"Quad batches retain cross-page authored painter order");
    gpu::validate_scene(scene.paint(),{},scene.images.data()!!,scene.images.pages()!!)!!;
    driver::Driver legacy={.draw=&legacy_draw};
    check(@fault_is(legacy.draw_scene(null,scene.paint(),{},scene.images.data()!!,scene.images.pages()!!),driver::UNAVAILABLE),"Legacy backend reports missing multi-page capability without dropping pages");
    check(@fault_is(gpu::validate_scene(scene.paint(),{},scene.images.data()!!),gpu::INVALID_SCENE),"Missing page descriptor rejects before native upload");
    gpu::Offscreen device;gpu::open_offscreen_backend(&device,64,64,selected)!!;defer device.close()!!;
    char[64*64*4] output;
    device.capture(scene.paint(),output[..],{},scene.images.data()!!,{0,0,0,1},scene.images.pages()!!)!!;
    pixel(output[..],4,4,255,0,0,255);pixel(output[..],20,4,0,255,0,255);pixel(output[..],30,4,0,0,255,255);pixel(output[..],30,36,255,0,0,255);pixel(output[..],60,60,255,255,0,255);
    pixel(output[..],60,36,255,255,0,255);
    views::CachePackets packets;
    check(views::capture_cache_packets(scene,0,(uint)scene.count,&packets)!!==views::CacheSkip.NONE && packets.bytes.len>1024*1024,"Owned cache captures real image pages beyond the former inline budget");
    defer packets.dispose();
    ui::Scene* replay=mem::new(ui::Scene);defer {replay.images.close()!!;mem::free(replay);}
    replay.images.reset()!!;replay.atlas.reset()!!;
    image::Atlas* alias_copy=mem::new(image::Atlas);*alias_copy=scene.images;
    check(@fault_is(alias_copy.close(),image::ATLAS_MOVED),"Copied Atlas cannot free borrowed dynamic page storage");mem::free(alias_copy);
    scene.images.reset()!!;check(!scene.images.extra_count&&!scene.images.extra_bytes&&@fault_is(scene.images.validate(r),image::STALE_RUN),"Reset frees lazy pages and expires every page run");
    gpu::Quad[] imported;
    check(views::import_cache_packets(replay,&packets,&imported)!!,"Cache replay stages independent page copies after source Atlas reset");
    device.capture(imported,output[..],replay.atlas.data(),replay.images.data()!!,{0,0,0,1},replay.images.pages()!!)!!;
    pixel(output[..],4,4,255,0,0,255);pixel(output[..],20,4,0,255,0,255);pixel(output[..],30,4,0,0,255,255);pixel(output[..],60,36,255,255,0,255);
    mem::free(imported);imported={};replay.images.reset()!!;
    image::Owner full=solid(&later,512,512,0x123456ff)!!;(void)replay.images.prepare(full)!!;full.release()!!;
    for(uint i=0;i<image::EXTRA_PAGE_LIMIT-1;i++){image::Owner item=solid(&later,600,600,0x345678ff)!!;(void)replay.images.prepare(item)!!;item.release()!!;}
    uint old_x=replay.images.x;sz old_bytes=replay.images.extra_bytes;uint old_count=replay.images.count;
    check(!views::import_cache_packets(replay,&packets,&imported)!!&&!imported.len&&replay.images.extra_count==image::EXTRA_PAGE_LIMIT-1&&replay.images.extra_bytes==old_bytes&&replay.images.count==old_count&&replay.images.x==old_x,"Late second cache-page failure rolls back temporary allocation and all Atlas metadata");
    replay.images.reset()!!;
    scene.reset();scene.quad({0,0,64,64},{0,0,1,1})!!;
    device.capture(scene.paint(),output[..],{},scene.images.data()!!,{0,0,0,1},scene.images.pages()!!)!!;pixel(output[..],32,32,0,0,255,255);
    check(!device.state.extra_images[0].texture&&!device.state.extra_images[1].texture,"A page-zero frame retires renderer lazy textures");
    image::Owner photo=solid(&later,1920,1080,0x804020ff)!!;
    scene.reset();scene.sprite(photo,{0,0,64,64})!!;photo.release()!!;
    device.capture(scene.paint(),output[..],{},scene.images.data()!!,{0,0,0,1},scene.images.pages()!!)!!;pixel(output[..],32,32,128,64,32,255);
    check(scene.images.extra_bytes==(sz)1920*1080*4,"Full HD static page owns only the admitted image extent");scene.images.reset()!!;
    image::Owner tile=solid(&later,600,600,0xff0000ff)!!;
    for(uint index=0;index<image::EXTRA_PAGE_LIMIT;index++)
    {
        image::Owner item=solid(&later,600,600,0xff0000ff)!!;(void)scene.images.prepare(item)!!;item.release()!!;
    }
    sz before=scene.images.extra_bytes;uint entries=scene.images.count;
    check(@fault_is(scene.images.prepare(tile),image::CAPACITY)&&scene.images.extra_count==image::EXTRA_PAGE_LIMIT&&scene.images.extra_bytes==before&&scene.images.count==entries,"Late page capacity rejection preserves prior pages and image-cache entries");
    tile.release()!!;scene.images.reset()!!;
    gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;
    image::Owner source=solid(&later,640,600,0xff0000ff)!!;
    tree.@frame({0,0,64,64},el::box((el::Key)1,64).picture(source);el::Frame f){f.finish()!!;}!!;
    source.release()!!;check(tree.image_pages()!!.len==1,"Element/Frame publishes copied large image page");
    device.capture(tree.quads()!!,output[..],tree.text_pixels()!!,tree.image_pixels()!!,{0,0,0,1},tree.image_pages()!!)!!;pixel(output[..],32,32,255,0,0,255);
    image::Owner failed=solid(&later,800,700,0x00ff00ff)!!;
    check(@fault_is(late_paint_failure(&tree,failed),ui::SCENE_FULL)&&tree.image_pages()!!.len==1&&!tree.state.staging.images.extra_count&&!tree.state.staging.images.extra_bytes,"Late Scene capacity abort releases staging pages and preserves committed bank");failed.release()!!;
    device.capture(tree.quads()!!,output[..],tree.text_pixels()!!,tree.image_pixels()!!,{0,0,0,1},tree.image_pages()!!)!!;pixel(output[..],32,32,255,0,0,255);
    tree.@frame({0,0,64,64},el::box((el::Key)1,64).bg(ui::rgb(0x0000ff));el::Frame f){f.finish()!!;}!!;
    check(!tree.image_pages()!!.len,"Next committed page-zero scene has no dynamic pages");
    tree.close()!!;app.close()!!;later.close()!!;
    io::printfn("PAGED_GPU_RESULT frames=%d channel_comparisons=%d mismatches=0",device.captures,channel_comparisons);
    io::printn("Paged static image checks passed: PNG640/700px and FullHD copied sources/cache rollback, per-page GPU painter order/clip, Element/Frame source-close, bounded admission/reset/native texture retirement and copied-Atlas close rejection");
}

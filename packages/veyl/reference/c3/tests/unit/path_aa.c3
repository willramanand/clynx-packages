module path_aa_checks;
import ui,ui::path @public,render::path::raw @public,text @public,gpu,gpui,ui::elements,ui::custom,ownership,std::io,std::math,libc;
alias path=module ui::path;
alias native=module render::path::raw;
alias el=module ui::elements;
alias custom=module ui::custom;
fn void check(bool condition,String message)
{if(!condition){io::eprintfn("PATH AA V213 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch error=#expression)return error==expected;return false;}
fn path::Path square(path::Registry* registry,float size=10)
{path::Builder b=path::fill();path::Point[4] p={{0,0},{size,0},{size,size},{0,size}};b.add_polygon(p[..])!!;return b.build(registry)!!;}
fn ulong hash(char[] pixels)
{ulong result=17;foreach(byte:pixels)result=(result*33+byte)%1000000007;return result;}
fn uint copied_sample(ui::Scene* scene,gpu::Quad quad,int x,int y)
{
    int u=(int)quad.u+x-(int)quad.x;int v=(int)quad.v+y-(int)quad.y;
    return scene.atlas.pixels[(uint)v*text::WIDTH+(uint)u];
}
fn void cache_and_units(path::Registry* registry)
{
    path::Path mesh=square(registry);path::Path clone=mesh.clone()!!;
    ui::Scene* scene=mem::new(ui::Scene);defer mem::free(scene);scene.reset_text()!!;
    scene.path_aa(mesh,{0.25,0.25},{1,0,0,0.5})!!;
    gpu::Quad first=scene.quads[0];path::AACacheInfo cpu=mesh.aa_cache_info()!!;
    check(cpu.masks==1 && cpu.rasterizations==1 && !cpu.hits && scene.path_aa_cache_info()!!.uploads==1,"First paint commits one CPU coverage mask and one independent Atlas upload");
    check(copied_sample(scene,first,0,0)>130 && copied_sample(scene,first,0,0)<150 && copied_sample(scene,first,5,5)==255,"Fractional outer corner has real partial coverage and interior diagonal has no seam");
    ulong pixels=hash(scene.atlas.data());uint shelf=scene.atlas.x;
    scene.reset();scene.path_aa(clone,{20.25,30.25},{0,1,0,0.25})!!;
    check(clone.aa_cache_info()!!.rasterizations==1 && clone.aa_cache_info()!!.hits==1 && scene.path_aa_cache_info()!!.hits==1 && scene.atlas.x==shelf && hash(scene.atlas.data())==pixels,"Clone/integer translation/color/opacity reuse exact CPU mask and copied placement");
    check(scene.quads[0].x==first.x+20 && scene.quads[0].y==first.y+30 && scene.quads[0].u==first.u && scene.quads[0].a==0.25,"Reuse changes only integer anchor and single paint opacity");
    gpu::Quad physical=scene.quads[0];scene.quad({1,2,3,4},{0,0,1,1})!!;scene.scale_output(2)!!;
    check(scene.quads[0].x==physical.x && scene.quads[0].width==physical.width && scene.quads[1].x==2 && scene.quads[1].width==6,"AA physical packets skip Tree conversion while logical primitives still scale");
    scene.reset_text()!!;check(!scene.path_aa_cache_info()!!.placements,"Atlas reset expires placement reuse independently of retained CPU masks");
    scene.path_aa(mesh,{0.25,0.25},{1,1,1,1})!!;
    check(mesh.aa_cache_info()!!.rasterizations==1 && scene.path_aa_cache_info()!!.uploads==2,"Reset reruns upload without native rerasterization");
    scene.reset_text()!!;scene.path_aa(mesh,{0.25,0.25},{1,1,1,1},2)!!;
    check(mesh.aa_cache_info()!!.rasterizations==2 && scene.quads[0].width>first.width*1.5f && scene.quads[0].uw==scene.quads[0].width,"Density selects a fresh high-resolution mask and never stretches old texels");
    scene.reset_text()!!;scene.logical_scale=3;
    scene.@clip({2,2,3,4}){scene.path_aa(mesh,{0.25,0.25},{1,1,1,1},2)!!;}!!;
    check(scene.quads[0].x==4 && scene.quads[0].y==4 && scene.quads[0].width==6 && scene.quads[0].height==8,"Direct AA clip follows supplied scale rather than Scene default/logical scale");
    scene.scale_output(3)!!;check(scene.quads[0].x==4 && scene.quads[0].width==6,"Explicit physical clip is not scaled a second time");
    scene.reset_text()!!;scene.path_aa(mesh,{-0.25,-0.25},{1,1,1,1})!!;
    check(scene.quads[0].x==-2 && scene.quads[0].y==-2,"Negative origins floor-split phase instead of truncating toward zero");
    path::AACacheInfo before=mesh.aa_cache_info()!!;
    scene.reset_text()!!;scene.path_aa(mesh,{0.375,0.25},{1,1,1,1})!!;
    check(mesh.aa_cache_info()!!.rasterizations==before.rasterizations+1,"Distinct exact fractional phases receive distinct CPU masks");
    path::Path stale=mesh;mesh.release()!!;
    check(@fault_is(scene.path_aa(stale,{0,0},{1,1,1,1}),ownership::STALE_HANDLE),"Stale copied source lease rejects before cache reuse");
    clone.clear_aa_cache()!!;check(!clone.aa_cache_info()!!.masks && !clone.aa_cache_info()!!.bytes,"Explicit source clear releases cached CPU mask bytes");
    gpu::validate_scene(scene.paint(),scene.atlas.data())!!;
    ulong uploads=scene.path_aa_cache_info()!!.uploads;scene.reset();scene.path_aa(clone,{0.375,0.25},{1,1,1,1})!!;
    check(clone.aa_cache_info()!!.masks==1 && scene.path_aa_cache_info()!!.uploads==uploads+1,"Source cache clear advances identity instead of aliasing old copied placement keys");
    clone.release()!!;
    gpu::validate_scene(scene.paint(),scene.atlas.data())!!;
    check(native::aa_live()==0,"Cached/copied drawing retains no native temporary mask owner");
}
fn void bounded_cache(path::Registry* registry)
{
    path::Path mesh=square(registry);ui::Scene* scene=mem::new(ui::Scene);defer mem::free(scene);scene.reset_text()!!;
    for(uint i=0;i<12;i++){scene.reset_text()!!;scene.path_aa(mesh,{(float)i/32,0},{1,1,1,1})!!;}
    check(mesh.aa_cache_info()!!.masks==8 && mesh.aa_cache_info()!!.bytes<=path::AA_CACHE_BYTES,"Exact phases use bounded eight-entry CPU LRU storage");
    ulong rasters=mesh.aa_cache_info()!!.rasterizations;
    scene.reset_text()!!;scene.path_aa(mesh,{11.0f/32,0},{1,1,1,1})!!;
    check(mesh.aa_cache_info()!!.rasterizations==rasters,"Most recently used retained phase remains a hit");
    scene.reset_text()!!;scene.path_aa(mesh,{0,0},{1,1,1,1})!!;
    check(mesh.aa_cache_info()!!.rasterizations==rasters+1,"An evicted old phase is independently rerasterized");mesh.release()!!;
    mesh=square(registry,1000);
    for(uint i=0;i<5;i++){scene.reset_text()!!;scene.path_aa(mesh,{(float)i/32,0},{1,1,1,1})!!;}
    check(mesh.aa_cache_info()!!.masks<=4 && mesh.aa_cache_info()!!.bytes<=path::AA_CACHE_BYTES,"Large masks obey the byte budget through staged eviction");mesh.release()!!;
}
fn uint fail_copy(void* mask,char* output,uint length){return 3;}
fn void failures(path::Registry* registry)
{
    path::Path mesh=square(registry);ui::Scene* scene=mem::new(ui::Scene);defer mem::free(scene);scene.reset_text()!!;
    scene.path_aa(mesh,{0,0},{1,1,1,1})!!;
    path::AACacheInfo cpu=mesh.aa_cache_info()!!;ui::PathAAPlacementInfo placements=scene.path_aa_cache_info()!!;
    ulong pixels=hash(scene.atlas.data());uint x=scene.atlas.x;uint y=scene.atlas.y;uint shelf=scene.atlas.shelf_height;sz count=scene.count;
    native::AACopy copy=native::aa_backend.copy;native::aa_backend.copy=&fail_copy;
    check(@fault_is(scene.path_aa(mesh,{0.1,0.2},{1,1,1,1}),path::TESSELLATION_FAILED),"Late native mask copy failure propagates");native::aa_backend.copy=copy;
    check(!native::aa_live() && mesh.aa_cache_info()!!.rasterizations==cpu.rasterizations && mesh.aa_cache_info()!!.masks==cpu.masks && scene.count==count && hash(scene.atlas.data())==pixels && scene.atlas.x==x && scene.atlas.y==y && scene.atlas.shelf_height==shelf && scene.path_aa_cache_info()!!.uploads==placements.uploads,"Native failure frees temporary owner and preserves CPU cache/Atlas/shelf/quads");
    scene.atlas.x=text::WIDTH;scene.atlas.y=text::HEIGHT;scene.atlas.shelf_height=0;
    check(@fault_is(scene.path_aa(mesh,{0.125,0.25},{1,1,1,1}),text::TEXT_FULL) && mesh.aa_cache_info()!!.rasterizations==cpu.rasterizations && scene.count==count && hash(scene.atlas.data())==pixels,"Late Atlas capacity failure rolls back newly staged CPU mask publication");
    scene.atlas.x=x;scene.atlas.y=y;scene.atlas.shelf_height=shelf;
    for(uint i=0;i<10;i++){scene.reset_text()!!;scene.path_aa(mesh,{(float)i/32,0},{1,1,1,1})!!;}
    cpu=mesh.aa_cache_info()!!;scene.atlas.x=text::WIDTH;scene.atlas.y=text::HEIGHT;scene.atlas.shelf_height=0;
    check(@fault_is(scene.path_aa(mesh,{0.9375,0.25},{1,1,1,1}),text::TEXT_FULL) && mesh.aa_cache_info()!!.masks==cpu.masks && mesh.aa_cache_info()!!.bytes==cpu.bytes && mesh.aa_cache_info()!!.rasterizations==cpu.rasterizations,"Late upload failure cannot evict prior live CPU LRU masks");
    scene.reset_text()!!;scene.path_aa(mesh,{9.0f/32,0},{1,1,1,1})!!;
    check(mesh.aa_cache_info()!!.rasterizations==cpu.rasterizations,"Prior most-recent mask survives failed prospective eviction");
    cpu=mesh.aa_cache_info()!!;count=scene.count;pixels=hash(scene.atlas.data());
    scene.count=scene.quads.len;
    check(@fault_is(scene.path_aa(mesh,{0.25,0.5},{1,1,1,1}),ui::SCENE_FULL) && mesh.aa_cache_info()!!.rasterizations==cpu.rasterizations,"Output capacity rejects before cache work");scene.count=count;
    check(@fault_is(scene.path_aa(mesh,{0,0},{1,1,1,2}),ui::INVALID_RECT) && @fault_is(scene.path_aa(mesh,{0,0},{1,1,1,1},0),ui::INVALID_RECT),"Invalid color/scale rejects atomically");
    uint thread=scene.atlas.thread;scene.atlas.thread++;
    check(@fault_is(scene.path_aa(mesh,{0.45,0.2},{1,1,1,1}),text::WRONG_THREAD) && mesh.aa_cache_info()!!.rasterizations==cpu.rasterizations,"Optimized Atlas thread admission precedes new mask cache mutation");scene.atlas.thread=thread;
    ui::Scene* copied=mem::new(ui::Scene);defer mem::free(copied);*copied=*scene;
    check(@fault_is(copied.path_aa(mesh,{0,0},{1,1,1,1}),path::STALE_AA_SCENE),"A copied populated Scene cannot alias placement cache authority");
    ulong serial=scene.atlas.reset_serial;scene.atlas.reset_serial=ulong::max;ulong glyph=scene.atlas.glyphs.epoch;ulong colors=scene.atlas.colors.epoch;
    check(@fault_is(scene.atlas.reset(),text::ATLAS_EPOCH_EXHAUSTED) && scene.atlas.glyphs.epoch==glyph && scene.atlas.colors.epoch==colors && hash(scene.atlas.data())==pixels,"Atlas serial overflow preflights before any color/glyph/pixel reset mutation");scene.atlas.reset_serial=serial;
    mesh.release()!!;
}
struct Payload{path::Path mesh;}
struct Unit{bool value;}
fn void Payload.dispose(&self){self.mesh.dispose();}
fn custom::Layout{Payload,Unit,Unit}? request(Payload* value,el::CustomContext context)=>{{12,12},{true}};
fn Unit? prepaint(Payload* value,Unit* layout,el::CustomContext context)=>{true};
fn void? paint(Payload* value,Unit* layout,Unit* prepared,el::CustomContext context){context.path_aa(value.mesh,{0.25,0.125},{1,0,0,0.5})!;}
fn void custom_frame(path::Registry* registry)
{
    gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;tree.set_scale(1.5)!!;
    path::Path mesh=square(registry);Payload payload={mesh.clone()!!};
    tree.@frame({10,20,30,30},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)custom::adopt{Payload,Unit,Unit}(frame,frame.root()!!,el::box((el::Key)2,12),&payload,{.request=&request,.prepaint=&prepaint,.paint=&paint})!!;frame.finish()!!;
    }!!;
    check(tree.quads()!!.len==1 && tree.quads()!![0].x==15 && tree.quads()!![0].y==30 && tree.quads()!![0].uw==tree.quads()!![0].width,"CustomContext supplies real Tree density and preserves one physical pixel per mask texel");
    mesh.release()!!;gpu::validate_scene(tree.quads()!!,tree.text_pixels()!!)!!;tree.close()!!;app.close()!!;
}
fn void run()
{
    path::Registry registry;registry.init()!!;cache_and_units(&registry);bounded_cache(&registry);failures(&registry);custom_frame(&registry);registry.close()!!;
    check(native::aa_live()==0,"All retained/cache/failure/native mask owners retire at scope end");
    io::printn("Path AA V213 passed: fractional physical union masks, exact phase/density, independent CPU/placement caches, bounded LRU/bytes, clear/reset/clone/source lifetime, atomic failures and custom DPI integration");
}

// Authored masks, vertex coordinates, clip boundaries and scalar color oracle.
// No screenshots or production transform/color helpers supply expectations.
module sprite_transform_checks;
import ui @public,ui::views @public,ui::style @public,ui::elements @public,gpu @public,text,image,svg,assets,assets::provider,
    wgpu::raw @public,gpui,std::math,std::io,libc;
alias views=module ui::views;
uint comparisons;
fn void check(bool ok,String message){if(!ok){io::eprintfn("SPRITE TRANSFORM FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch err=#expression)return err==expected;return false;}
fn float encode(float x)=>x<=0.0031308f ? x*12.92f : 1.055f*math::pow(x,1.0f/2.4f)-0.055f;
fn float decode(float x)=>x<=0.04045f ? x/12.92f : math::pow((x+0.055f)/1.055f,2.4f);
fn void pixel(char[] output,uint x,uint y,ui::Color expected)
{
    float[4] channels={encode(expected.r),encode(expected.g),encode(expected.b),expected.a};
    foreach(i,c:channels)
    {
        int ideal=(int)math::round(math::clamp(c,0.0f,1.0f)*255);int actual=output[((sz)y*32+x)*4+i];comparisons++;
        if(math::abs(actual-ideal)>2)io::eprintfn("pixel%d,%d channel%d actual%d expected%d",x,y,i,actual,ideal);
        check(math::abs(actual-ideal)<=2,"Independent authored coordinate/channel oracle");
    }
}
fn text::GlyphSprite glyph(ui::Scene* scene,text::GlyphRasterRegistry* registry,bool rgb=false)
{
    char[6] masks={255,128,0,64,192,255};
    char[24] channels={32,117,221,0,45,180,90,0,200,11,66,0,96,60,240,0,180,210,30,0,255,0,128,0};
    text::GlyphRasterOptions options=text::glyph_raster_options(20);
    options.mode=rgb ? text::GlyphRasterMode.SUBPIXEL : text::GlyphRasterMode.OUTLINE;
    text::GlyphRasterLayer[1] layers={{{0,0,2,3},0,rgb ? 24 : 6,{1,1,1,1},true}};
    text::GlyphRasterSnapshot packet=text::glyph_raster_snapshot(registry,options,{{0,0,2,3},1,rgb ? 24 : 6,rgb ? text::GlyphRasterKind.SUBPIXEL : text::GlyphRasterKind.OUTLINE},rgb ? channels[..] : masks[..],layers[..])!!;
    defer packet.release()!!;
    return scene.atlas.prepare_glyph(packet,&scene.images)!!;
}
fn ui::Color rgb_oracle(uint cell,ui::Color background,ui::Color ink)
{
    char[18] coverage={32,117,221,45,180,90,200,11,66,96,60,240,180,210,30,255,0,128};
    float[3] source={ink.r,ink.g,ink.b};float[3] result={background.r,background.g,background.b};
    float brightness=0.30f*encode(ink.r)+0.59f*encode(ink.g)+0.11f*encode(ink.b);
    float k=math::clamp(3-4*brightness,0.0f,1.0f);
    foreach(i,c:source){float a=coverage[cell*3+2-(uint)i]/255.0f;a=a*(1+k)/(1+a*k);a*=ink.a;result[i]=c*a+result[i]*(1-a);}
    return {result[0],result[1],result[2],background.a};
}
fn image::Owner solid(image::Registry* registry,uint width,uint height,char[4] color)
{
    char[] bytes=mem::new_array(char,(sz)width*height*4);defer mem::free(bytes);
    for(sz i=0;i<bytes.len;i++)bytes[i]=color[i%4];
    return image::rgba(registry,width,height,bytes)!!;
}
fn void run(gpu::PixelBackend backend)
{
    check(gpu::Quad::size==132 && $reflect(gpu::Quad.shape_x).offset==48 && $reflect(gpu::Quad.radius).offset==64 && $reflect(gpu::Quad.corner_tl).offset==112 && $reflect(gpu::Quad.image_page).offset==128,"Unchanged132-byte C3 stride and eight float4 attribute offsets");
    ui::SpriteTransform m=ui::sprite_identity().translate(7,9).rotate(1.5707963267948966f).scale(2,3);
    ui::SpritePoint p=m.apply({1,2});check(math::abs(p.x-1)<0.00001f && math::abs(p.y-11)<0.00001f,"Pinned other-then-self composition and clockwise radians");
    ui::Scene* scene=mem::new(ui::Scene);defer {scene.images.close()!!;mem::free(scene);}
    scene.reset_text()!!;scene.images.reset()!!;
    text::GlyphRasterRegistry registry;registry.init()!!;
    text::GlyphSprite mono=glyph(scene,&registry);text::GlyphSprite rgb=glyph(scene,&registry,true);registry.close()!!;
    scene.glyph_sprite(mono,{0,0,{},1},{1,0,0,0.5f})!!;gpu::Quad original=scene.quads[0];scene.reset();
    scene.glyph_sprite(mono,{0,0,{},1},{1,0,0,0.5f},1,{.contrast=1},ui::sprite_identity())!!;
    check(!libc::memcmp(&original,&scene.quads[0],gpu::Quad::size),"Omitted and explicit identity packets are byte identical");scene.reset();
    ui::SpriteTransform turn={0,-2,3,0,20,2};
    scene.@clip({15,3,4,4}){scene.glyph_sprite(mono,{0,0,{},1},{1,0,0,0.5f},1,{.contrast=1},turn)!!;}!!;
    gpu::Offscreen device;gpu::open_offscreen_backend(&device,32,32,backend)!!;defer device.close()!!;
    char[32*32*4] output;
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!)!!;
    char[6] masks={255,128,0,64,192,255};
    for(uint y=0;y<32;y++)for(uint x=0;x<32;x++)
    {float a=x>=15 && x<19 && y>=3 && y<7 ? masks[((19-x)/2)*2+(y-2)/3]/510.0f : 0;pixel(output[..],x,y,{a,0,0,1});}
    views::CachePackets mono_cache;check(views::capture_cache_packets(scene,0,1,&mono_cache)!!==views::CacheSkip.NONE,"Transformed monochrome packet captures copied source pixels");
    ui::Scene* cached=mem::new(ui::Scene);cached.reset_text()!!;cached.images.reset()!!;
    gpu::Quad[] mono_replay;check(views::import_cache_packets(cached,&mono_cache,&mono_replay)!!,"Affine cache relocates ordinary tile UV without altering vertices/clip");
    device.capture(mono_replay,output[..],cached.atlas.data(),cached.images.data()!!)!!;
    for(uint y=0;y<32;y++)for(uint x=0;x<32;x++)
    {float a=x>=15 && x<19 && y>=3 && y<7 ? masks[((19-x)/2)*2+(y-2)/3]/510.0f : 0;pixel(output[..],x,y,{a,0,0,1});}
    mem::free(mono_replay);mono_cache.dispose();cached.images.close()!!;mem::free(cached);
    scene.reset();scene.@clip({15,3,4,4}){scene.glyph_sprite(mono,{0,0,{},1},{1,0,0,0.5f},1,{.grayscale_contrast=1},turn)!!;}!!;
    check(scene.quads[0].image_mode==8,"Transformed corrected grayscale mode retains independent shader path");
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!)!!;
    for(uint y=0;y<32;y++)for(uint x=0;x<32;x++)
    {float a=0;if(x>=15 && x<19 && y>=3 && y<7){float raw=masks[((19-x)/2)*2+(y-2)/3]/255.0f;a=raw/(1+raw);}pixel(output[..],x,y,{a,0,0,1});}
    check(device.supports_subpixel()!!,"Actual adapter supports transformed unequal-RGB hardware path");
    scene.reset();ui::Color background={0.1f,0.2f,0.3f,0.37f};ui::Color ink={0.2f,0.6f,0.8f,0.7f};
    scene.@clip({15,3,4,4}){scene.glyph_sprite(rgb,{0,0,{},1},ink,1,{.contrast=1,.bgr=true},turn)!!;}!!;
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!,background)!!;
    for(uint y=0;y<32;y++)for(uint x=0;x<32;x++)pixel(output[..],x,y,x>=15 && x<19 && y>=3 && y<7 ? rgb_oracle(((19-x)/2)*2+(y-2)/3,background,ink) : background);
    // Constant coverage isolates hardware edge rules from texture sampling.
    // Shared diagonal runs exactly through pixel centers. Green is painted
    // first, so double coverage or a missing shared edge changes the oracle.
    scene.reset();
    scene.glyph_sprite(mono,{0,0,{},1},{0,1,0,1},1,{.contrast=1},{2,4,0,4,4.5f,0.5f})!!;
    scene.glyph_sprite(mono,{0,0,{},1},{1,0,0,1},1,{.contrast=1},{2,4,0,4,0.5f,0.5f})!!;
    foreach(&q:scene.quads[:scene.count]){q.u=0;q.v=0;q.uw=0;q.vh=0;}
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!)!!;
    for(uint y=0;y<32;y++)for(uint x=0;x<32;x++)
    {ui::Color expected={0,0,0,1};if(y<12){uint left=y;if(x>=left && x<left+4){expected={1,0,0,1};}else if(x>=left+4 && x<left+8){expected={0,1,0,1};}}pixel(output[..],x,y,expected);}
    scene.reset();scene.glyph_sprite(mono,{0,0,{},1},{1,1,1,1},1,{.contrast=1},{-2,0,0,4,4.5f,0.5f})!!;
    scene.quads[0].u=0;scene.quads[0].v=0;scene.quads[0].uw=0;scene.quads[0].vh=0;
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!)!!;
    for(uint y=0;y<32;y++)for(uint x=0;x<32;x++)pixel(output[..],x,y,x<4 && y<12 ? (ui::Color){1,1,1,1} : (ui::Color){0,0,0,1});
    text::GlyphRasterRegistry palettes;palettes.init()!!;
    char[8] planes={255,255,255,255,255,255,255,255};
    text::GlyphRasterLayer[2] layers={{{0,0,2,2},0,4,{1,0,0,0.5f},false},{{0,0,2,2},4,4,{0,1,0,0.25f},false}};
    text::GlyphRasterOptions palette_options=text::glyph_raster_options(20);palette_options.mode=text::GlyphRasterMode.PREFER_COLR;
    text::GlyphRasterSnapshot palette_packet=text::glyph_raster_snapshot(&palettes,palette_options,{{0,0,2,2},2,8,text::GlyphRasterKind.COLR},planes[..],layers[..])!!;
    text::GlyphSprite palette_sprite=scene.atlas.prepare_glyph(palette_packet)!!;palette_packet.release()!!;palettes.close()!!;
    scene.reset();scene.@opacity(0.5f){scene.glyph_sprite(palette_sprite,{0,0,{},1},{0.1f,0.2f,0.3f,0.4f},0.5f,{.contrast=1},{0,-2,2,0,12,12})!!;}!!;
    check(scene.count==2 && scene.quads[0].r==1 && scene.quads[1].g==1,"Affine COLR layers retain resolved palette order");
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!)!!;pixel(output[..],9,13,{0.1171875f,0.0625f,0,1});
    // A real parsed SVG alpha raster follows affine vertices and logical DPI.
    image::Registry images;images.init()!!;svg::Registry vectors;vectors.init()!!;
    svg::Document document=svg::parse(&vectors,"<svg xmlns='http://www.w3.org/2000/svg' width='2' height='2'><rect width='2' height='2' fill='#804020'/></svg>")!!;
    image::Owner icon=document.rasterize(&images,{4,4},svg::Mode.ALPHA)!!;document.release()!!;vectors.close()!!;
    scene.reset();scene.sprite(icon,{1,1,2,2},{0,1,0,1},{0,-1,1,0,8,0})!!;icon.release()!!;scene.scale_output(2)!!;
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!)!!;
    for(uint y=0;y<32;y++)for(uint x=0;x<32;x++)pixel(output[..],x,y,x>=10 && x<14 && y>=2 && y<6 ? (ui::Color){0,1,0,1} : (ui::Color){0,0,0,1});
    // The typed SVG paint seam keys only raster size/mode, never transform.
    assets::SourceRegistry sources;sources.init()!!;svg::Registry cache_vectors;cache_vectors.init()!!;
    const String XML="<svg xmlns='http://www.w3.org/2000/svg' width='2' height='2'><rect width='2' height='2'/></svg>";
    assets::Item[1] items={{"icon.svg",(char[])XML}};assets::Source source=assets::memory(&sources,items[..])!!;
    svg::Cache svg_cache;svg_cache.init(source,&cache_vectors,&images)!!;source.release()!!;
    scene.reset();scene.svg(&svg_cache,"icon.svg",{1,1,2,2},{0,1,0,1},{0,-1,1,0,8,0})!!;
    scene.svg(&svg_cache,"icon.svg",{1,1,2,2},{0,1,0,1},{0,-1,1,0,8,0})!!;
    check(svg_cache.stats()!!.rasters==1 && svg_cache.stats()!!.hits==1,"Paint transform does not duplicate cached SVG raster");
    scene.scale_output(2)!!;
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!)!!;pixel(output[..],11,3,{0,1,0,1});
    scene.reset();scene.svg(&svg_cache,"icon.svg",{1,1,2,2},{0,1,0,1},{0,-1,1,0,8,0})!!;scene.scale_output(1.25f)!!;
    svg_cache.close()!!;cache_vectors.close()!!;sources.close()!!;
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!)!!;
    for(uint y=0;y<32;y++)for(uint x=0;x<32;x++)pixel(output[..],x,y,x>=6 && x<9 && y>=1 && y<4 ? (ui::Color){0,1,0,1} : (ui::Color){0,0,0,1});
    scene.reset();image::Owner rgba=solid(&images,600,520,{128,64,32,128});
    ui::Color tint={0.5f,1,0.25f,0.5f};scene.sprite(rgba,{0,0,8,8},tint,ui::sprite_identity(),true)!!;
    image::Run gray_run=scene.images.prepare(rgba)!!;rgba.release()!!;
    image::Owner blue=solid(&images,1,1,{0,0,255,255});image::Run blue_run=scene.images.prepare(blue)!!;blue.release()!!;images.close()!!;
    check(scene.quads[0].image_page==1 && scene.quads[0].paint_mode==4,"RGBA grayscale retains lazy page1 selector");
    float luma=0.2126f*decode(128.0f/255)+0.7152f*decode(64.0f/255)+0.0722f*decode(32.0f/255);
    float alpha=128.0f/510;ui::Color gray={luma*0.5f*alpha,luma*alpha,luma*0.25f*alpha,alpha};
    scene.sprite_run(blue_run,{2,2,4,4})!!;
    scene.@clip({3,3,2,2}){scene.sprite_run(gray_run,{0,0,8,8},tint,ui::sprite_identity(),true)!!;}!!;
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!,{0,0,0,0},scene.images.pages()!!)!!;
    pixel(output[..],1,1,gray);pixel(output[..],2,2,{0,0,1,1});pixel(output[..],3,3,{gray.r,gray.g,gray.b+1-alpha,1});pixel(output[..],9,9,{0,0,0,0});
    views::CachePackets cache;check(views::capture_cache_packets(scene,0,(uint)scene.count,&cache)!!==views::CacheSkip.NONE,"Grayscale page packets capture independent copied raster");defer cache.dispose();
    scene.images.reset()!!;gpu::Quad[] replay;check(views::import_cache_packets(scene,&cache,&replay)!!,"Grayscale page cache replays after source registry close/reset");defer mem::free(replay);
    device.capture(replay,output[..],scene.atlas.data(),scene.images.data()!!,{0,0,0,0},scene.images.pages()!!)!!;pixel(output[..],1,1,gray);pixel(output[..],2,2,{0,0,1,1});pixel(output[..],3,3,{gray.r,gray.g,gray.b+1-alpha,1});
    // Rejected transformations do not copy image pixels or publish primitives.
    scene.reset();gpu::Quad sentinel={.x=123};scene.quads[0]=sentinel;ui::SpriteTransform bad=ui::sprite_identity();bad.m11=bitcast(0x7fc00000U,float);
    check(@fault_is(scene.glyph_sprite(mono,{0,0,{},1},{1,1,1,1},1,{.contrast=1},bad),ui::INVALID_RECT) && !scene.count && scene.quads[0].x==123,"Nonfinite transform rejects before publication");
    bad=ui::sprite_identity();bad.m11=float::max;
    check(@fault_is(scene.glyph_sprite(mono,{0,0,{},1},{1,1,1,1},1,{.contrast=1},bad),ui::INVALID_RECT) && !scene.count && scene.quads[0].x==123,"Derived vertex overflow rejects before publication");
    scene.glyph_sprite(mono,{0,0,{},1},{1,1,1,1},1,{.contrast=1},{0,0,0,0,0,0})!!;check(!scene.count,"Finite degenerate matrix emits no pixels");
    ui::style::Refinement style=ui::style::refinement().with_image_grayscale();
    check(style.has(ui::style::Field.IMAGE_GRAYSCALE)!! && style.extended_fields==(1UL<<10) && ui::elements::box((ui::elements::Key)1,10).refine(style)!!.image_grayscale,"Typed grayscale refinement uses extended bit10/Field74");
    check(!style.merge(ui::style::refinement().with_image_grayscale(false))!!.values.image_grayscale && !ui::style::refinement().inherit(style)!!.has(ui::style::Field.IMAGE_GRAYSCALE)!!,"Explicit false overrides and typography inheritance excludes image policy");
    image::Registry element_images;element_images.init()!!;image::Owner element_source=solid(&element_images,600,520,{128,64,32,128});
    gpui::App app;app.init()!!;ui::elements::Tree tree;tree.init(&app)!!;
    tree.@frame({0,0,32,32},ui::elements::box((ui::elements::Key)1,32).picture(element_source,ui::elements::ImageFit.STRETCH,tint).picture_grayscale().corners({2,3,4,5});ui::elements::Frame frame){frame.finish()!!;}!!;
    element_source.release()!!;element_images.close()!!;
    check(tree.quads()!![0].paint_mode==4 && tree.quads()!![0].corner_tl==2 && tree.quads()!![0].image_page==1,"Element grayscale preserves corner mask/page selector after owner closure");
    device.capture(tree.quads()!!,output[..],tree.text_pixels()!!,tree.image_pixels()!!,{0,0,0,1},tree.image_pages()!!)!!;pixel(output[..],16,16,{gray.r,gray.g,gray.b,1});
    tree.close()!!;app.close()!!;
    io::printfn("SPRITE_GPU_RESULT frames=%d channel_comparisons=%d mismatches=0 Quad=%d",device.captures,comparisons,gpu::Quad::size);
}
fn int main(String[] args)
{
    gpu::PixelBackend backend;
    if(args.len==2){if(args[1]=="DX12"){backend.backend=wgpu::raw::BACKEND_TYPE_D3_D12;}else if(args[1]=="Vulkan"){backend.backend=wgpu::raw::BACKEND_TYPE_VULKAN;}else if(args[1]!="Auto"){return 2;}}
    run(backend);return 0;
}

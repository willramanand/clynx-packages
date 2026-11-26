module renderer_pixel_check;
import gpu @public, ui, ui::path, render::color, image, svg, assets, text, font_fixture, std::io, std::math;
alias paths=module ui::path;
const W=96;
const H=80; // 384-byte rows require 512-byte GPU copy pitch.
uint comparisons, mismatches, maximum_error, frames;
fn color::Linear over(color::Linear source,color::Linear background,float coverage=1)
{
    float a=source.a*coverage;
    return {source.r*a+background.r*(1-a),source.g*a+background.g*(1-a),source.b*a+background.b*(1-a),a+background.a*(1-a)};
}
fn color::Linear rich_reference(ui::Scene* scene,text::StyledLine line,uint px,uint py)
{
    color::Linear result={}; float x=px+0.5f; float y=py+0.5f;
    foreach (rectangle : line.rectangles[:line.rectangle_count])
    {
        ui::Rect bounds={12+rectangle.bounds.x,16+rectangle.bounds.y,rectangle.bounds.width,rectangle.bounds.height};
        if (!rectangle.decoration && bounds.contains(x,y)) result=over(rectangle.color,result);
    }
    foreach (layer : line.layers[:line.count])
    {
        float left=12-layer.run.offset_x; float top=16-layer.run.offset_y;
        if (x>=left && y>=top && x<left+layer.run.pixel_width && y<top+layer.run.pixel_height)
        {
            float mask=scene.atlas.pixels[(layer.run.y+py-(uint)top)*text::WIDTH+layer.run.x+px-(uint)left]/255.0f;
            result=over(layer.color,result,mask);
        }
    }
    foreach (rectangle : line.rectangles[:line.rectangle_count])
    {
        if (rectangle.decoration)
        {
            text::Decoration style=text::decoration(rectangle.bounds.height/(rectangle.wavy ? 3.0f : 1.0f),rectangle.wavy)!!;
            ui::UnderlineGeometry geometry=ui::underline_geometry(12+rectangle.bounds.x,16+rectangle.bounds.y,rectangle.bounds.width,style)!!;
            result=over(rectangle.color,result,ui::underline_coverage(geometry,x,y)!!);
        }
    }
    return result;
}
// Fixed-point blending may quantize the alpha factor. Bound half a UNORM8 step
// before the nonlinear sRGB conversion; never use a blanket 6-byte tolerance.
// Geometry cases also read alpha on transparent clear, independently of RGB.
fn void pixel(String name,char[] bytes,uint x,uint y,color::Linear expected,uint tolerance=2,color::Linear sensitivity={})
{
    float[4] channels={color::encode_channel(expected.r),color::encode_channel(expected.g),color::encode_channel(expected.b),expected.a};
    foreach (i,value : channels)
    {
        int wanted=(int)math::round(math::clamp(value,0.0f,1.0f)*255);
        int actual=bytes[(sz)((y*W+x)*4)+i];
        uint error=(uint)math::abs(actual-wanted);
        maximum_error=math::max(maximum_error,error); comparisons++;
        float[4] linear={expected.r,expected.g,expected.b,expected.a};
        float[4] slope={sensitivity.r,sensitivity.g,sensitivity.b,0};
        int low=(int)math::round(color::encode_channel(math::max(linear[i]-slope[i]/510,0.0f))*255);
        int high=(int)math::round(color::encode_channel(math::min(linear[i]+slope[i]/510,1.0f))*255);
        if (i == 3) { low=wanted; high=wanted; }
        uint limit=i == 3 ? 1 : tolerance;
        if (actual<low-(int)limit || actual>high+(int)limit)
        {
            if (mismatches<12) io::eprintfn("%s pixel %d,%d channel %d: GPU %d expected %d, range %d..%d",name,x,y,i,actual,wanted,low-(int)limit,high+(int)limit);
            mismatches++;
        }
    }
}
fn void? capture(gpu::Offscreen* device,ui::Scene* scene,char[] bytes,bool masks=false,bool images=false,color::Linear clear={0,0,0,1})
{
    char[] mask=masks ? scene.atlas.data() : (char[]){};
    char[] sprites=images ? scene.images.data()! : (char[]){};
    device.capture(scene.paint(),bytes,mask,sprites,clear)!; frames++;
}
fn void? run(gpu::PixelBackend selected={})
{
    comparisons=0;mismatches=0;maximum_error=0;frames=0;
    gpu::Offscreen device;
    gpu::open_offscreen_backend(&device,W,H,selected)!; defer device.close()!!;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene);
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    color::Linear black={0,0,0,1};
    color::Linear ink={0.13,0.57,0.91,0.65};
    ui::Rect box={7,5,78,66};
    ui::Rect crop={15,12,57,47};
    // Clear conversion, exact channel order and row padding on every row.
    color::Linear clear={0.03,0.29,0.71,0.4};
    capture(&device,scene,bytes,false,false,clear)!;
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++) pixel("clear",bytes,x,y,clear,1);
    scene.reset();
    for (uint x=0;x<W;x++) scene.quad({(float)x,0,1,H},{1,1,1,(x+0.5f)/W*0.02f})!;
    capture(&device,scene,bytes,false,false,{0,0,0,0})!;
    uint quantized_fit=0;
    for (uint x=0;x<W;x++)
    {
        float alpha=(x+0.5f)/W*0.02f;
        pixel("alpha precision ramp",bytes,x,0,{alpha,alpha,alpha,alpha},1,{1,1,1,0});
        int quantized=(int)math::round(color::encode_channel(bytes[x*4+3]/255.0f)*255);
        if (math::abs((int)bytes[x*4]-quantized)<=1) quantized_fit++;
    }
    io::printfn("Precision probe: %d/%d ramp values fit source-alpha UNORM8 quantization; half-step envelope used for masked draws",quantized_fit,W);
    // Two overlapping translucent instances, including transparent clear.
    foreach (bool transparent : {false,true})
    {
        scene.reset();
        color::Linear base=transparent ? (color::Linear){0,0,0,0} : black;
        ui::Rect second={27,19,60,53}; color::Linear red={0.9,0.06,0.14,0.4};
        scene.quad(box,ink)!; scene.quad(second,red)!;
        capture(&device,scene,bytes,false,false,base)!;
        for (uint y=0;y<H;y++)
        {
            for (uint x=0;x<W;x++)
            {
                color::Linear expected=base;
                if (box.contains(x+0.5f,y+0.5f)) expected=over(ink,expected);
                if (second.contains(x+0.5f,y+0.5f)) expected=over(red,expected);
                pixel("linear source-over",bytes,x,y,expected);
            }
        }
    }
    ui::Corners[4] corners={{0,0,0,0},{13,13,13,13},{3,17,9,24},{99,1,33,6}};
    foreach (i,radii : corners)
    {
        scene.reset();
        bool clipped=i%2 != 0;
        if (clipped) { scene.@clip(crop) { scene.rounded_corners(box,ink,radii)!; }!; }
        else { scene.rounded_corners(box,ink,radii)!; }
        capture(&device,scene,bytes)!;
        for (uint y=0;y<H;y++)
        {
            for (uint x=0;x<W;x++)
            {
                float mask=box.contains(x+0.5f,y+0.5f) && (!clipped || crop.contains(x+0.5f,y+0.5f)) ? radii.coverage(box,x+0.5f,y+0.5f)! : 0;
                pixel("corners/clip",bytes,x,y,over(ink,black,mask));
            }
        }
    }
    float[6] angles={0,45,90,180,270,335};
    foreach (ui::GradientSpace space : {ui::GradientSpace.SRGB,ui::GradientSpace.OKLAB})
    {
        foreach (angle : angles)
        {
            scene.reset();
            ui::LinearGradient gradient=ui::linear_gradient(angle,ui::color_stop({0.9,0.02,0.14,0.3},0.17),ui::color_stop({0.03,0.45,0.95,0.9},0.79),space)!;
            ui::Corners radii=corners[2];
            scene.@clip(crop) { scene.gradient_corners(box,gradient,radii)!; }!;
            capture(&device,scene,bytes)!;
            for (uint y=0;y<H;y++)
            {
                for (uint x=0;x<W;x++)
                {
                    float mask=box.contains(x+0.5f,y+0.5f) && crop.contains(x+0.5f,y+0.5f) ? radii.coverage(box,x+0.5f,y+0.5f)! : 0;
                    pixel("gradient",bytes,x,y,over(gradient.sample(box,x+0.5f,y+0.5f)!,black,mask));
                }
            }
        }
    }
    ui::BorderWidths[3] widths={{2,2,2,2},{2,4,3,1},{0,5,0,1}};
    foreach (ui::GradientSpace space : {ui::GradientSpace.SRGB,ui::GradientSpace.OKLAB})
    {
        scene.reset();
        ui::LinearGradient edge=ui::linear_gradient(90,ui::color_stop({1,0,0,0.4},0.5),ui::color_stop({0,0,1,0.8},0.5),space)!;
        scene.gradient(box,edge)!; capture(&device,scene,bytes)!;
        for (uint y=0;y<H;y++)
        {
            for (uint x=0;x<W;x++) pixel("equal-stop hard edge",bytes,x,y,over(edge.sample(box,x+0.5f,y+0.5f)!,black,box.contains(x+0.5f,y+0.5f) ? 1 : 0));
        }
    }
    scene.reset(); scene.rounded(box,ink,13,3)!; capture(&device,scene,bytes)!;
    for (uint y=0;y<H;y++)
    {
        for (uint x=0;x<W;x++)
        {
            float outer=ui::uniform_corners(13).coverage(box,x+0.5f,y+0.5f)!;
            float inner=ui::uniform_corners(10).coverage({10,8,72,60},x+0.5f,y+0.5f)!;
            pixel("uniform inward stroke",bytes,x,y,over(ink,black,math::max(outer-inner,0.0f)));
        }
    }
    foreach (ui::BorderStyle style : {ui::BorderStyle.SOLID,ui::BorderStyle.DASHED})
    {
        foreach (i,edges : widths)
        {
            scene.reset(); ui::Corners radii=i == 0 ? corners[0] : corners[2];
            scene.border(box,ink,edges,radii,style)!;
            capture(&device,scene,bytes,false,false,{0,0,0,0})!;
            for (uint y=0;y<H;y++)
            {
                for (uint x=0;x<W;x++)
                {
                    float mask=box.contains(x+0.5f,y+0.5f) ? edges.coverage(box,radii,x+0.5f,y+0.5f,style)! : 0;
                    pixel("border/dash",bytes,x,y,over(ink,{0,0,0,0},mask),2,ink);
                }
            }
        }
    }
    foreach (bool inset : {false,true})
    {
        foreach (float blur : {0.0f,1.0f,4.0f,9.0f})
        {
            scene.reset();
            ui::Rect original={23,19,50,38}; ui::Corners radii={4,13,9,2};
            ui::BoxShadow shadow=ui::box_shadow(3,-2,ink,blur,2,inset)!;
            scene.shadow_corners(original,shadow,radii)!;
            capture(&device,scene,bytes,false,false,{0,0,0,0})!;
            for (uint y=0;y<H;y++)
            {
                for (uint x=0;x<W;x++)
                {
                    float mask=shadow.coverage_corners(original,radii,x+0.5f,y+0.5f)!;
                    if (inset && !original.contains(x+0.5f,y+0.5f)) mask=0;
                    pixel("shadow",bytes,x,y,over(ink,{0,0,0,0},mask),2,ink);
                }
            }
        }
    }
    // Synthetic RGBA texels prove channel order, sRGB decode, alpha and scaling.
    scene.reset(); scene.images.reset()!;
    image::Registry images; images.init()!; defer images.close()!!;
    char[64] texels;
    foreach (i,&byte : texels) *byte=(char)((i*43+17)%256);
    image::Owner picture=image::rgba(&images,4,4,texels[..])!;
    image::Run sprite=scene.images.prepare(picture)!; picture.release()!;
    ui::Rect destination={12,8,64,64}; ui::Corners radii={3,13,17,9};
    scene.sprite_run_masked(sprite,destination,destination,radii,ink)!;
    capture(&device,scene,bytes,false,true)!;
    for (uint y=0;y<H;y++)
    {
        for (uint x=0;x<W;x++)
        {
            color::Linear expected=black;
            if (destination.contains(x+0.5f,y+0.5f))
            {
                // GPUI's linear sprite sampler: bilinear between texel centers,
                // clamped to this 4x4 source run. Filter in C3's linear domain;
                // pinned filters sRGB-encoded UNORM texels (directx_atlas.rs:185-190,
                // directx_renderer.rs:27) - visible midpoint difference.
                float u=(x+0.5f-12)/16-0.5f; float v=(y+0.5f-8)/16-0.5f;
                float fu=u-math::floor(u); float fv=v-math::floor(v);
                int u0=(int)math::floor(u); int v0=(int)math::floor(v);
                uint[2] cols={(uint)math::clamp(u0,0,3),(uint)math::clamp(u0+1,0,3)};
                uint[2] rows={(uint)math::clamp(v0,0,3),(uint)math::clamp(v0+1,0,3)};
                float[4] texel;
                for (uint c=0;c<4;c++)
                {
                    float[4] corner;
                    for (uint k=0;k<4;k++)
                    {
                        char raw=texels[(rows[k/2]*4+cols[k%2])*4+c];
                        corner[k]=c == 3 ? raw/255.0f : color::decode_channel(raw/255.0f);
                    }
                    float top=corner[0]+(corner[1]-corner[0])*fu; float bottom=corner[2]+(corner[3]-corner[2])*fu;
                    texel[c]=top+(bottom-top)*fv;
                }
                color::Linear source={texel[0]*ink.r,texel[1]*ink.g,texel[2]*ink.b,texel[3]*ink.a};
                expected=over(source,black,radii.coverage(destination,x+0.5f,y+0.5f)!);
            }
            pixel("RGBA image",bytes,x,y,expected);
        }
    }
    // Actual SVG color/alpha rasters use the same image atlas and tint contract.
    svg::Registry vectors; vectors.init()!; defer vectors.close()!!;
    assets::SourceRegistry sources; sources.init()!; defer sources.close()!!;
    String vector_xml="<svg xmlns='http://www.w3.org/2000/svg' width='20' height='10'><rect x='2' y='2' width='16' height='6' fill='#804020' opacity='.5'/></svg>";
    assets::Item[1] items={{"icons/check.svg",(char[])vector_xml}};
    assets::Source asset_source=assets::memory(&sources,items[..])!;
    svg::Cache* vector_cache=mem::new(svg::Cache); defer mem::free(vector_cache);
    vector_cache.init(asset_source,&vectors,&images)!; asset_source.release()!; defer vector_cache.close()!!;
    foreach (svg::Mode mode : {svg::Mode.COLOR,svg::Mode.ALPHA,svg::Mode.COLOR})
    {
        scene.reset(); scene.images.reset()!;
        image::Owner raster=vector_cache.rasterize("icons/check.svg",{32,16},mode)!;
        char[2048] cpu; (void)raster.copy_rgba(cpu[..])!;
        ui::Rect target={9,17,32,16}; ui::Rect clipped={13,20,20,10};
        if (mode == svg::Mode.ALPHA) { scene.@clip(clipped) { scene.sprite(raster,target,ink)!; }!; }
        else { scene.sprite(raster,target,ink)!; }
        raster.release()!;
        capture(&device,scene,bytes,false,true,{0,0,0,0})!;
        for (uint y=0;y<H;y++)
        {
            for (uint x=0;x<W;x++)
            {
                color::Linear source;
                if (target.contains(x+0.5f,y+0.5f) && (mode == svg::Mode.COLOR || clipped.contains(x+0.5f,y+0.5f)))
                {
                    uint at=((y-17)*32+x-9)*4;
                    source={color::decode_channel(cpu[at]/255.0f)*ink.r,color::decode_channel(cpu[at+1]/255.0f)*ink.g,color::decode_channel(cpu[at+2]/255.0f)*ink.b,cpu[at+3]/255.0f*ink.a};
                }
                pixel("resvg color/alpha icon",bytes,x,y,over(source,{0,0,0,0}),2,source);
            }
        }
    }
    svg::CacheStats cache_stats=vector_cache.stats()!;
    if (cache_stats.loads != 1 || cache_stats.parses != 1 || cache_stats.rasters != 2 || cache_stats.hits != 1) return gpu::RENDER_FAILED~;
    vector_cache.close()!;
    // Actual DirectWrite raster: compare the GPU mask at exact integer placement.
    scene.reset_text()!;
    text::Run glyphs=scene.atlas.prepare("Ag",24)!;
    float gx=12-glyphs.offset_x; float gy=16-glyphs.offset_y;
    scene.shaped_run(glyphs,12,16,ink)!;
    capture(&device,scene,bytes,true,false,{0,0,0,0})!;
    uint partial=0;
    for (uint y=0;y<H;y++)
    {
        for (uint x=0;x<W;x++)
        {
            float mask=0;
            if (x+0.5f>=gx && y+0.5f>=gy && x+0.5f<gx+glyphs.pixel_width && y+0.5f<gy+glyphs.pixel_height)
            {
                mask=scene.atlas.pixels[(glyphs.y+y-(uint)gy)*text::WIDTH+glyphs.x+x-(uint)gx]/255.0f;
            }
            if (mask>0 && mask<1) partial++;
            pixel("DirectWrite R8 glyph",bytes,x,y,over(ink,{0,0,0,0},mask),2,ink);
        }
    }
    if (partial<10) return gpu::RENDER_FAILED~;
    // Original GSUB font: feature-selected shaping must upload the matching mask.
    text::FontRegistry feature_fonts; feature_fonts.init()!; defer feature_fonts.close()!!;
    text::FontFile feature_file=text::font_bytes(&feature_fonts,font_fixture::FEATURES[..])!;
    text::Font primary=feature_file.select("GPUI-C3-FeatureFont")!;
    text::FontFeature[2] stylistic_entries={text::feature("calt",0)!,text::feature("ss01",1)!};
    text::FontFeature[1] both_entries={text::feature("ss01",1)!};
    text::Font[4] faces={primary,primary.with_features(text::disable_ligatures())!,primary.with_features(text::font_features(stylistic_entries[..])!)!,primary.with_features(text::font_features(both_entries[..])!)!};
    float[4] advances={30,24,30,36};
    foreach (i,face : faces)
    {
        scene.reset_text()!;
        text::Run shaped=scene.atlas.prepare("AB",20,face)!;
        if (math::abs(shaped.width-advances[i])>0.01f) return gpu::RENDER_FAILED~;
        float left=12-shaped.offset_x; float top=16-shaped.offset_y;
        scene.shaped_run(shaped,12,16,ink)!;
        capture(&device,scene,bytes,true,false,{0,0,0,0})!;
        for (uint y=0;y<H;y++)
        {
            for (uint x=0;x<W;x++)
            {
                float mask=0;
                if (x+0.5f>=left && y+0.5f>=top && x+0.5f<left+shaped.pixel_width && y+0.5f<top+shaped.pixel_height)
                {
                    mask=scene.atlas.pixels[(shaped.y+y-(uint)top)*text::WIDTH+shaped.x+x-(uint)left]/255.0f;
                }
                pixel("GSUB feature glyph mask",bytes,x,y,over(ink,{0,0,0,0},mask),2,ink);
            }
        }
    }
    text::FontFile narrow_file=text::font_bytes(&feature_fonts,font_fixture::NARROW[..])!;
    text::FontFile wide_file=text::font_bytes(&feature_fonts,font_fixture::WIDE[..])!;
    text::Font narrow_face=narrow_file.select("GPUI-C3-TestFont")!;
    text::Font wide_face=wide_file.select("GPUI-C3-TestFont")!;
    for (uint variant=0;variant<3;variant++)
    {
        text::FontRun[2] font_runs={{1,variant == 0 ? narrow_face : wide_face},{1,variant == 0 ? wide_face : narrow_face}};
        if (variant == 2) font_runs={{1,faces[1]},{1,faces[3]}};
        scene.reset_text()!;
        text::Run shaped=scene.atlas.prepare_runs("AB",20,font_runs[..])!;
        if (math::abs(shaped.width-30)>0.01f) return gpu::RENDER_FAILED~;
        float left=12-shaped.offset_x; float top=16-shaped.offset_y;
        scene.shaped_run(shaped,12,16,ink)!;
        capture(&device,scene,bytes,true,false,{0,0,0,0})!;
        for (uint y=0;y<H;y++)
        {
            for (uint x=0;x<W;x++)
            {
                float mask=0;
                if (x+0.5f>=left && y+0.5f>=top && x+0.5f<left+shaped.pixel_width && y+0.5f<top+shaped.pixel_height)
                {
                    mask=scene.atlas.pixels[(shaped.y+y-(uint)top)*text::WIDTH+shaped.x+x-(uint)left]/255.0f;
                }
                pixel("shared-layout mixed font mask",bytes,x,y,over(ink,{0,0,0,0},mask),2,ink);
            }
        }
    }
    for (uint variant=0;variant<3;variant++)
    {
        text::TextRun[2] styles={
            {.length=1,.font=narrow_face,.color={1,0,0,1},.background={0,0,1,1},.has_background=true},
            {.length=1,.font=wide_face,.color={0,1,0,1},.underline=text::decoration(1)!.tint({1,1,1,1})!,.strikethrough=text::decoration(2)!.tint({1,1,1,1})!}};
        if (variant == 2)
        {
            styles[0].has_background=false; styles[0].color=ink;
            styles[1].underline={}; styles[1].strikethrough={}; styles[1].color={0.9,0.06,0.14,0.4};
        }
        scene.reset_text()!;
        text::StyledLine line=scene.atlas.prepare_styled("AB",20,styles[..])!;
        ui::Rect clip={18,17,22,25};
        if (variant == 1) { scene.@clip(clip) { scene.styled_run(line,12,16)!; }!; }
        else { scene.styled_run(line,12,16)!; }
        capture(&device,scene,bytes,true,false,{0,0,0,0})!;
        for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
        {
            color::Linear expected=variant != 1 || clip.contains(x+0.5f,y+0.5f) ? rich_reference(scene,line,x,y) : (color::Linear){};
            pixel("rich colors/background/solid decorations",bytes,x,y,expected,2,{1,1,1,0});
        }
    }
    for (uint variant=0;variant<4;variant++)
    {
        text::LineOptions options=text::line_options(variant%2 ? 8.0f : 40.0f,variant%2 ? -2.0f : 3.0f)!;
        scene.reset_text()!;
        if (variant<2)
        {
            text::Run run=scene.atlas.prepare("AB",20,narrow_face,options)!;
            if (math::abs(run.width-(variant == 0 ? 30.0f : 20.0f))>0.01f || run.height != options.height) return gpu::RENDER_FAILED~;
            scene.shaped_run(run,12,16,ink)!;
            capture(&device,scene,bytes,true,false,{0,0,0,0})!;
            float left=12-run.offset_x; float top=16-run.offset_y;
            for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
            {
                float mask=0;
                if (x+0.5f>=left && y+0.5f>=top && x+0.5f<left+run.pixel_width && y+0.5f<top+run.pixel_height)
                { mask=scene.atlas.pixels[(run.y+y-(uint)top)*text::WIDTH+run.x+x-(uint)left]/255.0f; }
                pixel("line height and tracking glyphs",bytes,x,y,over(ink,{0,0,0,0},mask),2,ink);
            }
        }
        else
        {
            text::TextRun[2] styles={
                {.length=1,.font=narrow_face,.color={1,0,0,1},.background={0,0,1,1},.has_background=true},
                {.length=1,.font=wide_face,.color={0,1,0,1},.underline=text::decoration()!.tint({1,1,1,1})!,.strikethrough=text::decoration(2)!.tint({1,1,1,1})!}};
            text::StyledLine line=scene.atlas.prepare_styled("AB",20,styles[..],options)!;
            if (math::abs(line.width-(variant == 2 ? 36.0f : 26.0f))>0.01f || line.height != options.height) return gpu::RENDER_FAILED~;
            scene.styled_run(line,12,16)!;
            capture(&device,scene,bytes,true,false,{0,0,0,0})!;
            for (uint y=0;y<H;y++) for (uint x=0;x<W;x++) pixel("rich configured line box",bytes,x,y,rich_reference(scene,line,x,y),2,{1,1,1,0});
        }
    }
    // Actual rich wavy band, including fractional authored thickness/line options.
    scene.reset_text()!;
    text::TextRun[2] wave_styles={
        {.length=1,.font=narrow_face,.color=ink,.background={0,0,1,1},.has_background=true},
        {.length=1,.font=wide_face,.color={0.9,0.06,0.14,0.4},.underline=text::decoration(1.5f,true)!.tint({1,1,1,1})!}};
    wave_styles[0].underline=wave_styles[1].underline;
    text::StyledLine wave_line=scene.atlas.prepare_styled("AB",20,wave_styles[..],text::line_options(40,0.5f)!)!;
    scene.styled_run(wave_line,12,16)!;
    capture(&device,scene,bytes,true,false,{0,0,0,0})!;
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++) pixel("rich wavy underline",bytes,x,y,rich_reference(scene,wave_line,x,y),2,{1,1,1,0});
    narrow_file.release()!; wide_file.release()!; feature_file.release()!;
    uint wave_partial=0;
    for (uint variant=0;variant<3;variant++)
    {
        scene.reset();
        float thickness=variant == 0 ? 2.0f : variant == 1 ? 1.5f : 3.0f;
        float origin_x=variant == 0 ? 7.5f : 9.0f;
        float origin_y=variant == 0 ? 14.5f : variant == 1 ? 30.0f : 48.0f;
        text::Decoration style=text::decoration(thickness,true)!;
        color::Linear color=variant == 1 ? (color::Linear){0.9,0.06,0.14,0.4} : ink;
        ui::HorizontalSpan[4] excluded={{25.25f,37.75f},{31,42},{-100,-2},{70,68}};
        ui::HorizontalSpan[] spans=variant == 1 ? excluded[..] : (ui::HorizontalSpan[]){};
        ui::Rect clip=variant == 0 ? (ui::Rect){15.25f,15,50,4} : (ui::Rect){12,49,60,6};
        if (variant == 1) { scene.underline(origin_x,origin_y,72,style,color,spans)!; }
        else { scene.@clip(clip) { scene.underline(origin_x,origin_y,72,style,color,spans)!; }!; }
        capture(&device,scene,bytes,false,false,{0,0,0,0})!;
        // Independent source-formula reference, with known 1x snapped geometry.
        float ox=variant == 0 ? 7.0f : 9.0f;
        float oy=variant == 0 ? 14.0f : variant == 1 ? 30.0f : 48.0f;
        float stroke=variant == 1 ? 1.0f : thickness; float height=3*stroke;
        for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
        {
            float px=x+0.5f; float py=y+0.5f; float mask=0;
            bool inside=px>=ox && px<ox+72 && py>=oy && py<oy+height && (variant == 1 || clip.contains(px,py));
            foreach (span : spans) if (span.start<=px && px<span.end) inside=false;
            if (inside)
            {
                float phase=(px-ox)/height*(3.14159265358979323846f*2*stroke/height);
                float amplitude=stroke*0.8f/height;
                float slope=math::cos(phase)*amplitude*(3.14159265358979323846f*2*stroke/height);
                float distance=((py-oy)/height-0.5f-math::sin(phase)*amplitude)*height/math::sqrt(1+slope*slope);
                mask=math::clamp(0.5f-(math::abs(distance)-stroke/2),0.0f,1.0f);
                if (mask>0 && mask<1) wave_partial++;
            }
            pixel("analytic wave/clipped exclusions",bytes,x,y,over(color,{0,0,0,0},mask),2,color);
        }
    }
    if (wave_partial<30) return gpu::RENDER_FAILED~;
    io::printfn("Analytic wave probe: %d fractional-coverage pixels, original phase across clips/exclusions",wave_partial);
    // Lyon rectangle with a hole; half alpha catches triangle seam overdraw.
    scene.reset(); paths::Registry paths; paths.init()!; defer paths.close()!!;
    paths::Builder builder=paths::fill();
    paths::Point[4] outer={{8,8},{88,8},{88,72},{8,72}};
    paths::Point[4] hole={{30,25},{66,25},{66,55},{30,55}};
    builder.add_polygon(outer[..])!; builder.add_polygon(hole[..])!;
    paths::Path mesh=builder.build(&paths)!; defer mesh.release()!!;
    scene.path(mesh,{0,0},ink)!;
    capture(&device,scene,bytes)!;
    ui::Rect outside={8,8,80,64}; ui::Rect inside={30,25,36,30};
    for (uint y=0;y<H;y++)
    {
        for (uint x=0;x<W;x++) pixel("Lyon hole/shared edges",bytes,x,y,over(ink,black,outside.contains(x+0.5f,y+0.5f) && !inside.contains(x+0.5f,y+0.5f) ? 1 : 0));
    }
    // Diagnostics keep provenance/admission checks even in optimized unchecked builds.
    gpu::Offscreen moved=device;
    if (try moved.capture({},bytes)) return gpu::RENDER_FAILED~;
    if (try moved.close()) return gpu::RENDER_FAILED~;
    foreach (&byte : bytes) *byte=73;
    if (try device.capture({},bytes[:bytes.len-1])) return gpu::RENDER_FAILED~;
    gpu::Quad[1] invalid={{.width=1,.height=1,.image_mode=9}};
    if (try device.capture(invalid[..],bytes)) return gpu::RENDER_FAILED~;
    uint captures=device.captures; device.captures=64;
    if (try device.capture({},bytes)) return gpu::RENDER_FAILED~;
    device.captures=captures;
    uint thread=device.thread; device.thread=0;
    if (try device.capture({},bytes)) return gpu::RENDER_FAILED~;
    device.thread=thread;
    foreach (byte : bytes) if (byte != 73) return gpu::RENDER_FAILED~;
    // A valid solid draw after text must reset the default white atlas texel.
    scene.reset(); scene.quad(box,ink)!; capture(&device,scene,bytes)!;
    for (uint y=0;y<H;y++)
    {
        for (uint x=0;x<W;x++) pixel("white atlas reset",bytes,x,y,over(ink,black,box.contains(x+0.5f,y+0.5f) ? 1 : 0));
    }
    scene.reset();
    scene.quads[0]={.x=box.x,.y=box.y,.width=box.width,.height=box.height,.shape_x=box.x,.shape_y=box.y,.shape_width=box.width,.shape_height=box.height,.r=1,.g=1,.b=1,.a=1,.corner_tl=13,.image_mode=5};
    scene.count=1; capture(&device,scene,bytes,false,false,{0,0,0,0})!;
    for (uint y=0;y<H;y++)
    {
        for (uint x=0;x<W;x++) pixel("zero-edge raw border",bytes,x,y,{0,0,0,0},0);
    }
    device.close()!;
    if (try device.capture({},bytes)) return gpu::RENDER_FAILED~;
    io::printfn("Actual offscreen GPU: %d frames, %d channel comparisons, %d mismatches, max error %d/255; %d fractional glyph pixels",frames,comparisons,mismatches,maximum_error,partial);
}
fn int main() @if(!$defined(gpu::BACKEND_PIXEL_MATRIX))
{
    if (catch err=run()) { io::eprintfn("Offscreen GPU check failed: %s",err); return 1; }
    return mismatches ? 1 : 0;
}

// Independent16x16 subpixel point/union reference, including pinned scan
// conversion edge ownership and4x4 A8 resolve. No production mask is the oracle.
module gpu;
import ui,ui::path,text,render::color,std::math,std::io,std::io::file,libc;
alias path=module ui::path;
const AA_W=96;const AA_H=96;const AA_GRID=16;
struct DPoint { double x,y; }
fn void aa_check(bool condition,String message)
{if(!condition){io::eprintfn("PATH AA GPU V213 FAILED: %s",message);libc::exit(1);}}
fn bool aa_edge(DPoint a,DPoint b,DPoint p)
{
    double value=(b.x-a.x)*(p.y-a.y)-(b.y-a.y)*(p.x-a.x);
    return value>0 || (value==0 && (b.y>a.y || (b.y==a.y && b.x<a.x)));
}
fn char[] aa_reference(path::Triangle[] triangles,path::Point origin,float scale,ui::Rect clip)
{
    uint width=AA_W*AA_GRID;uint height=AA_H*AA_GRID;
    char[] covered=mem::new_array(char,(sz)width*height);defer mem::free(covered);
    foreach(t:triangles)
    {
        DPoint a={((double)t.a.x+origin.x)*scale,((double)t.a.y+origin.y)*scale};
        DPoint b={((double)t.b.x+origin.x)*scale,((double)t.b.y+origin.y)*scale};
        DPoint c={((double)t.c.x+origin.x)*scale,((double)t.c.y+origin.y)*scale};
        int left=(int)math::max(0.0,math::floor(math::min(a.x,math::min(b.x,c.x))*AA_GRID));
        int top=(int)math::max(0.0,math::floor(math::min(a.y,math::min(b.y,c.y))*AA_GRID));
        int right=(int)math::min((double)width,math::ceil(math::max(a.x,math::max(b.x,c.x))*AA_GRID));
        int bottom=(int)math::min((double)height,math::ceil(math::max(a.y,math::max(b.y,c.y))*AA_GRID));
        for(int y=top;y<bottom;y++)for(int x=left;x<right;x++)
        {
            DPoint p={((double)x+0.5)/AA_GRID,((double)y+0.5)/AA_GRID};
            if(aa_edge(a,b,p) && aa_edge(b,c,p) && aa_edge(c,a,p))covered[(sz)y*width+x]=1;
        }
    }
    char[] result=mem::new_array(char,AA_W*AA_H);
    for(uint y=0;y<AA_H;y++)for(uint x=0;x<AA_W;x++)
    {
        if((float)x+0.5f<clip.x*scale || (float)y+0.5f<clip.y*scale || (float)x+0.5f>=(clip.x+clip.width)*scale || (float)y+0.5f>=(clip.y+clip.height)*scale)continue;
        uint total=0;
        for(uint gy=0;gy<4;gy++)for(uint gx=0;gx<4;gx++)
        {
            uint count=0;
            for(uint sy=0;sy<4;sy++)for(uint sx=0;sx<4;sx++)
            {sz row=(sz)y*16+(sz)gy*4+sy;sz col=(sz)x*16+(sz)gx*4+sx;count+=covered[row*width+col];}
            total+=math::min(255u,count*16);
        }
        result[y*AA_W+x]=(char)((total+8)/16);
    }
    return result;
}
fn uint aa_srgb(double linear)
{
    double value=linear<=0.0031308 ? linear*12.92 : 1.055*math::pow(linear,1.0/2.4)-0.055;
    return (uint)math::round(math::clamp(value,0.0,1.0)*255);
}
fn path::Path aa_shape(path::Registry* registry,uint kind)
{
    path::Builder b=kind==3 ? path::stroke(2.5) : path::fill();b.options.tolerance=0.01;
    switch(kind)
    {
        case 0: path::Point[4] points={{0,0},{26,0},{26,22},{0,22}};b.add_polygon(points[..])!!;
        case 1:
            path::Point[4] outer={{0,0},{32,0},{32,30},{0,30}};path::Point[4] inner={{7,7},{25,7},{25,23},{7,23}};
            b.add_polygon(outer[..])!!;b.add_polygon(inner[..])!!;
        case 2:
            b.move_to({0,0})!!;b.cubic_bezier_to({38,8},{8,34},{27,-9})!!;b.line_to({33,30})!!;b.curve_to({0,0},{-8,24})!!;b.close()!!;
        case 3:
            b.options.start_cap=path::Cap.ROUND;b.options.end_cap=path::Cap.ROUND;b.options.join=path::Join.ROUND;
            b.move_to({0,10})!!;b.arc_to({23,14},0,false,true,{44,10})!!;float[2] pattern={6,5};b.dash_array(pattern[..])!!;
    }
    return b.build(registry)!!;
}
fn void aa_case(uint kind,float scale,path::Point origin,ui::Rect clip,ui::Color color)
{
    path::Registry registry;registry.init()!!;path::Path shape=aa_shape(&registry,kind);
    path::Triangle[] triangles=mem::new_array(path::Triangle,shape.triangle_count()!!);defer mem::free(triangles);(void)shape.copy_triangles(triangles)!!;
    char[] reference=aa_reference(triangles,origin,scale,clip);defer mem::free(reference);
    ui::Scene* scene=mem::new(ui::Scene);defer mem::free(scene);scene.reset_text()!!;scene.logical_scale=3;
    scene.@clip(clip){scene.path_aa(shape,origin,color,scale)!!;}!!;
    // All pixels and placement survive final source retirement and cache free.
    shape.release()!!;registry.close()!!;
    scene.scale_output(3)!!;
    Offscreen device;device.open(AA_W,AA_H)!!;defer device.close()!!;
    char[AA_W*AA_H*4] pixels;device.capture(scene.paint(),pixels[..],scene.atlas.data(),{}, {0,0,0,0})!!;
    uint maximum=0;uint coverage_maximum=0;uint partial=0;uint interior=0;uint compared=0;
    for(uint y=0;y<AA_H;y++)for(uint x=0;x<AA_W;x++)
    {
        uint expected=reference[y*AA_W+x];if(expected && expected<255)partial++;if(expected==255)interior++;
        uint actual_mask=0;
        foreach(q:scene.paint())
        {
            float px=(float)x+0.5f;float py=(float)y+0.5f;
            if(px>=q.x && py>=q.y && px<q.x+q.width && py<q.y+q.height)
            {
                aa_check(q.width==q.uw && q.height==q.vh,"Physical path paint has one A8 texel per device pixel");
                uint u=(uint)math::floor(q.u+px-q.x);uint v=(uint)math::floor(q.v+py-q.y);
                actual_mask=scene.atlas.pixels[v*text::WIDTH+u];
            }
        }
        uint coverage_delta=(uint)math::abs((int)actual_mask-(int)expected);coverage_maximum=math::max(coverage_maximum,coverage_delta);
        // tiny-skia additionally quantizes line stepping in fixed point; a few
        // near-edge grid samples can differ from exact double half-plane tests.
        if(coverage_delta>4){io::eprintfn("AA coverage diff kind%d scale%f at%d,%d actual%d reference%d",kind,scale,x,y,actual_mask,expected);aa_check(false,"Uploaded coverage matches independent16x16 union point oracle within fixed-point edge precision");}
        // Validate shader sampling/blending separately after the independent
        // coverage assertion; low A8 errors expand nonlinearly in sRGB shadows.
        double alpha=(double)actual_mask/255*color.a;
        uint[4] channels={aa_srgb(color.r*alpha),aa_srgb(color.g*alpha),aa_srgb(color.b*alpha),(uint)math::round(alpha*255)};
        double stored_alpha=(double)channels[3]/255;
        double low_alpha=math::min(alpha,stored_alpha);double high_alpha=math::max(alpha,stored_alpha);
        double[3] rgb={color.r,color.g,color.b};
        uint delta=0;
        for(uint c=0;c<4;c++)
        {
            uint actual=pixels[(y*AA_W+x)*4+c];delta=math::max(delta,(uint)math::abs((int)actual-(int)channels[c]));compared++;
            // RGBA8 blending may round source alpha before color multiplication.
            // Bound that one known format quantization, then one sRGB byte step.
            uint low=c==3 ? channels[c] : aa_srgb(rgb[c]*low_alpha);
            uint high=c==3 ? channels[c] : aa_srgb(rgb[c]*high_alpha);
            if((int)actual<(int)low-1 || actual>high+1)
            {io::eprintfn("AA color diff kind%d scale%f at%d,%d channel%d mask%d actual%d interval%d..%d",kind,scale,x,y,c,actual_mask,actual,low,high);aa_check(false,"GPU sampling/color/clip/single-opacity obeys independent coverage andRGBA8 precision interval");}
        }
        maximum=math::max(maximum,delta);
    }
    aa_check(partial>0,"Every fractional/curved case has real antialiased edge pixels");
    if(kind<2)aa_check(interior>20,"Filled shape has seamless fully covered interior samples");
    io::printfn("Path AA GPU: kind%d scale%f / %d channel comparisons / %d partial pixels / coverage delta%d color delta%d / copied-source lifetime",kind,scale,compared,partial,coverage_maximum,maximum);
}
fn int main(String[] args)
{
    for(uint kind=0;kind<4;kind++)
    {
        aa_case(kind,1,{8.25,20.25},{1,1,80,80},{0.7,0.2,0.1,0.45});
        aa_case(kind,1.5,{3.25,15.5},{7.3,17.1,43.8,39.7},{0.2,0.7,0.4,0.6});
        aa_case(kind,2,{2.125,12.25},{0.25,11.25,38.5,31.5},{0.4,0.3,0.8,0.35});
    }
    path::Registry registry;registry.init()!!;path::Path filled=aa_shape(&registry,2);path::Path stroked=aa_shape(&registry,3);
    ui::Scene* gallery=mem::new(ui::Scene);defer mem::free(gallery);gallery.reset_text()!!;
    gallery.path(filled,{8.25,8.25},{0.3,0.7,1,0.7})!!;gallery.path_aa(filled,{136.25,8.25},{0.3,0.7,1,0.7})!!;
    gallery.path(stroked,{8.25,70.25},{1,0.5,0.2,0.7})!!;gallery.path_aa(stroked,{136.25,70.25},{1,0.5,0.2,0.7})!!;
    gallery.quad({127,0,1,128},{0.1,0.1,0.1,1})!!;
    filled.release()!!;stroked.release()!!;registry.close()!!;
    Offscreen device;device.open(256,128)!!;defer device.close()!!;char[] rgba=mem::new_array(char,256*128*4);defer mem::free(rgba);
    device.capture(gallery.paint(),rgba,gallery.atlas.data())!!;
    if(args.len==2)file::save(args[1],rgba)!!;
    io::printn("Path AA GPU V213 passed: independent16x16 union coverage, fractional scale/holes/curves/dashed round strokes, clip/opacity and source-free copied paint; no window");return 0;
}

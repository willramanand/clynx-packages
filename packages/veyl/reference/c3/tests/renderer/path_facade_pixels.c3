// Independent analytic stroke/ellipse pixels over the actual offscreen GPU.
// Triangle rasterization is deliberately still binary: this is not AA parity.
module gpu;
import ui,ui::path,render::color,std::io,std::math,libc;
alias path=module ui::path;
fn void path_pixel_check(bool value,String message)
{if(!value){io::eprintfn("PATH FACADE GPU V208 FAILED: %s",message);libc::exit(1);}}
fn int main()
{
    path::Registry registry;registry.init()!!;
    path::Builder dashed=path::stroke(4);dashed.move_to({4,12})!!;dashed.line_to({60,12})!!;
    float[2] pattern={7,5};dashed.dash_array(pattern[..])!!;path::Path line=dashed.build(&registry)!!;
    path::Builder arc=path::fill();arc.options.tolerance=0.01;arc.move_to({52,48})!!;arc.arc_to({12,8},0,false,true,{28,48})!!;arc.close()!!;
    path::Path ellipse=arc.build(&registry)!!;
    path::Builder curved=path::stroke(2);curved.options.tolerance=0.01;curved.move_to({60,24})!!;curved.arc_to({20,12},0,false,true,{20,24})!!;
    float[2] curved_pattern={5,3};curved.dash_array(curved_pattern[..])!!;path::Path dashed_arc=curved.build(&registry)!!;
    ui::Scene* scene=mem::new(ui::Scene);defer mem::free(scene);
    scene.@clip({12,5,48,30}){scene.path(line,{4,4},{1,0,0,0.5})!!;}!!;
    scene.@clip({0,0,44,80}){scene.path(ellipse,{0,0},{0,1,0,1})!!;}!!;
    scene.path(dashed_arc,{0,0},{0,0,1,1})!!;
    line.release()!!;ellipse.release()!!;dashed_arc.release()!!;registry.close()!!;
    Offscreen device;device.open(80,80)!!;defer device.close()!!;
    char[80*80*4] rgba;device.capture(scene.paint(),rgba[..])!!;
    uint stroke_pixels=0;uint ellipse_pixels=0;uint analytic_pixels=0;uint curved_pixels=0;
    for(uint y=0;y<80;y++)for(uint x=0;x<80;x++)
    {
        sz offset=((sz)y*80+x)*4;float px=(float)x+0.5;float py=(float)y+0.5;
        float position=px-8;float phase=position-math::floor(position/12)*12;
        bool red=px>=12 && px<60 && py>=14 && py<18 && phase<7;
        if(red)stroke_pixels++;
        path_pixel_check(math::abs((int)rgba[offset]-(red?188:0))<=1,"Every clipped dash pixel matches independent7-on5-off geometry and half-alpha sRGB ink");
        path_pixel_check(rgba[offset+1]==0 || rgba[offset+1]==255,"Existing triangle shader remains binary at arc edges");
        if(rgba[offset+1])ellipse_pixels++;
        float dx=(px-40)/12;float dy=(py-48)/8;float equation=dx*dx+dy*dy;
        if(math::abs(equation-1)>0.1)
        {
            bool green=px<44 && py>=48 && equation<1;analytic_pixels++;
            path_pixel_check((rgba[offset+1]!=0)==green,"Ellipse pixels away from approximation boundary follow analytic semicircle and exact clipping");
        }
        if(rgba[offset+2])
        {
            curved_pixels++;
            path_pixel_check(rgba[offset+2]==255 && px>=19 && px<=61 && py>=23 && py<=37,"Repaired measured arc paints finite binary ink inside independent stroke bounds");
        }
        path_pixel_check(rgba[offset+3]==255,"Captured path frame preserves opaque output alpha");
    }
    path_pixel_check(stroke_pixels>0 && ellipse_pixels>0 && analytic_pixels>6000,"Independent analytic checks observe actual dash and arc ink");
    path_pixel_check(curved_pixels>20 && curved_pixels<120,"Ordinary SVG arc plus dash pattern now yields real finite painted stroke");
    io::printfn("Path facade GPU V208 passed: %d dash pixels, %d ellipse pixels, %d curved dash pixels, %d analytic comparisons, source owners released before capture; no window; binary Scene.path route retained",stroke_pixels,ellipse_pixels,curved_pixels,analytic_pixels);
    return 0;
}

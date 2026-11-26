// Independent double scalar oracle for GPUI alpha_correction.hlsl (Apache-2.0),
// adapted upstream from Microsoft Terminal dwrite.cpp (MIT, Microsoft Corporation).
module grayscale_checks;
import text @public, gpu, ui, render::color, std::math, std::io, libc;
fn void check(bool value,String message)
{if(!value){io::eprintfn("GRAYSCALE V289 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch err=#expression)return err==expected;return false;}
fn double encode(double value)
{return value<=0.0031308 ? value*12.92 : 1.055*math::pow(value,1.0/2.4)-0.055;}
fn double decode(double value)
{return value<=0.04045 ? value/12.92 : math::pow((value+0.055)/1.055,2.4);}
fn double alpha(double coverage,color::Linear ink,double[4] gamma,double contrast)
{
    double b=0.30*encode(ink.r)+0.59*encode(ink.g)+0.11*encode(ink.b);
    double k=contrast*math::clamp(4*(0.75-b),0.0,1.0);
    double x=coverage*(k+1)/(coverage*k+1);
    double y=x+x*(1-x)*((gamma[0]*b+gamma[1])*x+gamma[2]*b+gamma[3]);
    return math::clamp(y*ink.a,0.0,1.0);
}
fn gpu::Quad quad(color::Linear ink,text::SubpixelSettings settings,float coverage_u=1)
{return {.width=1,.height=1,.r=ink.r,.g=ink.g,.b=ink.b,.a=ink.a,.u=coverage_u,.uw=1,.vh=1,.image_mode=8,.color1_r=settings.gamma_ratios[0],.color1_g=settings.gamma_ratios[1],.color1_b=settings.gamma_ratios[2],.color1_a=settings.gamma_ratios[3],.gradient_x=settings.grayscale_contrast};}
fn void run()
{
    double[4] gamma={0.14805441599384853,-0.8945945098039215,1.4759080107650904,-0.32466823529411765};
    double[5] inks={0,0.25,0.5,0.75,1};
    double[5] expected={0.461985649964,0.549464036339,0.636942422715,0.597621480969,0.694492432141};
    foreach(i,value:inks)
    {float linear=(float)decode(value);check(math::abs(alpha(0.5,{linear,linear,linear,1},gamma,1)-expected[i])<0.000002,"Independent gamma1.8 dark/light encoded brightness anchors");}
    check(math::abs(alpha(128.0/255,{1,0,0,0.4f},gamma,1)-0.227453621773)<0.000002,"Red foreground alpha anchor");
    check(math::abs(alpha(64.0/255,{(float)decode(0.2),(float)decode(0.3),(float)decode(0.4),0.35f},gamma,0.6)-0.105642190009)<0.000002,"Colored palette and distinct grayscale contrast anchor");
    check(alpha(0,{0,0,0,1},gamma,1)==0 && alpha(1,{0,0,0,1},gamma,1)==1,"Coverage endpoints preserve exact alpha");
    check(math::abs(alpha(0.5,{0,0,0,0.2f},{0,0,0,4},0)-0.3)<0.000002,"Final alpha clamps after multiplying foreground alpha");
    char[] pixels=mem::new_array(char,text::WIDTH*text::HEIGHT);defer mem::free(pixels);pixels[0]=255;pixels[1]=128;
    text::SubpixelSettings settings=text::subpixel_settings(1.8f,9,true,0.6f);
    gpu::Quad[1] quads={quad({0.2f,0.3f,0.4f,0.5f},settings)};
    gpu::validate_scene(quads[..],pixels)!!;
    check(@fault_is(gpu::validate_scene(quads[..]),gpu::INVALID_SCENE),"Mode8 requires A8 atlas without optional dual-source support");
    quads[0].gradient_y=1;check(@fault_is(gpu::validate_scene(quads[..],pixels),gpu::INVALID_SCENE),"Mode8 rejects RGB channel order payload");quads[0].gradient_y=0;
    quads[0].gradient_x=-1;check(@fault_is(gpu::validate_scene(quads[..],pixels),gpu::INVALID_SCENE),"Mode8 checks independent contrast");quads[0].gradient_x=0.6f;
    quads[0].color1_r=bitcast(0x7fc00000U,float);check(@fault_is(gpu::validate_scene(quads[..],pixels),gpu::INVALID_SCENE),"Mode8 rejects nonfinite gamma ratios");
    io::printn("Grayscale V289 seven scalar anchors, final-clamp order and A8 glyph-only admission passed");
}

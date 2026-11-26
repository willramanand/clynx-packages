module animated_image_pixel_checks;
import gpu @public,wgpu::raw @public,image,ui,gpui,ui::elements,std::io,std::math,libc;
alias el=module ui::elements;
uint comparisons;
fn void check(bool value,String message)
{if(!value){io::eprintfn("ANIMATED GPU CHECK FAILED: %s",message);libc::exit(1);}}
fn void pixel(char[] bytes,uint x,uint y,char[4] expected)
{sz offset=((sz)y*64+x)*4;foreach(i,value:expected){comparisons++;check(bytes[offset+i]==value,"Independent decoded-frame output channels");}}
fn char encoded(double linear)
{double s=linear<=0.0031308 ? linear*12.92 : 1.055*math::pow(linear,1.0/2.4)-0.055;return (char)math::round(s*255);}
fn void near(char[] bytes,uint x,uint y,char[4] expected)
{sz offset=((sz)y*64+x)*4;foreach(i,value:expected){comparisons++;check(math::abs((int)bytes[offset+i]-(int)value)<=1,"Independent bilinear clip-edge output channels");}}
fn int main(String[] args)
{
    gpu::PixelBackend selected;
    if(args.len>2)return 2;
    if(args.len==2)
    {
        switch(args[1]){case "Auto":selected={};case "DX12":selected.backend=wgpu::raw::BACKEND_TYPE_D3_D12;case "Vulkan":selected.backend=wgpu::raw::BACKEND_TYPE_VULKAN;default:return 2;}
    }
    image::Registry registry;registry.init()!!;
    image::Owner gif=image::decode(&registry,$embed("../data/images/animation/disposal.gif"))!!;
    image::Owner webp=image::decode(&registry,$embed("../data/images/animation/partial.webp"))!!;
    ui::Scene* scene=mem::new(ui::Scene);defer {scene.images.close()!!;mem::free(scene);}scene.images.reset()!!;
    image::Run[6] runs;
    for(uint i=0;i<4;i++)runs[i]=scene.images.prepare(gif,i)!!;
    for(uint i=0;i<2;i++)runs[i+4]=scene.images.prepare(webp,i)!!;
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;
    el::Tree tree;tree.init(app)!!;
    tree.@frame({0,0,64,32},el::box((el::Key)1,32).picture(gif,el::ImageFit.STRETCH,{1,1,1,1},1);el::Frame f){f.finish()!!;}!!;
    gif.release()!!;webp.release()!!;registry.close()!!;
    gpu::Offscreen device;gpu::open_offscreen_backend(&device,64,32,selected)!!;defer device.close()!!;
    char[64*32*4] output;
    for(uint i=0;i<6;i++)
    {
        scene.reset();scene.sprite_run(runs[i],{0,0,64,32})!!;
        device.capture(scene.paint(),output[..],{},scene.images.data()!!,{0,0,0,1})!!;
        // Linear sampling: x15 is in texel0's clamped half band, x48 at texel1's center.
        pixel(output[..],15,16,i==1 || i==5?(char[4]){0,255,0,255}:(char[4]){255,0,0,255});
        pixel(output[..],48,16,i==2?(char[4]){0,0,255,255}:i==3?(char[4]){0,0,0,255}:(char[4]){255,0,0,255});
    }
    device.capture(tree.quads()!!,output[..],tree.text_pixels()!!,tree.image_pixels()!!,{0,0,0,1},tree.image_pages()!!)!!;
    pixel(output[..],15,16,{0,255,0,255});pixel(output[..],48,16,{255,0,0,255});
    scene.reset();scene.@clip({0,0,32,32}){scene.sprite_run(runs[2],{0,0,64,32})!!;}!!;
    device.capture(scene.paint(),output[..],{},scene.images.data()!!,{0,0,0,1})!!;
    // Clip-edge column keeps the unclipped value: frame 2 is red|blue, 32x
    // upscale, so x16 blends texel0/texel1 by f=(16.5/32)-0.5 in linear RGB.
    double f=16.5/32-0.5;
    near(output[..],16,16,{encoded(1-f),0,encoded(f),255});pixel(output[..],48,16,{0,0,0,255});
    tree.close()!!;app.close()!!;
    io::printfn("ANIMATED_GPU_RESULT frames=%d channel_comparisons=%d mismatches=0",device.captures,comparisons);return 0;
}

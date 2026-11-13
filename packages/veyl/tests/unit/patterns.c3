// CPU encoding of GPUI PatternSlash/Checkerboard background packets.
module pattern_checks;
import ui @public, gpu, image, text, std::math, std::io, libc;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("PATTERN CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn void constructors()
{
    // Pinned pattern_slash: (value * 255.0) as u32, decoded as scaled / 255.
    ui::PatternBackground slash=ui::pattern_slash({1,0,0,1},1.5f,2.25f)!!;
    check(slash.kind==ui::PatternKind.SLASH && slash.width==382.0f/255 && slash.interval==573.0f/255,"Slash width/interval quantize to 1/255 like pinned packing");
    check(ui::pattern_slash({1,0,0,1},0,3)!!.width==0 && ui::pattern_slash({1,0,0,1},2,0)!!.interval==0,"Either slash length may be zero");
    check(@fault_is(ui::pattern_slash({1,0,0,1},0,0),ui::INVALID_RECT) && @fault_is(ui::pattern_slash({1,0,0,1},0.001f,0.001f),ui::INVALID_RECT),"Zero quantized period rejects (shader divides by height)");
    check(@fault_is(ui::pattern_slash({1,0,0,1},-1,2),ui::INVALID_RECT) && @fault_is(ui::pattern_slash({1,0,0,1},bitcast(0x7fc00000U,float),2),ui::INVALID_RECT) && @fault_is(ui::pattern_slash({1,0,0,1},2,bitcast(0x7f800000U,float)),ui::INVALID_RECT) && @fault_is(ui::pattern_slash({1,0,0,1},2000000,1),ui::INVALID_RECT),"Negative, nonfinite and oversized lengths reject");
    check(@fault_is(ui::pattern_slash({2,0,0,1},1,1),ui::INVALID_RECT),"Unbounded color rejects");
    ui::PatternBackground board=ui::checkerboard({0,0,1,0.5f},6)!!;
    check(board.kind==ui::PatternKind.CHECKERBOARD && board.width==6 && board.interval==0,"Checkerboard keeps exact cell size");
    check(@fault_is(ui::checkerboard({0,0,1,1},0),ui::INVALID_RECT) && @fault_is(ui::checkerboard({0,0,1,1},-2),ui::INVALID_RECT) && @fault_is(ui::checkerboard({0,0,1,1},bitcast(0x7fc00000U,float)),ui::INVALID_RECT),"Nonpositive or nonfinite cell size rejects");
}
fn void packets()
{
    ui::Scene* scene=mem::new(ui::Scene);defer mem::free(scene);
    ui::PatternBackground board=ui::checkerboard({0.25f,0.5f,0.75f,1},4)!!;
    scene.@clip({5,6,100,100}){scene.pattern({1,2,20,10},board,30,2)!!;}!!;
    gpu::Quad q=scene.paint()[0];
    check(scene.count==1 && q.paint_mode==7 && q.image_mode==0 && q.gradient_x==4 && q.gradient_y==0,"Checkerboard packet mode7 carries cell size");
    check(q.x==5 && q.y==6 && q.width==16 && q.height==6 && q.shape_x==1 && q.shape_y==2 && q.shape_width==20 && q.shape_height==10,"Clip trims rect, shape keeps unclipped phase origin");
    check(q.r==0.25f && q.g==0.5f && q.b==0.75f && q.a==1 && q.radius==5 && q.stroke==2 && !q.color1_a && !q.stop0 && !q.stop1,"Linear color, clamped radius, zero gradient payload");
    gpu::validate_scene(scene.paint())!!;
    scene.reset();
    scene.@opacity(0.5f){scene.pattern({0,0,8,8},ui::pattern_slash({1,1,1,0.8f},2,4)!!)!!;}!!;
    q=scene.paint()[0];
    check(q.paint_mode==6 && q.gradient_x==2 && q.gradient_y==4 && math::abs(q.a-0.4f)<0.00001f,"Slash packet mode6 width/interval, opacity scales alpha");
    gpu::validate_scene(scene.paint())!!;
    // Pinned window.rs scales bounds, not pattern lengths: device pixels.
    scene.scale_output(2)!!;
    q=scene.paint()[0];
    check(q.shape_width==16 && q.gradient_x==2 && q.gradient_y==4,"Logical scale leaves device-pixel pattern lengths unchanged");
    scene.reset();
    scene.pattern_corners({0,0,20,20},board,{1,2,30,4})!!;
    q=scene.paint()[0];
    check(q.paint_mode==7 && q.corner_tl==1 && q.corner_tr==2 && q.corner_br==10 && q.corner_bl==4 && !q.radius,"Per-corner radii pack and clamp");
    gpu::validate_scene(scene.paint())!!;
    scene.reset();
    scene.pattern({0,0,0,10},board)!!;
    check(!scene.count,"Empty bounds emit nothing");
    check(@fault_is(scene.pattern({0,0,10,10},{ui::PatternKind.CHECKERBOARD,{1,1,1,1},0,0}),ui::INVALID_RECT) && !scene.count,"Unvalidated zero-size value rejects before publication");
    // Renderer admission rejects malformed pattern packets.
    gpu::Quad base={.width=4,.height=4,.r=1,.a=1,.shape_width=4,.shape_height=4,.paint_mode=7,.gradient_x=2};
    gpu::Quad[1] one={base};gpu::validate_scene(one[..])!!;
    one[0]=base;one[0].gradient_y=1;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Checkerboard with interval rejects");
    one[0]=base;one[0].gradient_x=0;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Zero checker size rejects");
    one[0]=base;one[0].paint_mode=6;one[0].gradient_x=0;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Zero slash period rejects");
    one[0]=base;one[0].color1_a=1;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Gradient payload on pattern rejects");
    one[0]=base;one[0].image_mode=1;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Image pattern rejects");
    one[0]=base;one[0].gradient_x=bitcast(0x7f800000U,float);check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Nonfinite length rejects");
    one[0]=base;one[0].shape_width=0;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Empty pattern shape rejects");
    one[0]=base;one[0].paint_mode=8;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Unknown paint mode still rejects");
    one[0]=base;one[0].gradient_x=-2;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Negative checker size rejects");
    one[0]=base;one[0].paint_mode=6;one[0].gradient_y=-1;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Negative slash interval rejects");
    one[0]=base;one[0].paint_mode=6;one[0].gradient_x=-1;one[0].gradient_y=4;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Negative slash width rejects");
    one[0]=base;one[0].gradient_x=1000001;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Length above 1e6 rejects");
    one[0]=base;one[0].paint_mode=6;one[0].gradient_y=1000001;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Slash interval above 1e6 rejects");
    one[0]=base;one[0].g=1.5f;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Color channel above 1 rejects");
    one[0]=base;one[0].a=-0.1f;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Negative alpha rejects");
    one[0]=base;one[0].radius=2.5f;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Pattern radius above half rejects");
    one[0]=base;one[0].stroke=2.5f;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Pattern stroke above half rejects");
    one[0]=base;one[0].radius=2;one[0].stroke=2;gpu::validate_scene(one[..])!!;
    // Lengths below one 1/255 quantization step reject; exactly one step admits.
    one[0]=base;one[0].gradient_x=0.5f/255;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Checker size below 1/255 rejects");
    one[0]=base;one[0].paint_mode=6;one[0].gradient_x=0;one[0].gradient_y=0.5f/255;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Slash period below 1/255 rejects");
    one[0]=base;one[0].paint_mode=6;one[0].gradient_x=0.5f/255;one[0].gradient_y=2;check(@fault_is(gpu::validate_scene(one[..]),gpu::INVALID_SCENE),"Nonzero slash width below 1/255 rejects");
    one[0]=base;one[0].gradient_x=1.0f/255;gpu::validate_scene(one[..])!!;
    one[0]=base;one[0].paint_mode=6;one[0].gradient_x=0;one[0].gradient_y=1.0f/255;gpu::validate_scene(one[..])!!;
    check(@fault_is(ui::checkerboard({0,0,1,1},0.5f/255),ui::INVALID_RECT) && ui::checkerboard({0,0,1,1},1.0f/255)!!.width==1.0f/255,"Checker constructor enforces the 1/255 minimum");
}
// RGBA image source run (gradient.xy origin, stop0/1 size): untrimmed under
// clipping, inside its page, containing the uv run; zero falls back to uv.
fn void source_runs()
{
    char[] pixels=mem::new_array(char,image::WIDTH*image::HEIGHT*image::CHANNELS);defer mem::free(pixels);
    gpu::Quad base={.width=8,.height=8,.r=1,.g=1,.b=1,.a=1,.image_mode=1,.u=11,.v=20,.uw=2,.vh=4,.gradient_x=10,.gradient_y=20,.stop0=4,.stop1=4};
    gpu::Quad[1] one={base};gpu::validate_scene(one[..],{},pixels)!!;
    one[0]=base;one[0].gradient_x=0;one[0].gradient_y=0;one[0].stop0=0;one[0].stop1=0;gpu::validate_scene(one[..],{},pixels)!!;
    one[0]=base;one[0].gradient_x=11.5f;check(@fault_is(gpu::validate_scene(one[..],{},pixels),gpu::INVALID_SCENE),"Run must start at or before uv");
    one[0]=base;one[0].stop0=2.5f;check(@fault_is(gpu::validate_scene(one[..],{},pixels),gpu::INVALID_SCENE),"Run must end at or after uv run");
    one[0]=base;one[0].stop1=0;check(@fault_is(gpu::validate_scene(one[..],{},pixels),gpu::INVALID_SCENE),"Partial run lanes reject");
    one[0]=base;one[0].gradient_x=-1;one[0].u=0;check(@fault_is(gpu::validate_scene(one[..],{},pixels),gpu::INVALID_SCENE),"Negative run origin rejects");
    one[0]=base;one[0].stop0=(float)image::WIDTH;check(@fault_is(gpu::validate_scene(one[..],{},pixels),gpu::INVALID_SCENE),"Run past page 0 rejects");
    one[0]=base;one[0].stop1=bitcast(0x7fc00000U,float);check(@fault_is(gpu::validate_scene(one[..],{},pixels),gpu::INVALID_SCENE),"Nonfinite run rejects");
    char[] atlas=mem::new_array(char,text::WIDTH*text::HEIGHT);defer mem::free(atlas);atlas[0]=255;
    one[0]=base;one[0].image_mode=0;one[0].gradient_x=0;one[0].gradient_y=0;one[0].stop0=0;one[0].stop1=0;gpu::validate_scene(one[..],atlas)!!;
    one[0]=base;one[0].image_mode=0;check(@fault_is(gpu::validate_scene(one[..],atlas),gpu::INVALID_SCENE),"Run lanes on text quads reject");
    // Extra pages bound the run by their own size.
    char[] page_pixels=mem::new_array(char,16*32*4);defer mem::free(page_pixels);
    image::Page[1] pages={{16,32,page_pixels}};
    one[0]=base;one[0].image_page=1;gpu::validate_scene(one[..],{},{},pages[..])!!;
    one[0]=base;one[0].image_page=1;one[0].stop0=7;check(@fault_is(gpu::validate_scene(one[..],{},{},pages[..]),gpu::INVALID_SCENE),"Run past its extra page rejects");
    // Clipped sprite keeps the untrimmed run; scale/opacity leave it intact.
    ui::Scene* scene=mem::new(ui::Scene);defer {scene.images.close()!!;mem::free(scene);}
    scene.images.reset()!!;
    image::Registry registry;registry.init()!!;defer registry.close()!!;
    char[64] bytes;
    image::Owner owner=image::rgba(&registry,4,4,bytes[..])!!;
    image::Run run=scene.images.prepare(owner)!!;owner.release()!!;
    scene.@clip({3,0,10,16}){scene.@opacity(0.5f){scene.sprite_run(run,{0,0,16,16})!!;}!!;}!!;
    scene.scale_output(2)!!;
    gpu::Quad q=scene.paint()[0];
    check(q.gradient_x==(float)run.x && q.gradient_y==(float)run.y && q.stop0==4 && q.stop1==4 && q.uw<4 && q.u>q.gradient_x,"Clipped sprite carries untrimmed run");
    gpu::validate_scene(scene.paint(),{},scene.images.data()!!,scene.images.pages()!!)!!;
}
fn void run()
{
    constructors(); packets();
    io::printn("Pattern background checks passed: pinned slash quantization, checker cells, clipped/cornered packets, device-pixel lengths, admission and image source runs");
}

module subpixel_tree_checks;
import gpui @public,ui::elements @public,ui,text,gpu,image,platform,std::io,libc,frame_text_cache_checks;
import gpui::desktop @public,platform::desktop @public,ui::windows @public,desktop_checks;
import ui::style,ui::typography;
import ui::window_frame;
alias el=module ui::elements;
fn void check(bool value,String message)
{if(!value){io::eprintfn("SUBPIXEL TREE FAILED: %s",message);libc::exit(1);}}
fn uint modes(el::Tree* tree,uint mode)
{uint count;foreach(q:tree.quads()!!)if(q.image_mode==mode && q.uw>1)count++;return count;}
fn void? draw(el::Tree* tree,el::Element label,bool commit=true)
{
    tree.@frame({0,0,180,160},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!,label)!;
        frame.layout()!;frame.prepaint()!;frame.paint()!;
        if(commit)frame.commit()!;
    }!;
}
fn void cached_replay() @noinline
{
    frame_text_cache_checks::Fixture* f=mem::new(frame_text_cache_checks::Fixture);f.init();
    ui::GlyphRenderContext context={true,true,ui::GlyphTextRenderingMode.PLATFORM_DEFAULT,true,true};
    text::SubpixelSettings settings=text::subpixel_settings();
    f.trees[0].set_glyph_render_context(context,settings)!!;frame_text_cache_checks::draw(f)!!;
    check(f.cached[0].info()!!.valid && f.cached[1].info()!!.valid && modes(&f.trees[0],7)>0,"Nested cache captures RGB physical glyphs");
    gpu::Quad first;foreach(q:f.trees[0].quads()!!)if(q.image_mode==7){first=q;break;}
    uint width=(uint)first.uw;uint height=(uint)first.vh;uint ink;
    char[] rgba=mem::new_array(char,(sz)(width*height*4));defer mem::free(rgba);
    for(uint y=0;y<height;y++)for(uint x=0;x<width;x++)for(uint c=0;c<4;c++)
    {
        char channel=f.trees[0].image_pixels()!![(((uint)first.v+y)*image::WIDTH+(uint)first.u+x)*4+c];
        rgba[(y*width+x)*4+c]=channel;if(c<3 && channel)ink++;
    }
    check(ink>0,"Captured RGB glyph atlas contains actual coverage samples");
    uint uses=f.trees[0].state.window_text.cache.state.previous.used;
    frame_text_cache_checks::draw(f)!!;
    check(f.renders[0]==1 && f.renders[1]==1 && f.cached[0].info()!!.hits==1 && modes(&f.trees[0],7)>0,"RGB nested cache hit skips render callbacks");
    gpu::Quad replay;foreach(q:f.trees[0].quads()!!)if(q.image_mode==7){replay=q;break;}
    for(uint y=0;y<height;y++)for(uint x=0;x<width;x++)for(uint c=0;c<4;c++)
    {check(rgba[(y*width+x)*4+c]==f.trees[0].image_pixels()!![(((uint)replay.v+y)*image::WIDTH+(uint)replay.u+x)*4+c],"Replay imports every RGBA glyph byte with rebased mode7 UVs");}
    check(replay.color1_a==settings.gamma_ratios[3] && f.trees[0].state.window_text.cache.state.previous.used==uses,"Replay preserves gamma coefficients and frame-use journal");
    ulong frame=f.trees[0].state.window_text.cache.frame;
    frame_text_cache_checks::draw(f,0,1)!!;
    check(f.trees[0].state.window_text.cache.frame==frame && modes(&f.trees[0],7)>0,"Aborted RGB replay preserves committed scene and frame journal");
    settings.bgr=true;f.trees[0].set_glyph_render_context(context,settings)!!;frame_text_cache_checks::draw(f)!!;
    check(f.renders[0]==2 && f.renders[1]==2,"Settings change invalidates both nested snapshots before packet restore");
    context.opaque=false;f.trees[0].set_glyph_render_context(context,settings)!!;frame_text_cache_checks::draw(f)!!;
    check(f.renders[0]==3 && !modes(&f.trees[0],7),"Opacity capability change invalidates retained RGB packets");
    check(modes(&f.trees[0],8)>0,"Transparent context retains corrected A8 glyphs");
    uint renders=f.renders[0]; settings.grayscale_contrast=0.625f;
    f.trees[0].set_glyph_render_context(context,settings)!!;frame_text_cache_checks::draw(f)!!;
    check(f.renders[0]==renders+1,"Grayscale contrast alone invalidates cached packets");
    frame_text_cache_checks::draw(f)!!;
    check(f.renders[0]==renders+1 && modes(&f.trees[0],8)>0,"Corrected A8 cache hit restores glyph packets");
    foreach(q:f.trees[0].quads()!!)if(q.image_mode==8)check(q.gradient_x==0.625f && q.color1_a==settings.gamma_ratios[3],"A8 cache replay preserves independent contrast and gamma ratios");
    f.close();mem::free(f);
}
platform::desktop::TextRenderingCapabilities host_capabilities={true,true};uint capability_queries;
bool recover_next_draw;
fn platform::desktop::TextRenderingCapabilities? capabilities(void* user,void* target)
{capability_queries++;return host_capabilities;}
fn bool? recovering_draw(void* user,void* target,gpu::Quad[] quads,char[] text_pixels,char[] image_pixels)
{
    if(recover_next_draw){recover_next_draw=false;host_capabilities={false,true};return false;}
    return desktop_checks::draw(user,target,quads,text_pixels,image_pixels);
}
fn void? recovery_frame(ui::window_frame::View{uint*} capture,ui::windows::Context window,gpui::FrameTick tick)
{(*capture.read()!)++;}
fn void host_policy() @noinline
{
    frame_text_cache_checks::Fixture* f=mem::new(frame_text_cache_checks::Fixture);f.init();
    gpui::desktop::Host host;desktop_checks::Trace* driver=mem::new(desktop_checks::Trace);driver.host=&host;
    host_capabilities={true,true};recover_next_draw=false;
    platform::desktop::Driver ops=desktop_checks::ops(driver);ops.draw=&recovering_draw;
    gpui::desktop::init_driver(&host,&f.app,ops,{.text_rendering=&capabilities})!!;
    host.state.text_settings_sampled=true;host.state.text_settings_available=true;host.state.text_settings=text::subpixel_settings();
    ui::views::AnyView root=f.source[1].clone()!!;
    ui::windows::AnyWindowHandle window=host.open(&root,"Subpixel policy fake",160,100)!!;
    (void)host.draw()!!;
    el::Tree* tree=&ui::windows::access(window)!!.tree;
    check(tree.state.glyph_context_enabled && tree.state.glyph_context.supported && tree.state.glyph_context.opaque,"Host automatically installs typed renderer capability before built-in paint");
    uint frame_calls;ui::windows::NextFrameHandle frame=ui::window_frame::schedule{uint*}(window.frame_scheduler()!!,&frame_calls,&recovery_frame,0)!!;
    window.refresh()!!;(void)f.app.flush()!!;recover_next_draw=true;
    uint presents=driver.terminals[0].draws;ulong interrupted_epoch=tree.state.committed_epoch;
    check(host.draw()!!==0&&ui::windows::access(window)!!.desktop.needs_present&&frame_calls==1&&tree.state.glyph_context.supported,
        "Recovery-declined presentation retains scene demand after accepting Window callback once");
    interrupted_epoch=tree.state.committed_epoch;
    check(host.draw()!!==1&&driver.terminals[0].draws==presents+1&&tree.state.committed_epoch>interrupted_epoch&&
        !tree.state.glyph_context.supported&&!modes(tree,7)&&frame_calls==1,
        "Next Host draw samples replacement capability and rebuilds grayscale before presenting without callback replay");
    frame.dispose();host_capabilities={true,true};(void)host.draw()!!;
    uint queries=capability_queries;ulong epoch=tree.state.committed_epoch;
    host_capabilities.opaque=false;(void)host.draw()!!;
    check(capability_queries>queries && tree.state.committed_epoch>epoch && !modes(tree,7),"Clean Host target rebuilds when opacity policy changes");
    epoch=tree.state.committed_epoch;host_capabilities={false,true};(void)host.draw()!!;
    check(tree.state.committed_epoch>epoch && !tree.state.glyph_context.supported && !modes(tree,7),"Device capability change rebuilds and selects grayscale");
    epoch=tree.state.committed_epoch;(void)host.draw()!!;
    check(tree.state.committed_epoch==epoch,"Unchanged capabilities keep clean Host idle");
    host.close()!!;check(driver.closed==driver.opened,"Typed text policy retains exact fake target cleanup");mem::free(driver);
    f.close();mem::free(f);
}
fn void scaled_alignment(el::Tree* tree,el::Element label,text::Font font,text::SubpixelSettings settings) @noinline
{
    label=label.height(el::px(40)).inset(5).text_align(el::TextAlign.END);
    tree.state.device_scale=1.5f;draw(tree,label)!!;
    el::NodeData* node=&tree.state.nodes[1];
    float x=el::content_bounds(node).x+el::content_bounds(node).width-node.text_run.width;
    float y=node.bounds.y+(node.bounds.height-node.text_run.height)/2;
    text::WindowTextSystem service;service.init(tree.state.text_parent)!!;
    text::TextRun[1] styles={{.length=1,.font=font,.color=ui::rgb(0xffffff)}};
    text::StyledTextLine line=service.shape_line("m",20,styles[..])!!;
    ui::Scene* reference=mem::new(ui::Scene);reference.reset_text()!!;reference.logical_scale=1.5f;
    ui::StyledGlyphInstance[8] instances;ui::StyledGlyphOp[16] operations;
    ui::StyledGlyphLineInfo info=reference.prepare_styled_line_glyphs_for_renderer(tree.state.glyph_context,line,instances[..],operations[..],x,y,node.text_run.height,1.5f)!!;
    reference.styled_glyph_line(instances[:info.instances],operations[:info.operations],1,settings)!!;
    gpu::Quad[] actual=tree.quads()!!;
    check(actual.len==reference.count && actual.len>0,"Aligned scaled Tree emits exact physical glyph packet count");
    foreach(i,q:actual)
    {
        gpu::Quad expected=reference.quads[i];
        check(q.x==expected.x && q.y==expected.y && q.width==expected.width && q.height==expected.height && q.image_mode==expected.image_mode && tree.state.scene.device_quads[i],"Right alignment, line centering and1.5x density cross device boundary exactly once");
    }
    mem::free(reference);line.dispose();service.close()!!;tree.state.device_scale=1;
}
fn void run() @noinline
{
    gpui::App app;app.init()!!;text::TextSystem system;system.init()!!;app.bind_text_system(&system)!!;
    el::Tree tree;tree.init(&app)!!;
    text::Font font=text::font(platform::capabilities().shaped_text ? "Segoe UI":"GPUI-C3-MetricsProbe")!!;
    el::Element label=el::box((el::Key)2,40).width(el::px(120)).shaped_label("m",20,ui::rgb(0xffffff)).font(font);
    ui::GlyphRenderContext context={true,true,ui::GlyphTextRenderingMode.PLATFORM_DEFAULT,true,true};
    text::SubpixelSettings settings=text::subpixel_settings();
    tree.set_glyph_render_context(context,settings)!!;draw(&tree,label)!!;
    check(modes(&tree,7)>0,"Default bound built-in label emits physical RGB glyphs");
    uint fills=tree.state.scene.atlas.glyphs.count;
    ulong frame=tree.state.window_text.cache.frame;ulong committed=tree.state.committed_epoch;
    draw(&tree,label,false)!!;
    check(tree.state.committed_epoch==committed && tree.state.window_text.cache.frame==frame && modes(&tree,7)>0,"Abort retains committed RGB scene and text-cache frame");
    check(tree.state.scene.atlas.glyphs.count==fills,"Abort leaves committed glyph shelf authority unchanged");
    context.supported=false;tree.set_glyph_render_context(context,settings)!!;draw(&tree,label)!!;
    check(!modes(&tree,7) && modes(&tree,8)>0,"Unsupported device selects corrected grayscale glyph raster");
    context.supported=true;context.system_recommended=false;tree.set_glyph_render_context(context,settings)!!;draw(&tree,label)!!;
    check(!modes(&tree,7),"Platform default honors system grayscale");
    draw(&tree,label.text_rendering(ui::GlyphTextRenderingMode.SUBPIXEL))!!;
    check(modes(&tree,7)>0,"Explicit element subpixel overrides system preference");
    context.mode=ui::GlyphTextRenderingMode.SUBPIXEL;tree.set_glyph_render_context(context,settings)!!;draw(&tree,label)!!;
    check(modes(&tree,7)>0,"Unconfigured element preserves explicit Tree context subpixel mode");
    draw(&tree,label.text_rendering(ui::GlyphTextRenderingMode.PLATFORM_DEFAULT))!!;
    check(!modes(&tree,7),"Explicit element platform-default resets Tree subpixel to system grayscale");
    context.mode=ui::GlyphTextRenderingMode.GRAYSCALE;context.system_recommended=true;tree.set_glyph_render_context(context,settings)!!;draw(&tree,label)!!;
    check(!modes(&tree,7),"Unconfigured element preserves explicit Tree context grayscale mode");
    context.mode=ui::GlyphTextRenderingMode.PLATFORM_DEFAULT;
    context.opaque=false;tree.set_glyph_render_context(context,settings)!!;
    draw(&tree,label.text_rendering(ui::GlyphTextRenderingMode.SUBPIXEL))!!;
    check(!modes(&tree,7),"Explicit element mode still requires opaque target");
    context.opaque=true;context.settings_available=false;tree.set_glyph_render_context(context,settings)!!;draw(&tree,label)!!;
    check(!modes(&tree,7) && !modes(&tree,8) && modes(&tree,0)>0,"Settings failure falls back to raw grayscale coverage");
    context.settings_available=true;context.system_recommended=true;tree.set_glyph_render_context(context,settings)!!;
    ui::style::Refinement rendering=ui::style::refinement().with_text_rendering(ui::GlyphTextRenderingMode.GRAYSCALE);
    draw(&tree,label.refine(rendering)!!)!!;check(!modes(&tree,7),"Style refinement forwards explicit grayscale to built-in paint");
    ui::typography::TextStyle typography=ui::typography::text_refinement().font(font).text_size(ui::typography::pixels(20)).whitespace_nowrap().text_rendering(ui::GlyphTextRenderingMode.GRAYSCALE).resolve()!!;
    draw(&tree,label.typography(&typography)!!)!!;check(!modes(&tree,7),"Typography refinement forwards rendering mode to built-in paint");
    tree.@frame({0,0,180,160},el::box((el::Key)1,0).column(0,0).text_rendering(ui::GlyphTextRenderingMode.GRAYSCALE);el::Frame scope)
    {
        (void)scope.add(scope.root()!!,label)!!;scope.finish()!!;
    }!!;
    check(!modes(&tree,7),"Ancestor rendering style is inherited by built-in labels");
    tree.@frame({0,0,180,160},el::box((el::Key)1,0).column(0,0).text_rendering(ui::GlyphTextRenderingMode.GRAYSCALE);el::Frame scope)
    {
        (void)scope.add(scope.root()!!,label.text_rendering(ui::GlyphTextRenderingMode.PLATFORM_DEFAULT))!!;scope.finish()!!;
    }!!;
    check(modes(&tree,7)>0,"Explicit child platform-default resets inherited grayscale to system policy");
    draw(&tree,label.opacity(0.5f))!!;
    foreach(q:tree.quads()!!)if(q.image_mode==7)check(q.a==0.5f && q.color1_a==settings.gamma_ratios[3],"Element opacity fades RGB text ink while preserving gamma coefficients");
    context.mode=ui::GlyphTextRenderingMode.GRAYSCALE;tree.set_glyph_render_context(context,settings)!!;
    draw(&tree,label.opacity(0.5f))!!;
    check(modes(&tree,8)>0,"Explicit grayscale Tree emits corrected glyphs under element opacity");
    foreach(q:tree.quads()!!)if(q.image_mode==8)check(q.a==0.5f && q.color1_a==settings.gamma_ratios[3],"Scoped element opacity changes A8 ink alpha without scaling gamma payload");
    context.mode=ui::GlyphTextRenderingMode.PLATFORM_DEFAULT;tree.set_glyph_render_context(context,settings)!!;
    scaled_alignment(&tree,label,font,settings);
    if(platform::capabilities().shaped_text)
    {
        el::Element paragraph=label.shaped_label("ABC DEF\nGHI",20,ui::rgb(0xffffff)).width(el::px(45)).height(el::px(120)).text_wrap().line_clamp(3);
        draw(&tree,paragraph)!!;check(modes(&tree,7)>=6,"Wrapped hard-line physical-row clamp emits RGB glyphs");
        draw(&tree,label.shaped_label("\u05d0\u05d1\u05d2 \u05d3\u05d4\u05d5",20,ui::rgb(0xffffff)).width(el::px(35)).height(el::px(120)).text_wrap())!!;
        check(modes(&tree,7)>=6,"Wrapped RTL glyphs retain their physical row placement");
        text::TextRun[1] styles={{.length=3,.font=font,.color=ui::rgb(0xffffff),.has_background=true,.background=ui::rgb(0x224466),.underline=text::decoration()!!}};
        draw(&tree,label.styled_label("ABC",20,styles[..]))!!;check(modes(&tree,7)>=3,"Rich built-in keeps glyphs with backgrounds/decorations");
        draw(&tree,label.text_field((ui::Action)1,"ABC",20,{},ui::rgb(0xffffff)))!!;check(modes(&tree,7)>=3,"Editable built-in uses RGB physical glyphs under its clip");
        draw(&tree,label.shaped_label("ABCDEFG",20,ui::rgb(0xffffff)).width(el::px(35)).text_overflow(text::text_overflow()!!))!!;
        check(modes(&tree,7)>0,"Truncation selected text paints through RGB glyph path");
    }
    tree.close()!!;app.unbind_text_system()!!;app.close()!!;system.close()!!;
    cached_replay();
    host_policy();
    io::printn("Subpixel Tree context, built-in paint, fallback, row clamp and abort checks passed");
}

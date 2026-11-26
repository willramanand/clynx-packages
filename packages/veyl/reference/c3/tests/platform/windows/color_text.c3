module native_color_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public, font_fixture, render::color, ui, ui::elements @public, ui::dynamic @public, gpui, ownership, std::io, std::math, libc;
alias dw=module platform::windows::dwrite;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("COLOR TEXT V153 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn char sample(text::Atlas* atlas,text::Run run,int x,int y)
{
    int px=x+(int)run.offset_x; int py=y+(int)run.offset_y;
    if (px<0 || py<0 || (uint)px>=run.pixel_width || (uint)py>=run.pixel_height) return 0;
    return atlas.pixels[(run.y+(uint)py)*text::WIDTH+run.x+(uint)px];
}
struct ComponentReference { dw::GlyphRun run; float x,y; uint calls; }
fn int component_reference(dw::Callback* callback,void* context,float x,float y,uint measuring,dw::GlyphRun* ignored,void* description,dw::Object* effect)
{
    ComponentReference* reference=context;
    reference.x=x; reference.y=y; reference.calls++;
    return dw::draw_fault(callback,dw::analyse_glyphs(callback,x,y,measuring,&reference.run));
}
fn void atlas_colors() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::COLOR[..])!!;
    text::Font font=file.select("GPUI-C3-ColorFont")!!;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::Atlas* atlas=&scene.atlas;
    color::Linear brush={0.03f,0.07f,0.4f,0.6f};
    text::TextRun[1] styles={{.length=5,.font=font,.color=brush,.has_background=true,.background={0.04f,0.02f,0.1f,0.3f},.underline=text::decoration()!!}};
    text::LineOptions options=text::line_options(20.5f)!!;
    text::ParagraphPlan measured=atlas.measure_colored("AB\nAB",20,19,styles[..],options,true,text::TextAlignment.END)!!;
    check(measured.count==2 && measured.height==41 && !atlas.colors.count && atlas.x==1 && !atlas.string_count,"Actual colored measurement retains rows and publishes no pixels/cache");
    text::ColorRun run=atlas.prepare_colored("AB\nAB",20,19,styles[..],options,true,text::TextAlignment.END)!!;
    text::ColorText snapshot=atlas.color_snapshot(run)!!;
    check(snapshot.count==6 && snapshot.rectangle_count==4 && run.width==18 && run.height==41 && atlas.color_plan(run)!!.physical_count==2,"Native colored LF rows retain six ordered layers, style paint and exact logical height");
    text::backend::Layout reference; defer reference.close();
    check(reference.open_font("AB",20,font) && reference.configure("AB",options),"Independent native reference opens at fractional line height");
    dw::Layout* native=reference.state; dw::Object* face;
    check(native.face(&face),"Independent color component face resolves");
    char[96*80] expected;
    foreach (i,layer : snapshot.layers[:snapshot.count])
    {
        expected={}; ushort glyph=(ushort)(8+i%3); float advance=18;
        dw::GlyphRun direct={face,20,1,&glyph,&advance,null,0,0};
        ComponentReference authored={.run=direct};
        dw::CallbackTable table=dw::callback_table; table.glyphs=&component_reference;
        dw::Callback callback={.table=&table,.factory=native.factory,.bitmap=&expected[0],.width=96,.height=80,.refs=1,.active=true};
        int drawn=((dw::Draw)native.layout.table[slots::IDWRITETEXTLAYOUT_DRAW])(native.layout,&authored,&callback,11,10+(float)(i/3)*20.5f);
        callback.active=false;
        check(drawn>=0 && !callback.draw_error && authored.calls==1,"Independent authored component uses actual native global baseline placement");
        if (!i) io::printfn("Native component placement: layout baseline %.3f, actual global baseline %.3f",reference.metrics.baseline,authored.y);
        for (uint y=0;y<80;y++) for (uint x=0;x<96;x++) check(sample(atlas,layer.run,(int)x-10,(int)y-10)==expected[y*96+x],"Cropped ordered atlas planes match every independent component pixel at aligned/fractional global origins");
    }
    dw::release(&face); reference.close();
    check(atlas.prepare_colored("AB\nAB",20,19,styles[..],options,true,text::TextAlignment.END)!!.index==run.index && atlas.colors.count==1,"Native colored exact cache hit reuses layers");
    text::ColorRun other=atlas.prepare_colored("AB\nAB",20,19,styles[..],options,true,text::TextAlignment.END,0,1)!!;
    check(other.index!=run.index && atlas.color_snapshot(other)!!.layers[0].color.a<1,"Native palette participates in immutable color cache identity");
    snapshot.layers[0].color.r=0;
    check(atlas.color_snapshot(run)!!.layers[0].color.r>0,"Explicit color snapshots copy values without mutating cache");
    scene.color_run(run,0,0,0.5f)!!;
    check(scene.count==10 && scene.quads[2].a==0.5f,"Native color masks/backgrounds/decorations compose through existing ordered mask renderer");
    styles[0].length=3;
    text::ColorRun mixed=atlas.prepare_colored("ABB",20,31,styles[..])!!;
    text::ColorText mixed_layers=atlas.color_snapshot(mixed)!!; bool kept=false;
    foreach (layer : mixed_layers.layers[:mixed_layers.count]) if (layer.color.b==brush.b && sample(atlas,layer.run,24,8)>0) kept=true;
    check(mixed.width==30 && kept,"COLR translation preserves ordinary glyphs within the same mixed native run");
    styles[0].length=5;
    file.release()!!;
    check(@fault_is(atlas.prepare_colored("AB\nAB",20,19,styles[..],options,true,text::TextAlignment.END),ownership::STALE_HANDLE),"Native colored cache hit never bypasses fresh source selector admission");
    check(atlas.color_snapshot(run)!!.count==6,"Admitted pixel handle owns no font and stays usable after source file release");
    registry.close()!!;
    atlas.reset()!!;
    check(@fault_is(atlas.color_snapshot(run),text::STALE_COLOR_RUN),"Native color handle expires on atlas epoch reset");
    check(dw::live_objects==baseline,"Native colored atlas leaves no font/layout/enumerator/analysis owners retained");
}
fn void? color_frame(el::Tree* tree,el::Element description,float width,float height,uint rows)
{
    tree.@frame({10,20,width,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=frame.add(frame.root()!,description)!;
        el::Node following=frame.add(frame.root()!,el::box((el::Key)3,5))!;
        frame.layout()!;
        text::ColorRun run=tree.state.nodes[node.index].color_run;
        check(frame.bounds(node)!.height==height && frame.bounds(following)!.y==20+height && tree.state.staging.atlas.color_plan(run)!.count==rows,"Native color measured rows drive final geometry and sibling flow");
        check(tree.state.staging.atlas.colors.count==1 && !tree.state.staging.atlas.count && !tree.state.staging.atlas.paragraph_count && !tree.state.staging.atlas.wrapped_count,"Colored layout probes publish no gray or colored raster caches; final width publishes once");
        frame.prepaint()!; frame.paint()!; frame.commit()!;
    }!;
}
// Own tree and @noinline frame, called from run(): frames() holds hundreds of
// KB of Element temporaries at -O1, which must not sit under the depth walk on
// the 1 MB main stack (this check is about the engine's stack, not the test's).
fn void deep_color_chain(text::Font font) @noinline
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    color::Linear brush={0.03f,0.07f,0.4f,0.6f};
    el::Element mono=el::box((el::Key)2,0).height(el::content()).shaped_label("ABAB",20,brush).font(font).line_height(20).text_wrap().color_glyphs().on_click((ui::Action)1);
    text::TextRun[1] style={{.length=5,.font=font,.color=brush,.has_background=true,.background={0.1f,0.04f,0.02f,0.3f},.underline=text::decoration(1,true)!!}};
    tree.@frame({0,0,19,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node parent=frame.root()!!;
        for (uint level=0;level<el::DEFAULT_DEPTH-2;level++) parent=frame.add(parent,el::box((el::Key)(10+level),0).height(el::content()).column(0,0))!!;
        el::Node leaf=frame.add(parent,mono.styled_label("AB\nAB",20,style[..]).line_height(20.5f).color_glyphs().text_wrap())!!;
        frame.layout()!!;
        check(frame.bounds(leaf)!!.height==41 && tree.state.staging.atlas.color_snapshot(tree.state.nodes[leaf.index].color_run)!!.count==6,"Maximum-depth rich color paragraph keeps normal process stack and fractional height");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.close()!!; app.close()!!;
}
fn void frames(text::Font font) @noinline
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    text::FontRegistry fonts_registry; fonts_registry.init()!!; defer fonts_registry.close()!!;
    text::FontFile wide_file=text::font_bytes(&fonts_registry,font_fixture::WIDE[..])!!; defer wide_file.release()!!;
    text::Font wide=wide_file.select("GPUI-C3-TestFont")!!;
    color::Linear brush={0.03f,0.07f,0.4f,0.6f};
    el::Element mono=el::box((el::Key)2,0).height(el::content()).shaped_label("ABAB",20,brush).font(font).line_height(20).text_wrap().color_glyphs().on_click((ui::Action)1);
    color_frame(&tree,mono,19,40,2)!!;
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    check(tree.hit(11,59)!!.id.equals(id) && tree.quads()!!.len>=6,"Native ordered color layers reach committed paint and hit bounds");
    color_frame(&tree,mono,40,20,1)!!;
    check(tree.find(path[..])!!.equals(id),"Color resize retains identity and original shaping");
    color_frame(&tree,mono.line_clamp(1),19,20,1)!!;
    el::Element overflow=mono.shaped_label("ABABAB",20,brush).text_wrap().color_glyphs().line_clamp(2).text_overflow(text::text_overflow(text::TruncateFrom.END,"A")!!);
    color_frame(&tree,overflow,19,40,2)!!;
    text::FontRun[2] fonts={{2,font},{2,wide}};
    color_frame(&tree,mono.font_runs(fonts[..]),19,60,3)!!;
    dynamic::Registry registry; registry.init(&app)!!;
    char[4] bytes={'A','B','A','B'};
    text::TextRun[1] style={{.length=4,.font=font,.color=brush,.has_background=true,.background={0.1f,0.04f,0.02f,0.3f},.underline=text::decoration(1,true)!!}};
    dynamic::AnyElement erased=registry.element(mono.styled_label((String)bytes[..],20,style[..]).line_height(20).text_wrap().color_glyphs(true,1))!!;
    bytes[0]='B'; style[0].color={0,0,0,0};
    tree.@frame({10,20,19,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=erased.attach(frame,frame.root()!!)!!; frame.layout()!!;
        text::ColorText snapshot=tree.state.staging.atlas.color_snapshot(tree.state.nodes[node.index].color_run)!!;
        check(tree.state.nodes[node.index].style.color_palette==1 && snapshot.count==6 && math::abs(snapshot.layers[0].color.a-192.0f/255)<0.000001f && snapshot.layers[2].color.b==brush.b,"Erased native color options/source/styles retain authored palette and current foreground after mutation");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    registry.close()!!;
    el::ElementId committed=tree.find(path[..])!!; sz quads=tree.quads()!!.len;
    text::ColorRun old={}; old=tree.state.scene.atlas.colors.count ? text::color_handle(&tree.state.scene.atlas,0) : old;
    char[] prior=mem::new_array(char,text::WIDTH*text::HEIGHT); defer mem::free(prior);
    foreach (i,byte : tree.state.scene.atlas.pixels) prior[i]=byte;
    tree.@frame({0,0,19,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,mono)!!;
        char[63] many;
        foreach (i,&byte : many) *byte=i%2 ? '\n' : 'A';
        el::Element excess=mono.shaped_label((String)many[..],20,brush).color_glyphs(); excess.key=(el::Key)4;
        (void)frame.add(frame.root()!!,excess)!!;
        check(@fault_is(frame.layout(),text::TEXT_FULL),"Actual late colored layer capacity aborts the staged Frame");
    }!!;
    check(tree.find(path[..])!!.equals(committed) && tree.quads()!!.len==quads && tree.state.scene.atlas.color_snapshot(old)!!.count==6,"Color Frame failure preserves committed identity/paint and admitted color handle");
    foreach (i,byte : tree.state.scene.atlas.pixels) check(byte==prior[i],"Color Frame failure preserves every committed atlas pixel");
    el::Tree sample_tree; sample_tree.init(&app)!!; sample_tree.state.measurement=true;
    sample_tree.@frame({0,0,19,0},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=frame.add(frame.root()!!,mono)!!; frame.layout()!!;
        check(frame.bounds(node)!!.height==40 && !sample_tree.state.staging.atlas.colors.count && !sample_tree.state.staging.atlas.colors.anchor,"Native colored measurement-only tree publishes no handles/pixels");
    }!!;
    sample_tree.close()!!;
    tree.close()!!; app.close()!!;
}
dw::Object* analysis_factory;
uint analysis_calls;
fn int fail_second_analysis(dw::Object* ignored,dw::GlyphRun* run,float pixels,dw::Matrix* transform,uint rendering,uint measuring,float x,float y,dw::Object** output)
{
    if (++analysis_calls==2) { *output=null; return -2147467259; }
    return ((dw::Analyse)analysis_factory.table[slots::IDWRITEFACTORY_CREATEGLYPHRUNANALYSIS])(analysis_factory,run,pixels,transform,rendering,measuring,x,y,output);
}
fn void gray_failure(text::Font font)
{
    text::backend::Layout layout; defer layout.close();
    text::TextRun[2] styles={{.length=1,.font=font,.color={1,0,0,1}},{.length=1,.font=font,.color={0,1,0,1}}};
    check(layout.open_styled("AB",20,text::text_runs("AB",styles[..])!!),"Actual two-effect layout opens for native callback failure");
    dw::Layout* native=layout.state;
    dw::Object* original=native.factory;
    void*[slots::IDWRITEFACTORY_CREATEGLYPHRUNANALYSIS+1] table;
    table[slots::IDWRITEFACTORY_CREATEGLYPHRUNANALYSIS]=(void*)&fail_second_analysis;
    dw::Object shim={&table[0]}; native.factory=&shim; analysis_factory=original;
    defer { native.factory=original; analysis_factory=null; }
    char[64*32] bitmap; analysis_calls=0;
    check(!layout.raster(bitmap[..],64,32,10,8) && analysis_calls==2,"Actual Draw whole raster reports late callback analysis failure even when its outer HRESULT succeeds");
    uint prefix=0; foreach (byte : bitmap) prefix+=byte;
    check(prefix>0,"First private glyph mask existed before the later native callback failed");
    char[2] included={1,1}; analysis_calls=0;
    check(!native.raster_row(bitmap[..],64,32,10,8,included[..]) && analysis_calls==2,"Actual row raster also rejects latched callback failure");
    dw::Rect bounds={77,77,77,77}; analysis_calls=0;
    check(!native.row_bounds(10,8,included[..],&bounds) && analysis_calls==2 && bounds.left==77 && bounds.right==77,"Actual row bounds failure preserves caller output despite prior partial ink");
}
fn void run()
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::COLOR[..])!!;
    text::Font font=file.select("GPUI-C3-ColorFont")!!;
    text::backend::Layout layout; defer layout.close();
    color::Linear brush={0.03f,0.07f,0.4f,0.6f};
    text::TextRun[1] entries={{.length=2,.font=font,.color=brush}};
    check(layout.open_styled("AB",20,text::text_runs("AB",entries[..])!!) && layout.configure("AB",text::line_options(20)!!),"Original COLR/CPAL font loads and shapes through production styled layout");
    text::ShapedLine* shape=mem::new(text::ShapedLine); defer mem::free(shape);
    *shape=text::shape_snapshot(&layout,"AB")!!;
    check(shape.count==1 && shape.width==18,"Color font retains original AB ligature and advance");
    text::backend::ColorLayerInfo[text::COLOR_LAYER_LIMIT] layers; uint count=777;
    color::Linear[1] colors={brush};
    check(layout.color_layers(0,0,"AB",shape.clusters[:shape.count],shape.visual[:shape.count],0,shape.count,colors[..],0,layers[..],&count)==text::backend::ColorResult.OK && count==3,"COLR exposes three ordered visible layers after cluster filtering");
    check(layers[0].palette && layers[1].palette && !layers[2].palette && layers[2].color.a==brush.a && layers[2].color.b==brush.b,"Palette and current-foreground layers preserve distinct color semantics");
    io::printfn("Native COLR palette 0: %.9f %.9f %.9f %.9f; layer 1 alpha %.9f",layers[0].color.r,layers[0].color.g,layers[0].color.b,layers[0].color.a,layers[1].color.a);
    check(math::abs(layers[0].color.r-color::decode_channel(80.0f/255))<0.000001f && math::abs(layers[0].color.b-color::decode_channel(220.0f/255))<0.000001f && math::abs(layers[1].color.a-128.0f/255)<0.000001f,"Native palette sRGB and alpha become linear C3 colors");
    dw::Layout* native=layout.state; dw::Object* face;
    check(native.face(&face),"Independent direct component face resolves");
    char[64*32] actual; char[64*32] expected;
    for (uint i=0;i<count;i++)
    {
        actual={}; expected={};
        check(layout.raster_color(actual[..],64,32,10,8,"AB",shape.clusters[:shape.count],shape.visual[:shape.count],0,shape.count,colors[..],0,layers[i].ordinal),"Selected native color layer raster succeeds");
        ushort glyph=(ushort)(8+i); float advance=18;
        dw::GlyphRun direct={face,20,1,&glyph,&advance,null,0,0};
        dw::Callback callback={.factory=native.factory,.bitmap=&expected[0],.width=64,.height=32};
        check(dw::analyse_glyphs(&callback,10,8+layout.metrics.baseline,0,&direct)>=0,"Independent direct layer-glyph raster succeeds");
        uint coverage=0;
        foreach (j,byte : actual) { coverage+=byte; check(byte==expected[j],"Every ordered color layer mask equals independent original component glyph draw"); }
        check(coverage>0,"Color layer contains actual coverage");
    }
    dw::release(&face);
    text::backend::ColorLayerInfo[1] too_small; too_small[0].bounds.x=77; uint unchanged=991;
    text::backend::ColorResult limited=layout.color_layers(0,0,"AB",shape.clusters[:shape.count],shape.visual[:shape.count],0,shape.count,colors[..],0,too_small[..],&unchanged);
    io::printfn("Native COLR capacity: status %d count %d prior %.1f",(uint)limited,unchanged,too_small[0].bounds.x);
    check(limited==text::backend::ColorResult.FULL && unchanged==991 && too_small[0].bounds.x==77,"Late layer capacity failure leaves caller metadata/count unchanged");
    uint live=dw::live_objects;
    check(layout.color_layers(0,0,"AB",shape.clusters[:shape.count],shape.visual[:shape.count],0,shape.count,colors[..],1,layers[..],&count)==text::backend::ColorResult.OK && count==3 && math::abs(layers[0].color.a-192.0f/255)<0.000001f,"Second authored palette selects distinct native colors");
    check(dw::live_objects==live,"Repeated discovery and partial-capacity work release native enumerators/analyses");
    layout.close(); entries[0].length=1;
    check(layout.open_styled("B",20,text::text_runs("B",entries[..])!!) && layout.configure("B",text::line_options(20)!!),"Ordinary glyph within color family opens");
    *shape=text::shape_snapshot(&layout,"B")!!;
    check(layout.color_layers(0,0,"B",shape.clusters[:shape.count],shape.visual[:shape.count],0,shape.count,colors[..],0,layers[..],&count)==text::backend::ColorResult.OK && count==1 && !layers[0].palette && layers[0].color.a==brush.a,"Non-color glyph preserves current foreground instead of disappearing in color translation");
    layout.close(); gray_failure(font); atlas_colors(); frames(font); deep_color_chain(font); file.release()!!; registry.close()!!;
    check(dw::live_objects==baseline,"Native color factory/enumerator/analysis/font ownership balances");
    io::printn("Native COLR V153 foundation passed: original two palettes, current foreground, complete ligature/component masks, ordinary glyph fallback, atomic discovery capacity and native cleanup");
}

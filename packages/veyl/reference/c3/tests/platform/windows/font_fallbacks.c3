module native_fallback_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public, font_fixture, fallback_checks, ui, ui::elements @public, gpui, ownership, input, render::color, std::math, std::io;
alias dw=module platform::windows::dwrite;
alias checks=module fallback_checks;
alias el=module ui::elements;
dw::Object* original_factory;
uint tail_failures;
fn int create_builder(dw::Object* ignored,dw::Object** output)
{
    return ((dw::CreateObject)original_factory.table[slots::IDWRITEFACTORY2_CREATEFONTFALLBACKBUILDER])(original_factory,output);
}
fn int fail_system_tail(dw::Object* ignored,dw::Object** output)
{ tail_failures++; *output=null; return -2147467259; }
fn void native_failure(text::Font target) @noinline
{
    uint baseline=dw::live_objects;
    dw::Object* factory; defer dw::release(&factory);
    int status=dw::create_factory(0,&dw::factory5_guid,&factory);
    checks::check(dw::acquired(status,factory),"Actual fallback factory opens for late native failure");
    original_factory=factory; tail_failures=0; defer original_factory=null;
    void*[slots::IDWRITEFACTORY2_CREATEFONTFALLBACKBUILDER+1] table;
    table[slots::IDWRITEFACTORY2_CREATEFONTFALLBACKBUILDER]=(void*)&create_builder;
    table[slots::IDWRITEFACTORY2_GETSYSTEMFONTFALLBACK]=(void*)&fail_system_tail;
    dw::Object shim={&table[0]}; dw::NativeFallback failed;
    text::Font[1] families={target};
    checks::check(!failed.build(&shim,families[..]) && tail_failures==1 && !failed.fallback,"Actual coverage/face/builder prefix succeeds before native system-tail failure rejects publication");
    failed.close(); dw::release(&factory);
    checks::check(dw::live_objects==baseline,"Late native fallback failure releases every staged builder/face/collection/pin");
}
fn void coverage_probe(text::FontFile file,text::Font font) @noinline
{
    dw::FontCollection* collection=text::font_resource(file)!!.data.state;
    dw::Object* face; defer dw::release(&face);
    checks::check(dw::family_face(collection.collection,font,&face),"Independent coverage face resolves");
    dw::NativeUnicodeRange[16] ranges; uint count;
    int status=((dw::ReadUnicodeRanges)face.table[slots::IDWRITEFONTFACE1_GETUNICODERANGES])(face,16,&ranges[0],&count);
    checks::check(status>=0 && count<=16,"Independent native coverage query succeeds");
    bool a=false; bool b=false;
    foreach (range : ranges[:count])
    { a=a || (range.first<=65 && range.last>=65); b=b || (range.first<=66 && range.last>=66); }
    checks::check(a && !b,"Native cmap coverage independently confirms that the sparse primary truly lacks B");
}
fn void partial_pins(text::FontRegistry* registry,text::FontFile file,text::Font target) @noinline
{
    uint active=0;
    foreach (lease : registry.leases.leases) if (lease.alive) active++;
    text::FontFile[256] owners;
    uint count=256-active-2;
    for (uint i=0;i<count;i++) owners[i]=file.clone()!!;
    uint baseline=dw::live_objects;
    text::Font[3] repeated={target,target,target};
    checks::check(checks::@fault_is(text::font_fallback_sources(registry,repeated[..]),ownership::CAPACITY) && !registry.fallbacks && dw::live_objects==baseline,"Third source pin failure rolls back earlier pins before native/lazy fallback admission");
    text::FontFile first=file.clone()!!; text::FontFile second=file.clone()!!;
    checks::check(checks::@fault_is(file.clone(),ownership::CAPACITY),"Exactly the original two spare file leases remain after partial fallback failure");
    first.release()!!; second.release()!!;
    foreach (&owner : owners[:count]) owner.release()!!;
}
struct GlyphProbe { uint count,missing; }
fn int observe(dw::Callback* callback,void* context,float x,float y,uint measuring,dw::GlyphRun* run,void* description,dw::Object* effect)
{
    GlyphProbe* probe=context;
    if (!run || !run.indices || run.count>8192) return dw::draw_fault(callback,-2147024809);
    foreach (index : run.indices[:run.count]) { probe.count++; if (!index) probe.missing++; }
    return 0;
}
fn void system_tail(text::Font font) @noinline
{
    text::backend::Layout layout; defer layout.close();
    checks::check(layout.open_font("AB",20,font),"Missing named family leaves a usable native system-tail layout");
    dw::Layout* native=layout.state;
    dw::Object* format; dw::Object* created; dw::Object* extended; dw::Object* copied;
    defer { dw::release(&copied); dw::release(&extended); dw::release(&created); dw::release(&format); }
    int sf=((dw::QueryObject)native.format.table[0])(native.format,&dw::format1_guid,&format);
    checks::check(dw::acquired(sf,format),"Native fallback format probe resolves");
    sf=((dw::CreateObject)format.table[slots::IDWRITETEXTFORMAT1_GETFONTFALLBACK])(format,&created);
    checks::check(dw::acquired(sf,created),"Native format retained a configured fallback object");
    sf=((dw::QueryObject)native.layout.table[0])(native.layout,&dw::layout2_guid,&extended);
    checks::check(dw::acquired(sf,extended),"Native fallback layout probe resolves");
    sf=((dw::CreateObject)extended.table[slots::IDWRITETEXTLAYOUT2_GETFONTFALLBACK])(extended,&copied);
    bool retained=dw::acquired(sf,copied);
    checks::check(retained && native.fallback_pin.registry!=null,"Native created layout retains the configured fallback and explicit C3 pin");
    dw::CallbackTable table=dw::callback_table; table.glyphs=&observe;
    dw::Callback callback={.table=&table,.refs=1,.active=true}; GlyphProbe probe;
    int status=((dw::Draw)native.layout.table[slots::IDWRITETEXTLAYOUT_DRAW])(native.layout,&probe,&callback,0,0);
    callback.active=false;
    checks::check(status>=0 && !callback.draw_error && probe.count==2 && !probe.missing,"Appended system tail resolves missing B to a nonzero glyph after unavailable custom family");
}
fn char sample(text::Atlas* atlas,text::Run run,int x,int y)
{
    int px=x+(int)run.offset_x; int py=y+(int)run.offset_y;
    if (px<0 || py<0 || (uint)px>=run.pixel_width || (uint)py>=run.pixel_height) return 0;
    return atlas.pixels[(run.y+(uint)py)*text::WIDTH+run.x+(uint)px];
}
fn void color_fallback(text::FontRegistry* registry,text::Font primary) @noinline
{
    text::FontFile file=text::font_bytes(registry,font_fixture::COLOR[..])!!; defer file.release()!!;
    text::Font[1] families={file.select("GPUI-C3-ColorFont")!!};
    text::FontFallbacks policy=text::font_fallback_sources(registry,families[..])!!; defer policy.release()!!;
    text::Font selected=primary.with_fallbacks(policy)!!;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    color::Linear brush={0.03f,0.07f,0.4f,0.6f};
    text::TextRun[1] styles={{.length=2,.font=selected,.color=brush}};
    text::ColorRun run=scene.atlas.prepare_colored("AB",20,31,styles[..],text::line_options(20)!!)!!;
    text::ColorText snapshot=scene.atlas.color_snapshot(run)!!;
    checks::check(run.width==30 && snapshot.count==4 && math::abs(snapshot.layers[0].color.r-color::decode_channel(80.0f/255))<0.000001f && snapshot.layers[3].color.a==brush.a,"COLR A from a bundled fallback and ordinary primary B retain original native layer/foreground order");
    text::ColorRun wrapped=scene.atlas.prepare_colored("AB",20,19,styles[..],text::line_options(20)!!,true)!!;
    checks::check(wrapped.height==40 && scene.atlas.color_plan(wrapped)!!.count==2 && scene.atlas.color_snapshot(wrapped)!!.count==4,"Fallback COLR/native primary glyphs preserve their original clusters in moved rows");
    scene.color_run(wrapped,0,0)!!;
    checks::check(scene.count==4,"Fallback color planes reach ordinary scene paint without native owners in pixels");
}
fn void late_frame(text::FontRegistry* registry,text::Font primary,text::Font target,text::Font stable) @noinline
{
    gpui::App app; app.init()!!; defer app.close()!!;
    el::Tree tree; tree.init(&app)!!; defer tree.close()!!;
    el::Element good=el::box((el::Key)2,0).height(el::content()).shaped_label("AB",20,ui::rgb(0xffffff)).font(stable).line_height(20);
    tree.@frame({0,0,40,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    { (void)frame.add(frame.root()!!,good)!!; frame.finish()!!; }!!;
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    sz count=tree.quads()!!.len;
    char[] pixels=mem::new_array(char,text::WIDTH*text::HEIGHT); defer mem::free(pixels);
    foreach (i,byte : tree.state.scene.atlas.pixels) pixels[i]=byte;
    text::Font[1] families={target};
    text::FontFallbacks policy=text::font_fallback_sources(registry,families[..])!!;
    text::Font late=primary.with_fallbacks(policy)!!;
    tree.@frame({0,0,40,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,good)!!;
        el::Element second=good.font(late); second.key=(el::Key)3;
        (void)frame.add(frame.root()!!,second)!!;
        policy.release()!!;
        checks::check(checks::@fault_is(frame.layout(),ownership::STALE_HANDLE) && tree.state.staging.atlas.count==1,"Fallback retirement after capture fails after an earlier staged native mask");
    }!!;
    checks::check(tree.find(path[..])!!.equals(id) && tree.quads()!!.len==count,"Failed fallback Frame preserves committed identity and paint");
    foreach (i,byte : tree.state.scene.atlas.pixels) checks::check(byte==pixels[i],"Failed fallback Frame preserves every committed atlas pixel");
}
fn void hidden_cache(text::FontRegistry* registry,text::Font primary,text::Font target,text::Font stable) @noinline
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::Font[1] families={target};
    text::FontFallbacks policy=text::font_fallback_sources(registry,families[..])!!;
    text::Font hidden=primary.with_fallbacks(policy)!!;
    text::FontRun[2] fonts={{3,stable},{2,hidden}};
    (void)atlas.prepare_paragraph_runs("AB\nAB",20,40,fonts[..],text::line_options(20)!!,false,text::TextAlignment.START,1)!!;
    sz entries=atlas.paragraph_count; uint x=atlas.x;
    policy.release()!!;
    checks::check(checks::@fault_is(atlas.prepare_paragraph_runs("AB\nAB",20,40,fonts[..],text::line_options(20)!!,false,text::TextAlignment.START,1),ownership::STALE_HANDLE) && atlas.paragraph_count==entries && atlas.x==x,"Hidden clamped fallback selector is freshly checked before an exact paragraph cache hit");
}
fn void frames(text::Font font) @noinline
{
    gpui::App app; app.init()!!; defer app.close()!!;
    el::Tree tree; tree.init(&app)!!; defer tree.close()!!;
    color::Linear ink={0.1f,0.4f,0.7f,0.6f};
    text::TextRun[2] styles={{.length=1,.font=font,.color=ink},{.length=1,.font=font,.color={0.5f,0.2f,0.1f,0.8f}}};
    foreach (bool wrapped : {false,true})
    {
        tree.@frame({0,0,19,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {
            el::Element description=el::box((el::Key)2,0).height(el::content()).shaped_label("AB",20,ink).font(font).line_height(20).text_wrap(wrapped);
            if (wrapped) description=description.styled_label("AB",20,styles[..]);
            el::Node node=frame.add(frame.root()!!,description)!!; frame.layout()!!;
            checks::check(math::abs(tree.state.nodes[node.index].text_run.height-(wrapped ? 40 : 20))<0.01f,"Fallback glyphs drive actual responsive row height");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
    tree.@frame({0,0,19,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node parent=frame.root()!!;
        for (uint i=0;i<el::DEFAULT_DEPTH-2;i++) parent=frame.add(parent,el::box((el::Key)(10+i),0).height(el::content()).column(0,0))!!;
        el::Node leaf=frame.add(parent,el::box((el::Key)2,0).height(el::content()).styled_label("AB\nAB",20,{{.length=5,.font=font,.color=ink}}).line_height(20).text_wrap())!!;
        frame.layout()!!;
        checks::check(frame.bounds(leaf)!!.height==80,"Fallback-rich LF rows retain normal-stack maximum-depth layout");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({0,0,40,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,20).text_field((ui::Action)1,"AB",20,{2,2},ink).font(font).line_height(20))!!;
        frame.finish()!!;
    }!!;
    text::Run geometry=tree.state.scene.atlas.measure("AB",20,font,text::line_options(20)!!)!!;
    checks::check(math::abs(geometry.width-30)<0.01f,"Editable display and geometry use the same fallback selector");
}
fn void run() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file_a=text::font_bytes(&registry,font_fixture::ONLY_A[..])!!;
    text::FontFile file_b=text::font_bytes(&registry,font_fixture::ONLY_B[..])!!;
    text::FontFile file_narrow=text::font_bytes(&registry,font_fixture::ONLY_B_NARROW[..])!!;
    text::Font a=file_a.select("GPUI-C3-OnlyA")!!;
    text::Font b=file_b.select("GPUI-C3-OnlyB")!!;
    text::Font narrow=file_narrow.select("GPUI-C3-OnlyB")!!;
    coverage_probe(file_a,a);
    native_failure(b);
    partial_pins(&registry,file_b,b);
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::Atlas* reference=mem::new(text::Atlas); defer mem::free(reference); reference.reset()!!;
    checks::check(scene.atlas.character_metrics((input::Scalar)'B',20,a)!!.missing,"Original primary font deliberately lacks B");
    text::Font[1] families={b};
    text::FontFallbacks policy=text::font_fallback_sources(&registry,families[..])!!;
    text::Font selected=a.with_fallbacks(policy)!!;
    families[0]=a;
    text::Run run=scene.atlas.prepare("AB",20,selected,text::line_options(20)!!)!!;
    io::printfn("Native fallback actual AB %.3f x %.3f; original primary A 12px and bundled B 18px",run.width,run.height);
    system_tail(selected);
    checks::check(math::abs(run.width-30)<0.01f && run.height==20,"Custom collection fallback supplies the missing 18px B after the 12px primary A");
    text::Run ga=reference.prepare("A",20,a,text::line_options(20)!!)!!;
    text::Run gb=reference.prepare("B",20,b,text::line_options(20)!!)!!;
    for (int y=-4;y<28;y++) for (int x=-4;x<40;x++)
    {
        uint left=sample(reference,ga,x,y); uint right=sample(reference,gb,x-12,y);
        checks::check(sample(&scene.atlas,run,x,y)==(char)(right+left*(255-right)/255),"Fallback mask matches every independent primary/target font pixel");
    }
    checks::check(scene.atlas.character_metrics((input::Scalar)'B',20,selected)!!.missing,"Primary character metrics remain explicit rather than silently resolving fallback glyphs");
    text::Font[2] ordered={narrow,b};
    text::FontFallbacks first=text::font_fallback_sources(&registry,ordered[..])!!;
    text::Font other=a.with_fallbacks(first)!!;
    checks::check(math::abs(scene.atlas.measure("AB",20,other)!!.width-24)<0.01f && !text::same_font(selected,other),"Caller order and same-family bundled source identity select distinct fallback advances/cache keys");
    first.release()!!;
    String[1] unavailable={"GPUI-C3-ABSENT-FALLBACK-FAMILY-211"};
    text::FontFallbacks missing=text::font_fallbacks(&registry,unavailable[..])!!;
    checks::check(scene.atlas.measure("AB",20,a.with_fallbacks(missing)!!)!!.width>12,"Unavailable named fallback still permits the appended native system tail");
    system_tail(a.with_fallbacks(missing)!!);
    missing.release()!!;
    color_fallback(&registry,b);
    late_frame(&registry,a,b,selected);
    hidden_cache(&registry,a,b,selected);
    frames(selected);
    text::backend::Layout held; defer held.close();
    checks::check(held.open_font("AB",20,selected),"Native layout explicitly pins its fallback policy");
    text::WeakFontFallbacks weak=policy.downgrade()!!;
    policy.release()!!; file_b.release()!!;
    (void)selected.canonical()!!;
    checks::check(held.configure("AB",text::line_options(20)!!) && math::abs(held.metrics.trailing_width-30)<0.01f,"Held layout keeps policy and bundled target file alive after caller releases both");
    held.close();
    checks::check(checks::@fault_is(selected.canonical(),ownership::STALE_HANDLE) && checks::@fault_is(scene.atlas.prepare("AB",20,selected,text::line_options(20)!!),ownership::STALE_HANDLE),"Retired policy cannot enter an exact admitted pixel cache hit");
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Final layout release retires the fallback policy");
    scene.shaped_run(run,0,0,ui::rgb(0xffffff))!!;
    checks::check(scene.count==1,"Already admitted copied grayscale pixels require no fallback owner");
    file_narrow.release()!!; file_a.release()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Every native fallback builder/system/face/collection/format/layout owner and target pin closes");
    io::printn("Native fallback V155 passed: sparse bundled fonts, exact independent masks, ordered same-family sources, system tail, responsive/deep rich/editor geometry, layout pins and fresh cache admission");
}

module native_overflow_checks;
import text @public, ui, ui::elements @public, ui::dynamic @public, gpui, platform::windows::dwrite @public, font_fixture, truncation_checks, ownership, std::io;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
alias dw=module platform::windows::dwrite;
alias checks=module truncation_checks;
fn String cached(text::Atlas* atlas)
{
    checks::check(atlas.paragraph_count==1,"Exactly one final paragraph cache entry; probes stay pixel-free");
    sz offset=atlas.paragraph_cache[0].offset; sz length=atlas.paragraph_cache[0].length;
    return (String)atlas.strings[offset:length];
}
fn ulong coverage(text::Atlas* atlas,text::Run run)
{
    ulong sum=0;
    for (uint y=0;y<run.pixel_height;y++) for (uint x=0;x<run.pixel_width;x++) sum+=atlas.pixels[(run.y+y)*text::WIDTH+run.x+x];
    return sum;
}
fn void atlas_clamps(text::Font font)
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::LineOptions options=text::line_options(20)!!;
    text::ParagraphRun two=atlas.prepare_paragraph("ABAB\nAB\n",20,19,font,options,true,text::TextAlignment.START,2)!!;
    text::Run one=atlas.prepare("AB",20,font,options)!!;
    checks::check(two.plan.count==2 && two.plan.physical_count==3 && two.plan.clamped && two.run.height==40 && coverage(atlas,two.run)==2*coverage(atlas,one),"Global soft/hard clamp omits later physical lines and preserves original two ligature masks");
    text::ParagraphRun last=atlas.prepare_paragraph("ABAB\nAB\n",20,19,font,options,true,text::TextAlignment.START,1)!!;
    checks::check(last.plan.count==1 && last.plan.clamped && last.plan.rows[0].width==36 && last.run.height==20 && coverage(atlas,last.run)==2*coverage(atlas,one) && atlas.paragraph_count==2,"Clamp key differs and final original-shape row retains overflow instead of dropping glyphs");
    char[65] blanks; foreach (&byte : blanks) *byte='\n';
    text::ParagraphRun blank=atlas.prepare_paragraph((String)blanks[..],20,19,font,options,true,text::TextAlignment.START,2)!!;
    checks::check(blank.plan.count==2 && blank.plan.physical_count==66 && blank.plan.clamped && blank.run.height==40 && !blank.run.pixel_width,"Many trailing blank source lines obey explicit global visible row clamp");
    text::TextRun[2] styles={{.length=2,.font=font,.color=ui::rgb(0xff0000),.underline=text::decoration()!!},{.length=3,.font=font,.color=ui::rgb(0x00ff00)}};
    text::StyledParagraph rich=atlas.prepare_paragraph_styled("A\nB\nA",20,19,styles[..],options,true,text::TextAlignment.START,1)!!;
    checks::check(rich.plan.count==1 && rich.line.count==1 && rich.line.layers[0].color.r==1 && rich.line.rectangle_count==1,"Hidden physical lines add no rich glyph groups or decoration rectangles");
    checks::check(atlas.truncate_paragraph("AB\nAB",20,18,font,text::TruncateFrom.END,"A")!!.value()!!=="AB\nAB","Paragraph honest fit checks each native line, preserving ligatures even if summed lines exceed width");
    checks::check(atlas.truncate_paragraph("ABAB\nAB",20,31,font,text::TruncateFrom.END,"A")!!.value()!!=="AA","Non-fitting paragraph uses source flat truncation after honest physical-line fit guard");
}
fn void? draw(el::Tree* tree,el::Element description,float width,float height,String expected)
{
    tree.@frame({10,20,width,140},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=frame.add(frame.root()!,description)!;
        el::Node following=frame.add(frame.root()!,el::box((el::Key)3,5))!;
        frame.layout()!;
        checks::check(frame.bounds(node)!.height==height && frame.bounds(following)!.y==20+height,"Overflow/clamped measured height drives sibling flow");
        checks::check(cached(&tree.state.staging.atlas)==expected && !tree.state.staging.atlas.count && !tree.state.staging.atlas.wrapped_count,"Final actual-width copied output alone reaches atlas cache");
        frame.prepaint()!; frame.paint()!; frame.commit()!;
    }!;
}
// Own tree and @noinline frame, called from run(): frames() holds hundreds of
// KB of Element temporaries at -O1, which must not sit under the depth walk on
// the 1 MB main stack (this check is about the engine's stack, not the test's).
fn void deep_overflow_chain(text::Font font,text::Font wide) @noinline
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    text::TextOverflow overflow=text::text_overflow(text::TruncateFrom.END,"A")!!;
    el::Element mono=el::box((el::Key)2,0).height(el::content()).shaped_label("ABABAB",20,ui::rgb(0xffffff)).font(font).line_height(20).text_overflow(overflow).on_click((ui::Action)1);
    el::Element paragraph=mono.shaped_label("A\nABAB\nB",20,ui::rgb(0xffffff)).text_wrap().line_clamp(2).text_overflow(overflow);
    text::TextRun[2] styles={{.length=4,.font=font,.color=ui::rgb(0x000000),.underline=text::decoration()!!},{.length=4,.font=wide,.color=ui::rgb(0x00ff00),.has_background=true,.background=ui::rgb(0x0000ff)}};
    tree.@frame({0,0,36,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node parent=frame.root()!!;
        for (uint level=0;level<el::DEFAULT_DEPTH-2;level++) parent=frame.add(parent,el::box((el::Key)(10+level),0).height(el::content()).column(0,0))!!;
        el::Node leaf=frame.add(parent,paragraph.styled_label("A\nABAB\nB",20,styles[..]).text_wrap().line_clamp(2).text_overflow(text::text_overflow(text::TruncateFrom.END,"A")!!))!!;
        frame.layout()!!;
        checks::check(frame.bounds(leaf)!!.height==40 && cached(&tree.state.staging.atlas)=="A\nABA","Default-depth rich overflow/clamp executes with normal process stack");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.close()!!; app.close()!!;
}
fn void frames(text::Font font,text::Font wide)
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    text::TextOverflow overflow=text::text_overflow(text::TruncateFrom.END,"A")!!;
    el::Element mono=el::box((el::Key)2,0).height(el::content()).shaped_label("ABABAB",20,ui::rgb(0xffffff)).font(font).line_height(20).text_overflow(overflow).on_click((ui::Action)1);
    draw(&tree,mono,31,20,"AA")!!;
    draw(&tree,mono.inset(2),35,24,"AA")!!;
    draw(&tree,mono.width(el::px(0)),40,20,"A")!!;
    checks::check(!tree.quads()!!.len,"Known zero content width clips an overwide affix without emitting pixels");
    tree.@frame({10,20,40,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=frame.add(frame.root()!!,mono.width(el::px(0)).text_overflow(text::text_overflow(text::TruncateFrom.END,"")!!))!!;
        frame.layout()!!;
        checks::check(frame.bounds(node)!!.height==20 && !tree.state.staging.atlas.paragraph_count && !tree.state.nodes[node.index].text_run.pixel_width,"Empty truncation output retains original font line box without raster publication");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        checks::check(!tree.quads()!!.len,"Empty custom affix output paints nothing");
    }!!;
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    draw(&tree,mono,60,20,"ABABAB")!!;
    checks::check(tree.find(path[..])!!.equals(id),"Widening uses original captured source and preserves identity instead of poisoning intrinsic text");
    draw(&tree,mono,31,20,"AA")!!;
    draw(&tree,mono.text_overflow(text::text_overflow(text::TruncateFrom.START,"A")!!),31,20,"AB")!!;
    draw(&tree,mono.text_overflow(text::text_overflow(text::TruncateFrom.MIDDLE,"A")!!),48,20,"ABAB")!!;
    draw(&tree,mono.shaped_label("A\nABAB\nB",20,ui::rgb(0xffffff)).line_clamp(2).text_overflow(overflow),31,20,"AA")!!;
    el::Element paragraph=mono.shaped_label("A\nABAB\nB",20,ui::rgb(0xffffff)).text_wrap().line_clamp(2).text_overflow(overflow);
    draw(&tree,paragraph,36,40,"A\nABA")!!;
    draw(&tree,paragraph,60,40,"A\nABABA")!!;
    char[65] blanks; foreach (&byte : blanks) *byte='\n';
    draw(&tree,mono.shaped_label((String)blanks[..],20,ui::rgb(0xffffff)).line_clamp(2),31,40,(String)blanks[..])!!;
    text::FontRun[2] font_spans={{2,font},{4,wide}};
    draw(&tree,mono.font_runs(font_spans[..]),40,20,"ABA")!!;
    text::TextRun[2] styles={{.length=2,.font=font,.color=ui::rgb(0xff0000),.underline=text::decoration()!!},{.length=4,.font=wide,.color=ui::rgb(0x00ff00),.has_background=true,.background=ui::rgb(0x0000ff)}};
    el::Element rich=mono.styled_label("ABABAB",20,styles[..]).text_overflow(overflow).text_align(el::TextAlign.END);
    draw(&tree,rich,40,20,"ABA")!!;
    checks::check(tree.state.scene.atlas.paragraph_cache[0].result.line.count==2 && tree.quads()!!.len>=3,"Responsive rich output retains source glyph styles and decorations with row alignment");
    dynamic::Registry registry; registry.init(&app)!!;
    char[6] source={'A','B','A','B','A','B'};
    dynamic::AnyElement erased=registry.element(rich.styled_label((String)source[..],20,styles[..]).text_overflow(overflow))!!;
    source[0]='B'; styles[0].color=ui::rgb(0x000000); overflow.bytes[0]='B';
    tree.@frame({10,20,40,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=erased.attach(frame,frame.root()!!)!!; frame.layout()!!;
        checks::check(cached(&tree.state.staging.atlas)=="ABA" && tree.state.nodes[node.index].style.overflow.bytes[0]=='A' && tree.state.staging.atlas.paragraph_cache[0].result.line.layers[0].color.r==1,"Erased overflow/source/styles are captured before caller mutation");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    registry.close()!!;
    el::ElementId committed=tree.find(path[..])!!; sz quads=tree.quads()!!.len; sz caches=tree.state.scene.atlas.paragraph_count;
    char[] prior=mem::new_array(char,text::WIDTH*text::HEIGHT); defer mem::free(prior);
    foreach (i,byte : tree.state.scene.atlas.pixels) prior[i]=byte;
    tree.@frame({10,20,31,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,mono)!!;
        el::Element bad=mono.shaped_label("A",128,ui::rgb(0xffffff)).line_height(1024).text_overflow(text::text_overflow(text::TruncateFrom.END,"A")!!).on_click((ui::Action)2).height(el::content()).width(el::px(31)); bad.key=(el::Key)4;
        (void)frame.add(frame.root()!!,bad)!!;
        checks::check(checks::@fault_is(frame.layout(),text::TEXT_FULL),"Later oversized glyph tile aborts after prior overflow preparation");
    }!!;
    checks::check(tree.find(path[..])!!.equals(committed) && tree.quads()!!.len==quads && tree.state.scene.atlas.paragraph_count==caches,"Failed responsive Frame preserves committed identity, paint and cache");
    foreach (i,byte : tree.state.scene.atlas.pixels) checks::check(byte==prior[i],"Failed responsive Frame preserves every committed glyph pixel");
    el::Tree sample; sample.init(&app)!!; sample.state.measurement=true;
    sample.@frame({0,0,36,0},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=frame.add(frame.root()!!,paragraph)!!; frame.layout()!!;
        checks::check(frame.bounds(node)!!.height==40 && !sample.state.staging.atlas.paragraph_count && !sample.state.nodes[node.index].text_run.pixel_width,"Measurement-only responsive output computes bounds without raster publication");
    }!!;
    sample.close()!!;
    tree.close()!!; app.close()!!;
}
fn void run()
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::LIGATURE[..])!!;
    text::FontFile wide_file=text::font_bytes(&registry,font_fixture::WIDE[..])!!;
    text::Font font=file.select("GPUI-C3-LigatureFont")!!; text::Font wide=wide_file.select("GPUI-C3-TestFont")!!;
    atlas_clamps(font); frames(font,wide); deep_overflow_chain(font,wide);
    text::Atlas* stale=mem::new(text::Atlas); defer mem::free(stale); stale.reset()!!;
    text::TextRun[2] hidden={{.length=2,.font=wide,.color=ui::rgb(0xff0000)},{.length=3,.font=font,.color=ui::rgb(0x00ff00)}};
    (void)stale.prepare_paragraph_styled("A\nB\nA",20,30,hidden[..],text::line_options(20)!!,true,text::TextAlignment.START,1)!!;
    file.release()!!;
    checks::check(checks::@fault_is(stale.prepare_paragraph_styled("A\nB\nA",20,30,hidden[..],text::line_options(20)!!,true,text::TextAlignment.START,1),ownership::STALE_HANDLE),"Clamped exact cache hit still validates expired source spans in hidden physical lines");
    wide_file.release()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Native responsive/clamped paragraph owners balance");
    io::printn("Actual DirectWrite overflow V152 passed: source-preserving resize/directions, global clamps, copied mixed/rich/erased styles, pixel-free probes, failed Frame pixels/identity and normal-stack depth");
}

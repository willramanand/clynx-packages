module native_paragraph_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, font_fixture, ui, ui::elements @public, ui::dynamic @public, gpui, std::io, std::math, libc, ownership;
alias dw=module platform::windows::dwrite;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("NATIVE PARAGRAPH V148 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn ulong coverage(text::Atlas* atlas,text::Run run)
{
    ulong sum=0;
    for (uint y=0;y<run.pixel_height;y++) for (uint x=0;x<run.pixel_width;x++) sum+=atlas.pixels[(run.y+y)*text::WIDTH+run.x+x];
    return sum;
}
fn char sample(text::Atlas* atlas,text::Run run,int x,int y)
{
    int px=x+(int)run.offset_x; int py=y+(int)run.offset_y;
    if (px<0 || py<0 || (uint)px>=run.pixel_width || (uint)py>=run.pixel_height) return 0;
    return atlas.pixels[(run.y+(uint)py)*text::WIDTH+run.x+(uint)px];
}
fn void run()
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::LIGATURE[..])!!;
    text::Font font=file.select("GPUI-C3-LigatureFont")!!;
    text::FontFile wide_file=text::font_bytes(&fonts,font_fixture::WIDE[..])!!;
    text::Font wide=wide_file.select("GPUI-C3-TestFont")!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::LineOptions options=text::line_options(20)!!;
    text::ParagraphRun paragraph=atlas.prepare_paragraph("AB\n\nABAB\n",20,19,font,options)!!;
    text::Run original=atlas.prepare("AB",20,font,options)!!;
    io::printfn("Actual LF paragraph: %d physical / %d visual rows, %.3fx%.3f, coverage %d",paragraph.plan.physical_count,paragraph.plan.count,paragraph.run.width,paragraph.run.height,coverage(atlas,paragraph.run));
    check(paragraph.plan.physical_count==4 && paragraph.plan.count==5 && paragraph.run.height==100 && coverage(atlas,paragraph.run)==3*coverage(atlas,original),"Hard/empty/trailing lines and soft rows retain three complete ligatures");
    uint[5] starts={0,3,4,4,9};
    foreach (i,row : paragraph.plan.rows[:paragraph.plan.count]) check(row.start==starts[i] && row.y==20*(float)i,"Global rows retain original UTF8 line starts and vertical positions");
    for (uint row=0;row<5;row++) for (int y=0;y<20;y++) for (int x=-2;x<24;x++)
    {
        char expected=row==1 || row==4 ? 0 : sample(atlas,original,x,y);
        check(sample(atlas,paragraph.run,x,(int)row*20+y)==expected,"Flattened paragraph matches independent whole-ligature masks and blank rows");
    }
    check(atlas.prepare_paragraph("AB\n\nABAB\n",20,19,font,options)!!.run.x==paragraph.run.x && atlas.paragraph_count==1,"Exact paragraph cache hit reuses flattened pixels");
    text::ParagraphRun unwrapped=atlas.prepare_paragraph("AB\n\nABAB\n",20,19,font,options,false,text::TextAlignment.END)!!;
    check(unwrapped.plan.count==4 && unwrapped.run.width==36 && unwrapped.run.height==80 && unwrapped.plan.rows[2].offset==-17,"No-soft-wrap preserves hard lines and negative physical-line alignment");
    text::ParagraphRun blank=atlas.prepare_paragraph("\n\n",20,19,font,options)!!;
    check(blank.plan.count==3 && blank.run.height==60 && !blank.run.pixel_width,"All-blank paragraphs keep line boxes without mask layers");
    text::FontRun[2] font_spans={{2,font},{1,wide}};
    text::ParagraphRun mixed=atlas.prepare_paragraph_runs("A\nB",20,20,font_spans[..],options)!!;
    text::Run first=atlas.prepare("A",20,font,options)!!; text::Run second=atlas.prepare("B",20,wide,options)!!;
    check(mixed.run.width==18 && mixed.run.height==40 && coverage(atlas,mixed.run)==coverage(atlas,first)+coverage(atlas,second),"Font spans crossing LF retain distinct real source fonts in one flattened mask");
    char[63] maximum_blank; foreach (&byte : maximum_blank) *byte='\n';
    text::ParagraphRun maximum=atlas.prepare_paragraph((String)maximum_blank[..],20,20,font,options)!!;
    check(maximum.plan.count==64 && maximum.run.height==1280 && !maximum.run.pixel_width,"Inclusive 64 empty rows need no oversized atlas bitmap");
    atlas.reset()!!;
    text::TextRun[3] styles={{.length=1,.font=font,.color=ui::rgb(0xff0000),.has_background=true,.background=ui::rgb(0x111111)},
                            {.length=1,.font=font,.color=ui::rgb(0x0000ff)},
                            {.length=1,.font=font,.color=ui::rgb(0x00ff00),.underline=text::decoration()!!}};
    text::StyledParagraph rich=atlas.prepare_paragraph_styled("A\nB",20,20,styles[..],options)!!;
    check(rich.plan.count==2 && rich.line.count==2 && rich.line.layers[0].color.r==1 && rich.line.layers[1].color.g==1 && rich.line.rectangle_count==2,"LF-only style consumes its source byte but emits no glyph layer; other styles/paint map correctly");
    check(rich.line.rectangles[0].bounds.y==0 && rich.line.rectangles[1].bounds.y>20,"Rich background/underline geometry reaches its physical line");
    atlas.reset()!!;
    text::LineOptions fractional=text::line_options(25.5f)!!;
    paragraph=atlas.prepare_paragraph("A\nB\nA",20,20,font,fractional)!!;
    check(paragraph.plan.count==3 && paragraph.plan.rows[1].y==25.5f && paragraph.run.height==76.5f,"Fractional physical-line heights retain global row geometry");
    char[64*96] reference;
    text::backend::Layout layout; defer layout.close();
    String[3] letters={"A","B","A"};
    foreach (i,letter : letters)
    {
        check(layout.open_font(letter,20,font) && layout.configure(letter,fractional) && layout.raster(reference[..],64,96,10,10+25.5f*(float)i),"Independent direct native glyph raster at fractional global origin"); layout.close();
    }
    for (uint y=0;y<96;y++) for (uint x=0;x<64;x++) check(sample(atlas,paragraph.run,(int)x-10,(int)y-10)==reference[y*64+x],"Paragraph flattened glyphs preserve exact global native fractional raster phase");
    sz count=atlas.paragraph_count; uint ax=atlas.x; uint ay=atlas.y;
    char[64] excess; foreach (&byte : excess) *byte='\n';
    check(@fault_is(atlas.prepare_paragraph((String)excess[..],20,19,font,options),text::TEXT_FULL) && atlas.paragraph_count==count && atlas.x==ax && atlas.y==ay,"65 physical rows reject before publication");
    char[81] soft_excess; foreach (i,&byte : soft_excess) *byte=i==40 ? '\n' : 'A';
    check(@fault_is(atlas.measure_paragraph((String)soft_excess[..],20,0,font,options),text::TEXT_FULL) && atlas.paragraph_count==count && atlas.x==ax && atlas.y==ay,"Total soft-row budget applies across physical lines, without publishing probe state");
    frames(font);
    file.release()!!; wide_file.release()!!;
    check(@fault_is(atlas.prepare_paragraph("A\nB\nA",20,20,font,fractional),ownership::STALE_HANDLE),"Paragraph cache does not bypass checked source admission");
    fonts.close()!!; check(dw::live_objects==baseline,"Paragraph line/row resources unwind before return");
    io::printn("Actual paragraph V148 atlas passed: LF/soft rows, blank/trailing lines, flattened original masks, global styles, exact fractional phase, cache/capacity/source lifetime");
}
fn void frames(text::Font font)
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId prior;
    foreach (float width : {19.0f,40.0f})
    {
        tree.@frame({10,20,width,140},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {
            el::Node node=frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content()).shaped_label("ABAB\nAB\n",20,ui::rgb(0xffffff)).font(font).line_height(20).text_wrap().on_click((ui::Action)1))!!;
            el::Node following=frame.add(frame.root()!!,el::box((el::Key)3,5))!!;
            frame.layout()!!;
            float expected=width==19 ? 80 : 60;
            io::printfn("Actual paragraph label: width %.3f height %.3f, rows %d",width,frame.bounds(node)!!.height,tree.state.staging.atlas.paragraph_cache[0].result.plan.count);
            check(frame.bounds(node)!!.height==expected && frame.bounds(following)!!.y==20+expected && tree.state.staging.atlas.paragraph_count==1 && !tree.state.staging.atlas.wrapped_count,"Static LF detection drives measured paragraph flow and one final raster cache entry");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
        el::ElementId current=tree.find(path[..])!!;
        if (width==19) { prior=current; }
        else { check(current.equals(prior),"Paragraph resize preserves keyed identity"); }
        check(tree.hit(11,width==19 ? 99 : 79)!!.id.equals(current),"Paragraph blank-line layout participates in committed hit bounds");
    }
    dynamic::Registry registry; registry.init(&app)!!;
    char[3] bytes={'A','\n','B'};
    text::TextRun[1] style={{.length=3,.font=font,.color=ui::rgb(0xff0000),.underline=text::decoration()!!}};
    dynamic::AnyElement erased=registry.element(el::box((el::Key)2,0).height(el::content()).styled_label((String)bytes[..],20,style[..]).text_wrap().line_height(20).text_align(el::TextAlign.END))!!;
    bytes[0]='B'; style[0].color=ui::rgb(0x00ff00);
    tree.@frame({10,20,40,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=erased.attach(frame,frame.root()!!)!!;
        frame.layout()!!;
        check(frame.bounds(node)!!.height==40 && tree.state.nodes[node.index].style.hard_text && tree.state.staging.atlas.paragraph_cache[0].result.line.layers[0].color.r==1,"Erased LF text/styles capture original bytes and values before later attachment");
        check((String)tree.state.text[tree.state.nodes[node.index].text_offset:tree.state.nodes[node.index].text_length]=="A\nB","Erased paragraph copies LF source bytes before caller mutation");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    registry.close()!!;
    el::ElementId committed=tree.find(path[..])!!; sz quads=tree.quads()!!.len;
    tree.@frame({0,0,20,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        char[64] too_many; foreach (&byte : too_many) *byte='\n';
        (void)frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content()).shaped_label((String)too_many[..],20,ui::rgb(0xffffff)).font(font).text_wrap())!!;
        check(@fault_is(frame.layout(),text::TEXT_FULL),"Too many paragraph rows aborts responsive Frame");
    }!!;
    check(tree.find(path[..])!!.equals(committed) && tree.quads()!!.len==quads && tree.state.scene.atlas.paragraph_count==1,"Failed paragraph Frame preserves committed identity/paint/atlas");
    el::Tree sample; sample.init(&app)!!; sample.state.measurement=true;
    sample.@frame({0,0,19,0},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node node=frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content()).shaped_label("ABAB\nAB",20,ui::rgb(0xffffff)).font(font).line_height(20).text_wrap())!!;
        frame.layout()!!;
        check(frame.bounds(node)!!.height==60 && !sample.state.staging.atlas.paragraph_count && !sample.state.nodes[node.index].text_run.pixel_width,"Measurement-only LF samples compute rows with no raster publication");
    }!!;
    sample.close()!!;
    tree.@frame({0,0,40,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node parent=frame.root()!!;
        for (uint level=0;level<el::DEFAULT_DEPTH-2;level++) parent=frame.add(parent,el::box((el::Key)(10+level),0).height(el::content()).column(0,0))!!;
        el::Node leaf=frame.add(parent,el::box((el::Key)99,0).height(el::content()).styled_label("A\nB",20,style[..]).text_wrap().line_height(20).text_align(el::TextAlign.END))!!;
        frame.layout()!!;
        check(frame.bounds(leaf)!!.height==40 && tree.state.staging.atlas.paragraph_count==1,"Maximum descriptor depth rich paragraph executes under normal stack limits");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.close()!!; app.close()!!;
}

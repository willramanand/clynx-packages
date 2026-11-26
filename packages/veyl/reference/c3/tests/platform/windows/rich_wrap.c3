module native_rich_wrap_checks;
import text @public, ui, ui::elements @public, gpui, platform::windows::dwrite @public, font_fixture, std::io, std::math, libc, ownership;
alias dw=module platform::windows::dwrite;
alias el=module ui::elements;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("NATIVE RICH WRAP V147 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn ulong coverage(text::Atlas* atlas,text::Run run)
{
    ulong result=0;
    for (uint y=0;y<run.pixel_height;y++) for (uint x=0;x<run.pixel_width;x++) result+=atlas.pixels[(run.y+y)*text::WIDTH+run.x+x];
    return result;
}
fn text::TextRun[4] styles(text::Font a,text::Font b)
{
    text::TextRun[4] result;
    text::Decoration wave=text::decoration(1,true)!!.tint(ui::rgb(0x0000ff))!!;
    foreach (i,&entry : result) *entry={.length=1,.font=i%2 ? b : a,.color=i%2 ? ui::rgb(0x00ff00) : ui::rgb(0xff0000),
        .has_background=true,.background=i%2 ? ui::rgb(0x222222) : ui::rgb(0x111111),.underline=wave,.strikethrough=text::decoration()!!};
    return result;
}
fn void run()
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile narrow=text::font_bytes(&fonts,font_fixture::NARROW[..])!!;
    text::FontFile wide=text::font_bytes(&fonts,font_fixture::WIDE[..])!!;
    text::FontFile ligatures=text::font_bytes(&fonts,font_fixture::LIGATURE[..])!!;
    text::Font a=narrow.select("GPUI-C3-TestFont")!!; text::Font b=wide.select("GPUI-C3-TestFont")!!;
    text::Font ligature=ligatures.select("GPUI-C3-LigatureFont")!!;
    text::TextRun[4] runs=styles(a,b);
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::WrappedStyledLine wrapped=atlas.prepare_wrapped_styled("ABAB",20,32,runs[..],{},0,text::TextAlignment.END)!!;
    io::printfn("Actual rich rows: rows %d, layers %d, rects %d, height %.7f, first row %.7f",wrapped.plan.count,wrapped.line.count,wrapped.line.rectangle_count,wrapped.line.height,wrapped.plan.rows[0].width);
    check(wrapped.plan.count==2 && wrapped.line.count==4 && wrapped.line.rectangle_count==10 && math::abs(wrapped.line.height-40)<0.0001f,"Actual wrapped spans retain masks and per-row background/wave/strike rectangles");
    uint waves=0; uint backgrounds=0;
    foreach (rect : wrapped.line.rectangles[:wrapped.line.rectangle_count])
    {
        if (rect.wavy)
        {
            check(math::abs(rect.bounds.x-2)<0.0001f && math::abs(rect.bounds.width-30)<0.01 && math::abs(rect.bounds.y-(18.472f+20*(float)waves))<0.01,"Matching wave style joins font/foreground boundaries within each aligned row only"); waves++;
        }
        if (!rect.decoration) backgrounds++;
    }
    check(waves==2 && backgrounds==4,"Different rows never merge into one wave or background");
    ulong total=0;
    foreach (i,layer : wrapped.line.layers[:wrapped.line.count])
    {
        ulong actual=coverage(atlas,layer.run); check(actual>0,"Each selected row/effect has real mask pixels"); total+=actual;
        text::Run reference=atlas.prepare(i%2 ? "B" : "A",20,i%2 ? b : a)!!;
        check(actual==coverage(atlas,reference),"Isolated wrapped effect preserves original single-glyph coverage exactly once");
    }
    check(total>0 && atlas.prepare_wrapped_styled("ABAB",20,32,runs[..],{},0,text::TextAlignment.END)!!.line.layers[0].run.x==wrapped.line.layers[0].run.x && atlas.wrapped_styled_count==1,"Exact rich wrap cache key reuses placement");
    text::WrappedStyledLine center=atlas.prepare_wrapped_styled("ABAB",20,33,runs[..],{},0,text::TextAlignment.CENTER)!!;
    check(math::abs(center.line.rectangles[0].bounds.x-1.5f)<0.0001f && atlas.wrapped_styled_count==2,"Fractional per-row alignment changes geometry and cache identity");
    text::TextRun[4] backgrounds_only;
    foreach (i,&entry : backgrounds_only) *entry={.length=1,.font=ligature,.color=ui::rgb(0xffffff),.has_background=true,.background=i%2 ? ui::rgb(0x00ff00) : ui::rgb(0xff0000)};
    text::WrappedStyledLine shared=atlas.prepare_wrapped_styled("ABAB",20,19,backgrounds_only[..])!!;
    io::printfn("Wrapped background-only ligatures: %d groups, %d rows, %d rects, first background %.3f/%.3f",shared.line.count,shared.plan.count,shared.line.rectangle_count,shared.line.rectangles[0].bounds.x,shared.line.rectangles[0].bounds.width);
    check(shared.line.count==1 && shared.plan.count==2 && shared.line.rectangle_count==2 && coverage(atlas,shared.line.layers[0].run)>0,"Background-only boundaries preserve actual ligatures and ignore style spans applying only to partial glyphs");
    foreach (rect : shared.line.rectangles[:shared.line.rectangle_count]) io::printfn("Ligature background: %.7f,%.7f %.7fx%.7f color %.1f/%.1f",rect.bounds.x,rect.bounds.y,rect.bounds.width,rect.bounds.height,rect.color.r,rect.color.g);
    check(shared.line.rectangles[0].color.r==1 && shared.line.rectangles[1].color.r==1 && shared.line.rectangles[0].bounds.width==18 && shared.line.rectangles[1].bounds.y==20,"Complete AB ligatures retain the background at their first source glyph on each row");
    text::StyledLine unwrapped=atlas.prepare_styled("ABAB",20,backgrounds_only[..])!!;
    check(unwrapped.rectangle_count==2 && unwrapped.rectangles[0].color.r==1 && unwrapped.rectangles[1].color.r==1,"Unwrapped rich paint uses the same leading-glyph background rule");
    text::TextRun[16] maximum;
    foreach (i,&entry : maximum) { *entry=runs[i%4]; entry.length=1; }
    text::WrappedStyledLine full=atlas.prepare_wrapped_styled("ABABABABABABABAB",20,32,maximum[..],text::line_options(20)!!)!!;
    check(full.line.count==16 && full.plan.count==8,"All sixteen native glyph effects execute across eight rows");
    foreach (layer : full.line.layers[:full.line.count]) check(coverage(atlas,layer.run)>0,"Every maximum-capacity effect retains its selected glyph mask");
    text::WrappedStyledLine measured=atlas.measure_wrapped_styled("ABAB",20,32,runs[..])!!;
    check(math::abs(measured.line.height-40)<0.0001f && !measured.line.count && !measured.line.rectangle_count && atlas.wrapped_styled_count==4,"Rich probes publish no masks or paint rectangles");
    sz count=atlas.wrapped_styled_count; uint x=atlas.x; uint y=atlas.y;
    char[50] many; foreach (&byte : many) *byte='A';
    text::TextRun[1] excess={{.length=50,.font=a,.color=ui::rgb(0xffffff),.has_background=true,.background=ui::rgb(0xff0000),.underline=text::decoration()!!,.strikethrough=text::decoration()!!}};
    check(@fault_is(atlas.prepare_wrapped_styled((String)many[..],20,13,excess[..]),text::TEXT_FULL) && atlas.wrapped_styled_count==count && atlas.x==x && atlas.y==y,"Per-row rich rectangle capacity failure leaves atlas/cache placement unchanged");
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    foreach (float width : {32.0f,64.0f})
    {
        tree.@frame({10,20,width,80},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
        {
            el::Element description=el::box((el::Key)2,0).height(el::content()).styled_label("ABAB",20,runs[..]).text_wrap().line_height(20); description.text_alignment=el::TextAlign.END;
            el::Node node=frame.add(frame.root()!!,description)!!; frame.layout()!!;
            io::printfn("Responsive rich: width %.3f height %.7f, wrapped cache %d / styled cache %d",width,frame.bounds(node)!!.height,tree.state.staging.atlas.wrapped_styled_count,tree.state.staging.atlas.styled_count);
            check(frame.bounds(node)!!.height==(width==32 ? 40 : 20) && tree.state.staging.atlas.wrapped_styled_count==1 && !tree.state.staging.atlas.styled_count,"Responsive rich measurements publish only one final wrapped styled cache entry");
            check(math::abs(tree.state.nodes[node.index].styled_line.rectangles[0].bounds.x-(width==32 ? 2 : 4))<0.0001f,"Final content width aligns each rich row without global double shift");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
            check(tree.quads()!!.len>4,"Committed rich wrapped paint includes glyphs/backgrounds/decorations");
        }!!;
    }
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId prior=tree.find(path[..])!!;
    sz prior_quads=tree.quads()!!.len;
    tree.@frame({10,20,13,80},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content()).styled_label((String)many[..],20,excess[..]).text_wrap().line_height(20))!!;
        check(@fault_is(frame.layout(),text::TEXT_FULL),"Late rich geometry-capacity fault aborts responsive Frame");
    }!!;
    check(tree.find(path[..])!!.equals(prior) && tree.quads()!!.len==prior_quads && tree.state.scene.atlas.wrapped_styled_count==1,"Failed rich Frame retains committed identity, paint and atlas cache");
    tree.close()!!; app.close()!!;
    narrow.release()!!; wide.release()!!; ligatures.release()!!;
    check(@fault_is(atlas.prepare_wrapped_styled("ABAB",20,32,runs[..],{},0,text::TextAlignment.END),ownership::STALE_HANDLE),"Rich wrapped cache hits still validate weak font sources");
    fonts.close()!!; check(dw::live_objects==baseline,"All rich wrapped native references unwind");
    io::printn("Actual rich wrap V147 passed: row/effect masks, source background intersections, connected per-row waves, signed/fractional alignment, capacity/cache/source and responsive rich Frame");
}

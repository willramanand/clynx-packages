module native_window_paragraph_checks;
import text @public, fractional_text_checks, platform::windows::dwrite @public, font_fixture, ui, ownership, std::io;
alias checks=module fractional_text_checks;
alias dw=module platform::windows::dwrite;
fn void source_behavior() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::NARROW[..])!!;
    text::Font font=file.select("GPUI-C3-TestFont")!!;
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::TextRun[4] spans={{.length=0},{.length=2,.font=font,.color=ui::rgb(0xff0000)},
        {.length=1,.font=font,.color=ui::rgb(0x00ff00)},{.length=2,.font=font,.color=ui::rgb(0x0000ff)}};
    text::StyledWrappedLines lines=service.shape_text("A\n\nB\n",15.5f,spans[..],{},{},font)!!;
    checks::check(lines.count==4 && !lines.lines[1].length()!! && !lines.lines[3].length()!!,"LF splitting preserves consecutive and trailing empty physical lines");
    text::DecorationRun[1] decoration;
    checks::check(lines.lines[2].copy_decorations(0,decoration[..])!!==1 && decoration[0].color.b==1 && decoration[0].length==1 && !lines.lines[1].decoration_count()!!,"Styles consume LF bytes without painting them or leaking newline styles onto B");
    checks::check(checks::near(lines.lines[0].font_size()!!,15.5f) && checks::near(lines.lines[2].size()!!.width,9.3f),"Retained physical layouts preserve fractional font sizes and source geometry");
    lines.dispose();
    text::TextRun[1] uniform={{.length=12,.font=font,.color=ui::rgb(0xffffff)}};
    text::ParagraphLineOptions options=text::paragraph_lines(text::line_wrap(14)!!,true,2)!!;
    lines=service.shape_text("ABAB\nABAB\nAB",20,uniform[..],options,{},font)!!;
    checks::check(lines.count==3 && lines.lines[0].plan()!!.count==2 && lines.lines[1].plan()!!.count==1 && lines.lines[2].plan()!!.count==1 && lines.lines[1].plan()!!.rows[0].last==4,"Source clamp subtracts global soft boundaries and keeps overflowing remainder on every physical line");
    lines.dispose(); options.line_clamp=0;
    lines=service.shape_text("ABAB\nABAB\nAB",20,uniform[..],options,{},font)!!;
    checks::check(lines.count==3 && lines.lines[0].plan()!!.count==1 && lines.lines[1].plan()!!.count==1 && lines.lines[2].length()!!==2,"Explicit zero clamp suppresses soft breaks and preserves all physical text"); lines.dispose();
    options.has_clamp=false;
    lines=service.shape_text("ABAB\nABAB\nAB",20,uniform[..],options,{},font)!!;
    checks::check(lines.lines[0].plan()!!.count==4 && lines.lines[1].plan()!!.count==4 && lines.lines[2].plan()!!.count==2,"Absent clamp wraps every physical line independently"); lines.dispose();
    text::WindowTextSystem moved=service;
    checks::check(checks::@fault_is(moved.shape_text("",20,{}, {},{},font),text::LINE_CACHE_MOVED),"Multiline entry checks the original service anchor before journal staging");
    uint cached=service.cache.state.current.count;
    checks::check(checks::@fault_is(service.shape_text("A\nB",20,uniform[..]),text::INVALID_TEXT) && service.cache.state.current.count==cached,"Malformed paragraph coverage rejects before cache mutation");
    lines=service.shape_text("",15.5f,{}, {},{},font)!!;
    checks::check(lines.count==1 && lines.lines[0].size()!!.height>0 && !lines.lines[0].length()!!,"Empty input produces one retained empty physical line"); lines.dispose();
    text::TextRun[2] utf8={{.length=3,.font=font,.color=ui::rgb(0xff0000)},{.length=1,.font=font,.color=ui::rgb(0x0000ff)}};
    lines=service.shape_text("é\nB",15.5f,utf8[..],{},{},font)!!;
    char[4] copied;
    checks::check(lines.count==2 && lines.lines[0].copy_text(copied[..])!!==2 && (String)copied[:2]=="é" && lines.lines[1].length()!!==1,"LF style consumption and retained text offsets use original UTF8 byte lengths"); lines.dispose();
    utf8[0].length=1; utf8[1].length=3;
    cached=service.cache.state.current.count;
    checks::check(checks::@fault_is(service.shape_text("é\nB",15.5f,utf8[..]),text::INVALID_TEXT) && service.cache.state.current.count==cached,"Style boundaries inside a UTF8 scalar reject before paragraph cache publication");
    text::FontFile wide=text::font_bytes(&fonts,font_fixture::WIDE[..])!!;
    text::Font wide_font=wide.select("GPUI-C3-TestFont")!!;
    text::TextRun[2] mixed={{.length=2,.font=font,.color=ui::rgb(0xffffff)},{.length=1,.font=wide_font,.color=ui::rgb(0xffffff)}};
    lines=service.shape_text("A\nB",15.5f,mixed[..],{},text::line_options(23.25f)!!,font)!!;
    checks::check(checks::near(lines.lines[0].size()!!.width,9.3f) && checks::near(lines.lines[1].size()!!.width,13.95f) && checks::near(lines.lines[0].size()!!.height,23.25f) && lines.lines[1].decoration_count()!!==1,"LF style slicing resolves distinct bundled font identities and preserves copied line-height geometry"); lines.dispose();
    mixed[0].length=1;
    lines=service.shape_text("AB",15.5f,mixed[..])!!;
    text::Atlas* mixed_atlas=mem::new(text::Atlas); defer mem::free(mixed_atlas); mixed_atlas.reset()!!;
    text::WrappedStyledLine mixed_paint=mixed_atlas.prepare_styled_wrapped_line(lines.lines[0])!!;
    checks::check(checks::near(lines.lines[0].size()!!.width,23.25f) && lines.lines[0].decoration_count()!!==1 && mixed_paint.line.count==2,"Same-physical-line distinct fonts retain separate native masks while matching paint decorations coalesce"); lines.dispose();
    text::Font[1] fallback_fonts={font}; system.set_primary_fallbacks(fallback_fonts[..])!!;
    text::TextRun[1] missing={{.length=3,.font=text::font("GPUI-C3-Missing-Paragraph")!!,.color=ui::rgb(0xffffff)}};
    lines=service.shape_text("A\nB",15.5f,missing[..],{},{},font)!!;
    checks::check(checks::near(lines.lines[1].size()!!.width,9.3f),"Paragraph requested fonts resolve through the configured retained TextSystem fallback engine"); lines.dispose();
    service.close()!!; system.close()!!; wide.release()!!; file.release()!!; fonts.close()!!;
    checks::check(dw::live_objects==baseline,"Paragraph LF/style/clamp/empty owners balance native objects");
}
fn void retained_background_and_paint() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!; text::FontFile file=text::font_bytes(&fonts,font_fixture::LIGATURE[..])!!;
    text::WeakFontFile weak_file=file.downgrade()!!; text::Font font=file.select("GPUI-C3-LigatureFont")!!;
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::TextRun[2] spans={{.length=1,.font=font,.color=ui::rgb(0xffffff),.has_background=true,.background=ui::rgb(0xff0000),.underline=text::decoration()!!},
        {.length=1,.font=font,.color=ui::rgb(0xffffff),.has_background=true,.background=ui::rgb(0x0000ff),.underline=text::decoration(1,true)!!}};
    text::TextRun[2] background_only=spans; background_only[0].underline={}; background_only[1].underline={};
    text::StyledTextLine single=service.shape_line("AB",15.5f,background_only[..])!!;
    text::TextLine single_raw=single.layout()!!;
    text::StyledWrappedLines background=service.shape_text("AB",15.5f,background_only[..])!!;
    text::WrappedLine background_layout=background.lines[0].layout()!!; text::TextLine background_raw=background_layout.unwrapped()!!;
    checks::check(single_raw.shaped_counts()!!.glyphs==1 && background_raw.shaped_counts()!!.glyphs==2 && checks::near(background_raw.measurements()!!.width,18.6f),"Background alone preserves the single-line ligature and splits shape_text native segmentation");
    text::DecorationRun[2] copied_background;
    background_only[0].background=ui::rgb(0x00ff00);
    checks::check(background.lines[0].copy_decorations(0,copied_background[..])!!==2 && copied_background[0].background.r==1 && !copied_background[0].background.g,"Returned background decorations are copied independently of caller mutations");
    background_raw.release()!!; background_layout.release()!!; background.dispose(); single_raw.release()!!; single.release()!!;
    text::StyledWrappedLines lines=service.shape_text("AB",15.5f,spans[..],text::paragraph_lines(text::line_wrap(12)!!)!!)!!;
    text::StyledWrappedLine kept=lines.lines[0].clone()!!;
    text::WeakStyledWrappedLine weak=kept.downgrade()!!;
    text::WrappedLine layout=kept.layout()!!; text::TextLine raw=layout.unwrapped()!!;
    checks::check(raw.shaped_counts()!!.glyphs==2 && checks::near(raw.measurements()!!.width,18.6f) && kept.plan()!!.count==2 && kept.decoration_count()!!==2,"Background-sensitive source segmentation preserves split native glyphs, decorations and wrapping");
    checks::check(checks::near(kept.caret(1,text::CaretAffinity.DOWNSTREAM)!!.y,raw.measurements()!!.height) && kept.selection_regions(0,2)!!.count==2,"Styled wrapped owner forwards original retained multirow geometry");
    text::StyledWrappedLine aliased=lines.lines[0]; lines.dispose();
    checks::check(checks::@fault_is(aliased.plan(),ownership::STALE_HANDLE) && kept.length()!!==2,"Assignment aliases one lease while an explicit styled wrapped clone remains independent");
    spans[0].background=ui::rgb(0x00ff00);
    file.release()!!; service.close()!!; system.clear()!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    uint before=dw::live_objects;
    text::WrappedStyledLine paint=atlas.prepare_styled_wrapped_line(kept)!!;
    checks::check(paint.line.count==2 && paint.line.rectangle_count>=4 && paint.plan.count==2 && dw::live_objects==before,"Retained wrapped styled paint stages original native row masks and decorations after source release/service close/font clear");
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::WrappedStyledLine scene_paint=scene.atlas.prepare_styled_wrapped_line(kept)!!; scene.styled_run(scene_paint.line,5,8)!!;
    checks::check(scene.count>=6 && checks::@fault_is(system.close(),ownership::OWNERS_REMAIN),"Retained wrapped masks/background/solid/wavy decorations reach Scene while independent owners block parent close");
    paint_width_checks(atlas,kept);
    text::StyledWrappedLine upgraded=weak.upgrade()!!; upgraded.release()!!; kept.release()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && raw.measurements()!!.width>0,"Final styled owner release expires its weak token while independently returned layout remains alive");
    raw.release()!!; layout.release()!!;
    checks::check(checks::@fault_is(weak_file.upgrade(),ownership::STALE_HANDLE),"Last retained geometry releases original font source pins");
    system.close()!!; fonts.close()!!;
    checks::check(dw::live_objects==baseline,"Paragraph retained paint/geometry/source ownership balances");
}
fn void rollback() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!; text::FontFile file=text::font_bytes(&fonts,font_fixture::NARROW[..])!!;
    text::Font font=file.select("GPUI-C3-TestFont")!!;
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::TextRun[1] one={{.length=1,.font=font,.color=ui::rgb(0xffffff)}};
    text::StyledWrappedLine[text::LINE_OBJECT_CAPACITY-1] owners;
    foreach (&owner : owners) { text::StyledWrappedLines value=service.shape_text("A",20,one[..])!!; *owner=value.lines[0].take(); value.dispose(); }
    service.finish_frame()!!;
    text::TextRun[1] both={{.length=3,.font=font,.color=ui::rgb(0xffffff)}};
    uint before=dw::live_objects; text::LineOwner old_raw=service.cache.state.previous.lines[0].token; text::WrappedLineOwner old_wrap=service.cache.state.previous.wrapped[0].token;
    checks::check(checks::@fault_is(service.shape_text("A\nB",20,both[..]),ownership::CAPACITY) && !service.cache.state.current.count && !service.cache.state.current.wrapped_count && !service.cache.state.current.used && !service.cache.state.current.wrapped_used && service.cache.state.previous.count==1 && service.cache.state.previous.wrapped_count==1 && dw::live_objects==before,"Late styled-owner capacity failure rolls back previous promotions, native new layouts and every current use list");
    checks::check(old_raw.lease==service.cache.state.previous.lines[0].token.lease && old_raw.generation==service.cache.state.previous.lines[0].token.generation && old_wrap.lease==service.cache.state.previous.wrapped[0].token.lease && old_wrap.generation==service.cache.state.previous.wrapped[0].token.generation && owners[0].length()!!==1,"Journal rollback preserves exact original leases and existing caller owners");
    owners[0].release()!!;
    text::StyledWrappedLines retry=service.shape_text("A\nB",20,both[..])!!;
    checks::check(retry.count==2 && service.cache.state.current.count==1 && service.cache.state.current.wrapped_count==2 && service.cache.state.previous.lines[0].system && !service.cache.state.previous.wrapped[0].system,"Retry atomically promotes the previous wrapped owner and admits the new physical layout");
    retry.dispose(); for (uint i=1;i<owners.len;i++) owners[i].release()!!;
    // A wrapped cache hit promotes no base raw entry. Exercise a raw-only
    // previous-frame promotion separately before another late failure.
    text::TextLine raw_only=service.layout_line("AB",20,(text::TextRun[1]){{.length=2,.font=font,.color=ui::rgb(0xffffff)}}[..])!!; raw_only.release()!!;
    foreach (&owner : owners) { text::StyledWrappedLines value=service.shape_text("A",20,one[..])!!; *owner=value.lines[0].take(); value.dispose(); }
    service.finish_frame()!!; before=dw::live_objects;
    text::TextRun[1] more={{.length=5,.font=font,.color=ui::rgb(0xffffff)}};
    checks::check(checks::@fault_is(service.shape_text("AB\nBB",20,more[..]),ownership::CAPACITY) && !service.cache.state.current.count && !service.cache.state.current.wrapped_count && service.cache.state.previous.count>=2 && dw::live_objects==before,"Late failure restores a borrowed raw-only previous promotion as well as newly staged wrapped owners");
    foreach (&owner : owners) owner.release()!!;
    text::StyledWrappedLines single=service.shape_text("A",20,one[..])!!;
    text::StyledWrappedLine root=single.lines[0].take(); single.dispose();
    text::StyledWrappedLine[] clones=mem::new_array(text::StyledWrappedLine,text::LINE_LEASE_CAPACITY-1); defer mem::free(clones); foreach (&clone : clones) *clone=root.clone()!!;
    uint current=service.cache.state.current.count; before=dw::live_objects;
    checks::check(checks::@fault_is(service.shape_text("B",20,one[..]),ownership::CAPACITY) && service.cache.state.current.count==current && dw::live_objects==before,"Styled lease exhaustion rolls back a newly staged raw/wrapped request");
    foreach (&clone : clones) clone.release()!!; root.release()!!;
    service.close()!!; system.close()!!; file.release()!!; fonts.close()!!;
    checks::check(dw::live_objects==baseline,"Failed journal and successful retry balance every raw/wrapped/styled owner");
}
// GPUI line.rs 466-526 uses paint bounds width for both glyphs and decorations.
fn float mask_left(text::Atlas* atlas,text::Run run)
{
    for (uint x=0;x<run.pixel_width;x++) for (uint y=0;y<run.pixel_height;y++)
    {
        if (atlas.pixels[(run.y+y)*text::WIDTH+run.x+x]) return (float)x/run.pixel_scale()-run.offset_x;
    }
    return -100000;
}
fn void paint_width_checks(text::Atlas* atlas,text::StyledWrappedLine line)
{
    uint native=dw::live_objects; void* identity=text::native_paragraph_paint_identity(line)!!;
    text::WrapPlan original=line.plan()!!;
    text::WrappedLine layout=line.layout()!!; text::TextLine raw=layout.unwrapped()!!;
    text::ShapedCounts counts=raw.shaped_counts()!!;
    text::TextAlignment[3] alignments={text::TextAlignment.START,text::TextAlignment.CENTER,text::TextAlignment.END};
    foreach (i,alignment : alignments)
    {
        atlas.reset()!!; atlas.set_raster_scale(1.5f)!!;
        text::WrappedStyledLine fallback=atlas.prepare_styled_wrapped_line(line,alignment,0.375f)!!;
        text::WrappedStyledLine explicit_wrap=atlas.prepare_styled_wrapped_line(line,alignment,0.375f,text::line_paint_width(12)!!)!!;
        text::WrappedStyledLine paint=atlas.prepare_styled_wrapped_line(line,alignment,0.375f,text::line_paint_width(38.5f)!!)!!;
        float delta=(float)i*13.25f;
        checks::check(fallback.line.layers[0].run.pixel_width==explicit_wrap.line.layers[0].run.pixel_width && checks::near(fallback.line.rectangles[0].bounds.x,explicit_wrap.line.rectangles[0].bounds.x),"Omitted width matches explicit wrap width at fractional density and phase");
        checks::check(paint.plan.count==original.count && paint.plan.clamped==original.clamped && paint.line.width==fallback.line.width && paint.line.height==fallback.line.height && paint.line.count==fallback.line.count && paint.line.rectangle_count==fallback.line.rectangle_count,"Override keeps native layers, wrap plan and retained logical size");
        foreach (j,row : original.rows[:original.count]) checks::check(paint.plan.rows[j].first==row.first && paint.plan.rows[j].last==row.last && paint.plan.rows[j].origin==row.origin && paint.plan.rows[j].width==row.width,"Every retained wrap row remains exact under paint override");
        foreach (j,rectangle : fallback.line.rectangles[:fallback.line.rectangle_count])
        {
            // Wavy endpoints subtract after alignment; allow float cancellation.
            checks::check(checks::near(paint.line.rectangles[j].bounds.x,rectangle.bounds.x+delta) && paint.line.rectangles[j].bounds.y==rectangle.bounds.y && checks::near(paint.line.rectangles[j].bounds.width,rectangle.bounds.width),"START CENTER END override shifts backgrounds and solid/wavy underlines together");
        }
        foreach (j,layer : fallback.line.layers[:fallback.line.count])
        {
            float left=mask_left(atlas,layer.run); float shifted=mask_left(atlas,paint.line.layers[j].run);
            checks::check(left>-99999 && shifted>-99999 && shifted-left>delta-1 && shifted-left<delta+1 && paint.line.layers[j].run.pixel_scale()==1.5f && checks::near(paint.line.layers[j].run.offset_y,layer.run.offset_y),"Native glyph masks follow decoration alignment within one raster pixel at fractional density and phase");
        }
    }
    checks::check(raw.shaped_counts()!!.glyphs==counts.glyphs && dw::live_objects==native && text::native_paragraph_paint_identity(line)!!==identity,"Width painting preserves retained native shape counts and live object identity count");
    raw.release()!!; layout.release()!!;
}
fn void run()
{
    source_behavior(); retained_background_and_paint(); rollback();
    io::printn("Window paragraph native checks passed: LF styles/empty/fractional source geometry, global soft-break clamp, retained styled row paint and exact journal rollback");
}



module text;
fn void*? native_paragraph_paint_identity(StyledWrappedLine line)
{
    StyledWrappedLineData* styled=styled_wrapped_line_resource(line)!;
    WrappedLineData* wrapped=wrapped_line_resource(styled.original)!;
    return line_resource(wrapped.original)!.layout.state;
}

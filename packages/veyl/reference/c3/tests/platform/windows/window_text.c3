module native_window_text_checks;
import text @public, fractional_text_checks, platform::windows::dwrite @public, font_fixture, ui, ownership, input, std::io;
alias checks=module fractional_text_checks;
alias dw=module platform::windows::dwrite;
fn uint glyphs(text::StyledTextLine styled)
{ text::TextLine line=styled.layout()!!; defer line.dispose(); return line.shaped_counts()!!.glyphs; }
fn void boundaries_and_paint() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::LIGATURE[..])!!;
    text::WeakFontFile weak_font=file.downgrade()!!;
    text::Font font=file.select("GPUI-C3-LigatureFont")!!;
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::TextRun[2] background={{.length=1,.font=font,.color=ui::rgb(0xffffff),.has_background=true,.background=ui::rgb(0xff0000)},
        {.length=1,.font=font,.color=ui::rgb(0xffffff),.has_background=true,.background=ui::rgb(0x0000ff)}};
    text::StyledTextLine joined=service.shape_line("AB",20,background[..])!!;
    checks::check(glyphs(joined)==1 && checks::near(joined.measurements()!!.width,18) && joined.decoration_count()!!==2,"Background-only style changes preserve source single-line ligatures and separate paint decorations");
    text::TextRun[2] split=background; split[0].color=ui::rgb(0xff0000); split[1].color=ui::rgb(0x00ff00);
    split[0].underline=text::decoration()!!; split[1].underline=text::decoration(1,true)!!;
    text::StyledTextLine colored=service.shape_line("AB",15.5f,split[..])!!;
    checks::check(glyphs(colored)==2 && checks::near(colored.measurements()!!.width,18.6f),"Foreground/decoration boundaries survive same-font canonicalization and split actual GSUB shaping");
    uint count=service.cache.state.current.count;
    split[0].color=ui::rgb(0x123456); split[1].color=ui::rgb(0x654321);
    text::StyledTextLine recolored=service.shape_line("AB",15.5f,split[..])!!;
    checks::check(service.cache.state.current.count==count,"Changing paint values with identical shaping boundaries reuses the raw native layout");
    text::DecorationRun[2] copied;
    checks::check(colored.copy_decorations(0,copied[..])!!==2 && copied[0].color.r==1 && copied[1].color.g==1 && copied[1].underline.wavy,"Owned decoration metadata is copied independently of later caller mutation");
    text::TextLine joined_raw=joined.layout()!!;
    text::TextLine split_raw=service.layout_line("AB",20,split[..])!!;
    text::Atlas* raster_keys=mem::new(text::Atlas); defer mem::free(raster_keys); raster_keys.reset()!!;
    (void)raster_keys.prepare_line(joined_raw)!!;
    text::Run split_paint=raster_keys.prepare_line(split_raw)!!;
    (void)raster_keys.prepare_line_region(joined_raw,0,12)!!;
    text::Run split_crop=raster_keys.prepare_line_region(split_raw,0,12)!!;
    text::WrappedLine joined_rows=joined_raw.wrap(text::line_wrap(14)!!)!!;
    text::WrappedLine split_rows=split_raw.wrap(text::line_wrap(14)!!)!!;
    (void)raster_keys.prepare_wrapped_line(joined_rows)!!;
    text::WrappedRun split_wrap=raster_keys.prepare_wrapped_line(split_rows)!!;
    io::printfn("Styled raw raster keys: full%.3f crop%.3f rows%d",split_paint.width,split_crop.width,split_wrap.plan.count);
    checks::check(checks::near(split_paint.width,24) && checks::near(split_crop.width,24) && split_wrap.plan.count==2,"Full/cropped/wrapped retained raster keys distinguish same-font shaping boundaries");
    split_rows.release()!!; joined_rows.release()!!; split_raw.release()!!; joined_raw.release()!!;
    text::StyledTextLine clone=colored.clone()!!;
    text::WeakStyledTextLine weak=clone.downgrade()!!;
    text::StyledTextLine aliased=colored; colored.release()!!;
    checks::check(checks::@fault_is(aliased.measurements(),ownership::STALE_HANDLE) && clone.decoration_count()!!==2,"Assignment aliases one lease; explicit clone retains independently");
    text::TextLine original=clone.layout()!!;
    text::StyledTextLine forced=service.shape_line("AB",20,background[..],{},text::line_force_width(8)!!)!!;
    text::TextLine forced_layout=forced.layout()!!;
    text::ShapedGlyph[1] forced_glyph;
    checks::check(forced_layout.force_width()!!.enabled && forced_layout.copy_shaped_glyphs(0,forced_glyph[..])!!==1,"Styled service preserves forced glyph layouts through the ordinary retained interface");
    forced_layout.release()!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    checks::check(checks::@fault_is(atlas.prepare_styled_line(forced),text::FORCE_WIDTH_UNSUPPORTED) && !atlas.styled_count,"Native Draw atlas explicitly rejects forced positioning before publication");
    forced.release()!!; joined.release()!!; recolored.release()!!; file.release()!!; service.close()!!; system.clear()!!;
    uint before=dw::live_objects;
    text::StyledLine paint=atlas.prepare_styled_line(clone)!!;
    checks::check(paint.count==2 && paint.rectangle_count>=4 && checks::near(paint.width,18.6f) && dw::live_objects==before,"Retained mixed styles paint original masks/decorations after service close, source release and font clear without new retained native objects");
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    // Paint packets belong to their destination atlas; compose with that same Scene.
    text::StyledLine scene_paint=scene.atlas.prepare_styled_line(clone)!!;
    scene.styled_run(scene_paint,10,12)!!;
    checks::check(scene.count>=6,"Retained backgrounds, two actual glyph masks and solid/wavy decorations reach the ordinary Scene path");
    checks::check(checks::@fault_is(system.close(),ownership::OWNERS_REMAIN),"Styled owner prevents parent shutdown");
    text::StyledTextLine upgraded=weak.upgrade()!!; upgraded.release()!!;
    clone.release()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && checks::near(original.measurements()!!.width,18.6f),"Independent layout owner survives final styled release while weak styled owner expires");
    original.release()!!;
    checks::check(checks::@fault_is(weak_font.upgrade(),ownership::STALE_HANDLE),"Final retained layout releases the last source pin");
    system.close()!!; fonts.close()!!;
    checks::check(dw::live_objects==baseline,"Styled service, masks, layouts and source pins balance");
}
fn void fonts_frames_and_empty() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile narrow=text::font_bytes(&fonts,font_fixture::NARROW[..])!!;
    text::FontFile wide=text::font_bytes(&fonts,font_fixture::WIDE[..])!!;
    text::Font a=narrow.select("GPUI-C3-TestFont")!!; text::Font b=wide.select("GPUI-C3-TestFont")!!;
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::TextRun[2] spans={{.length=1,.font=a,.color=ui::rgb(0xffffff)},{.length=1,.font=b,.color=ui::rgb(0xffffff)}};
    text::StyledTextLine mixed=service.shape_line("AB",15.5f,spans[..])!!;
    checks::check(mixed.decoration_count()!!==1 && checks::near(mixed.measurements()!!.width,23.25f),"Paint decorations coalesce across distinct source fonts while actual font ranges remain");
    text::LineLayoutIndex start=service.layout_index()!!;
    text::TextLine raw=service.layout_line("AB",15.5f,spans[..])!!;
    checks::check(checks::near(raw.caret(1)!!.x,9.3f),"Window layout_line returns the cached actual mixed-font geometry"); raw.release()!!;
    text::LineLayoutIndex end=service.layout_index()!!;
    service.truncate_layouts(start)!!; service.finish_frame()!!;
    // Only the raw current-hit range was empty; use a fresh shape to promote it.
    text::StyledTextLine promoted=service.shape_line("AB",15.5f,spans[..])!!;
    checks::check(promoted.decoration_count()!!==1 && service.cache.state.current.count==1,"Window service frame transition promotes the original retained raw layout");
    (void)end;
    text::TextRun[3] zero={{.length=0},{.length=1,.font=a,.color=ui::rgb(0xffffff)},{.length=0}};
    text::TextLine one=service.layout_line("A",20,zero[..])!!;
    checks::check(checks::near(one.measurements()!!.width,12),"Zero-length input styles are ignored without losing source byte coverage"); one.release()!!;
    text::StyledTextLine empty=service.shape_line("",15.5f,{}, {},{},a)!!;
    checks::check(!empty.decoration_count()!! && empty.measurements()!!.height>0,"Empty retained styled line uses the checked explicit empty font");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    checks::check(atlas.prepare_styled_line(empty)!!.height==empty.measurements()!!.height && !atlas.styled_count,"Empty retained paint preserves actual height without publishing masks");
    text::FontFile metric_file=text::font_bytes(&fonts,font_fixture::METRICS[..])!!;
    text::FontId id=system.font_id(metric_file.select("GPUI-C3-MetricFont")!!)!!;
    checks::check(checks::near(service.layout_width(id,15.5f,(input::Scalar)'A')!!,9.3f) && checks::near(service.em_layout_width(id,15.5f)!!,15.5f),"Window scalar/em widths use fractional original layout cache rather than ideal metrics");
    uint count=service.cache.state.current.count;
    checks::check(checks::@fault_is(service.shape_line("A\nB",20,spans[..]),text::INVALID_TEXT) && checks::@fault_is(service.shape_line("AB",20,zero[..]),text::INVALID_TEXT) && service.cache.state.current.count==count,"Malformed single-line/span requests publish no raw cache entry");
    empty.release()!!; promoted.release()!!; mixed.release()!!; service.close()!!; system.close()!!;
    metric_file.release()!!; wide.release()!!; narrow.release()!!; fonts.close()!!;
    checks::check(dw::live_objects==baseline,"Mixed/empty/frame/width service ownership balances");
}
fn void capacity() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!; text::FontFile file=text::font_bytes(&fonts,font_fixture::NARROW[..])!!;
    text::Font font=file.select("GPUI-C3-TestFont")!!;
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::TextRun[1] style={{.length=1,.font=font,.color=ui::rgb(0xffffff)}};
    text::StyledTextLine[text::LINE_OBJECT_CAPACITY] owners;
    foreach (&owner : owners) *owner=service.shape_line("A",20,style[..])!!;
    service.finish_frame()!!;
    uint before=dw::live_objects;
    checks::check(checks::@fault_is(service.shape_line("A",21,style[..]),ownership::CAPACITY) && !service.cache.state.current.count && service.cache.state.previous.count==1 && dw::live_objects==before,"Styled resource exhaustion rolls back a staged raw miss and native owners");
    checks::check(checks::@fault_is(service.shape_line("A",20,style[..]),ownership::CAPACITY) && !service.cache.state.current.count && service.cache.state.previous.lines[0].system,"Styled resource exhaustion does not publish a previous-frame promotion");
    owners[0].release()!!;
    text::StyledTextLine retry=service.shape_line("A",20,style[..])!!;
    checks::check(service.cache.state.current.count==1 && retry.measurements()!!.width==12,"Explicit retry after release publishes one raw promotion and styled owner");
    retry.release()!!; for (uint i=1;i<owners.len;i++) owners[i].release()!!;
    text::StyledTextLine root=service.shape_line("A",20,style[..])!!;
    text::StyledTextLine[] clones=mem::new_array(text::StyledTextLine,text::LINE_LEASE_CAPACITY-1); defer mem::free(clones); foreach (&clone : clones) *clone=root.clone()!!;
    before=dw::live_objects;
    checks::check(checks::@fault_is(service.shape_line("A",22,style[..]),ownership::CAPACITY) && service.cache.state.current.count==1 && dw::live_objects==before,"Styled lease exhaustion rolls back the newly shaped raw entry");
    foreach (&clone : clones) clone.release()!!;
    root.release()!!; service.close()!!; system.close()!!; file.release()!!; fonts.close()!!;
    checks::check(dw::live_objects==baseline,"Capacity failures and every explicit retry/clone balance source/native ownership");
}
fn void run()
{
    boundaries_and_paint(); fonts_frames_and_empty(); capacity();
    io::printn("Window text V189 native checks passed: source ligature boundaries, resolved fonts/paint decorations, retained raster lifetime, exact frames/widths and atomic styled-owner capacity");
}

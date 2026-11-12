module native_fractional_text_checks;
import text @public, platform::windows::dwrite @public, fractional_text_checks, font_fixture, input, ownership, ui, std::io;
alias checks=module fractional_text_checks;
alias dw=module platform::windows::dwrite;
fn uint leases(text::TextSystem* system)
{ uint count=0; foreach (lease : system.state.lines.leases) if (lease.alive) count++; return count; }
fn ulong coverage(text::Atlas* atlas,text::Run run)
{
    ulong total=0;
    for (uint y=0;y<run.pixel_height;y++) for (uint x=0;x<run.pixel_width;x++) total+=atlas.pixels[(run.y+y)*text::WIDTH+run.x+x];
    return total;
}
fn void retained() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::TextSystem system; system.init()!!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::METRICS[..])!!;
    text::WeakFontFile weak=file.downgrade()!!;
    text::FontId id=system.font_id(file.select("GPUI-C3-MetricFont")!!)!!;
    text::LineCache cache; cache.init(&system)!!;
    text::TextLine line=cache.layout_line("m0m",15.5f,id)!!;
    text::TextLine hit=cache.layout_line("m0m",15.5f,id)!!;
    text::TextLine integer=cache.layout_line("m0m",15,id)!!;
    float adjacent=15.5f.nexthigher();
    text::TextLine neighbor=cache.layout_line("m0m",adjacent,id)!!;
    checks::check(line.font_size()!!==15.5f && neighbor.font_size()!!==adjacent && cache.state.current.count==3,"Native retained cache distinguishes fractional, integer and neighboring float sizes");
    text::LineMeasurements metrics=line.measurements()!!;
    checks::check(checks::near(metrics.width,38.75f) && checks::near(metrics.height,15.5f) && checks::near(line.caret(1)!!.x,15.5f),"Authored m/zero advances produce exact fractional width, line height and caret");
    text::ShapedRun[8] runs; text::ShapedGlyph[3] glyphs;
    uint run_count=line.copy_shaped_runs(0,runs[..])!!;
    foreach (run : runs[:run_count]) checks::check(run.font_size==15.5f,"Original DirectWrite Draw callback reports the exact fractional em");
    checks::check(line.copy_shaped_glyphs(0,glyphs[..])!!==3 && checks::near(glyphs[1].position.x,15.5f) && checks::near(glyphs[2].position.x,23.25f),"Original physical glyph positions preserve fractional shaping");
    checks::check(checks::near(system.layout_width(id,15.5f,(input::Scalar)'m')!!,15.5f) &&
        checks::near(system.layout_width(id,15,(input::Scalar)'m')!!,15),"Native isolated widths do not round font sizes");
    uint widths=text::font_entry(&system,id)!!.width_count;
    (void)system.layout_width(id,adjacent,(input::Scalar)'m')!!;
    checks::check(text::font_entry(&system,id)!!.width_count==widths+1,"Adjacent fractional widths receive independent cache entries");
    text::WrappedLine wrapped=cache.layout_wrapped_line("m0m",15.5f,id,text::line_wrap(17.05f)!!)!!;
    checks::check(wrapped.font_size()!!==15.5f && wrapped.plan()!!.count==3 && checks::near(wrapped.size()!!.height,46.5f) &&
        checks::near(wrapped.caret(1,text::CaretAffinity.DOWNSTREAM)!!.y,15.5f),"Fractional wrapped row geometry and metadata share the original native layout");
    text::Regions regions=wrapped.selection_regions(0,3)!!;
    checks::check(regions.count==3 && checks::near(regions.storage[0].width,15.5f) && checks::near(regions.storage[1].width,7.75f),"Wrapped selection uses authored fractional advances");
    uint count=cache.state.current.count; uint owners=leases(&system);
    checks::check(checks::@fault_is(cache.layout_line("m0m",-1,id),text::INVALID_TEXT) &&
        checks::@fault_is(cache.layout_line("m0m",bitcast(0x7fc00000U,float),id),text::INVALID_TEXT) && cache.state.current.count==count && leases(&system)==owners,"Invalid float sizes preserve retained cache and owner admission");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    file.release()!!; system.clear()!!;
    text::Run full=atlas.prepare_line(line)!!;
    text::Run crop=atlas.prepare_line_region(line,3,16)!!;
    text::WrappedRun rows=atlas.prepare_wrapped_line(wrapped)!!;
    checks::check(checks::near(full.width,38.75f) && checks::near(full.height,15.5f) && coverage(atlas,full) && coverage(atlas,crop) &&
        checks::near(rows.run.height,46.5f) && coverage(atlas,rows.run),"Retained fractional full/cropped/wrapped rasters survive caller source release and font clear");
    (void)atlas.prepare_line(integer)!!; (void)atlas.prepare_line(neighbor)!!;
    checks::check(atlas.count==4,"Legacy atlas cache keys preserve neighboring float sizes separately");
    wrapped.release()!!; neighbor.release()!!; integer.release()!!; hit.release()!!; line.release()!!; cache.close()!!; system.close()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Final fractional line/cache owners retire their pinned source");
    fonts.close()!!;
    checks::check(dw::live_objects==baseline,"Fractional retained/native/source ownership balances");
}
fn void public_atlas() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::METRICS[..])!!;
    text::Font font=file.select("GPUI-C3-MetricFont")!!;
    text::TextSystem system; system.init()!!;
    text::FontFile feature_file=text::font_bytes(&fonts,font_fixture::FEATURES[..])!!;
    text::Font feature_font=feature_file.select("GPUI-C3-FeatureFont")!!;
    text::FontId enabled=system.font_id(feature_font)!!;
    text::FontId disabled=system.font_id(feature_font.with_features(text::disable_ligatures())!!)!!;
    text::FontIdRun[2] mixed={{1,enabled},{1,disabled}};
    text::TextLine line=system.layout_line_runs("AA",15.5f,mixed[..])!!;
    io::printfn("Fractional mixed features: width%.9f caret%.9f",line.measurements()!!.width,line.caret(1)!!.x);
    checks::check(checks::near(line.measurements()!!.width,23.25f) && checks::near(line.caret(1)!!.x,13.95f),"Ranged fractional typography preserves whole-layout feature boundaries");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::Run paint=atlas.prepare("m0m",15.5f,font)!!;
    checks::check(checks::near(paint.width,38.75f) && checks::near(atlas.caret("m0m",15.5f,1,font)!!.x,15.5f),"Public Atlas shaping and geometry preserve fractional size");
    text::TextRun[2] styles={{.length=1,.font=font,.color=ui::rgb(0xff0000),.underline=text::decoration()!!},{.length=2,.font=font,.color=ui::rgb(0x00ff00)}};
    text::StyledLine styled=atlas.prepare_styled("m0m",15.5f,styles[..])!!;
    checks::check(checks::near(styled.width,38.75f) && styled.count==2 && coverage(atlas,styled.layers[0].run),"Fractional styled effect markers retain original em and actual masks");
    text::ParagraphRun paragraph=atlas.prepare_paragraph("m\n0",15.5f,100,font,{},false)!!;
    checks::check(checks::near(paragraph.run.width,15.5f) && checks::near(paragraph.run.height,31),"Fractional LF paragraphs keep exact row heights");
    text::WrappedRun wrapped=atlas.prepare_wrapped("m0m",15.5f,17.05f,font)!!;
    checks::check(wrapped.plan.count==3 && checks::near(wrapped.run.height,46.5f),"Public wrapped raster accepts fractional sizes");
    checks::check(atlas.truncate("m0m",15.5f,100,font)!!.value()!!=="m0m","Fractional truncation uses the actual shaped-fit guard");
    text::FontFile color_file=text::font_bytes(&fonts,font_fixture::COLOR[..])!!;
    text::TextRun[1] color_style={{.length=4,.font=color_file.select("GPUI-C3-ColorFont")!!,.color=ui::rgb(0xffffff)}};
    text::ColorRun color=atlas.prepare_colored("ABAB",15.5f,100,color_style[..])!!;
    checks::check(checks::near(color.width,27.9f) && checks::near(color.height,15.5f),"COLR layout retains fractional logical dimensions");
    color_file.release()!!; feature_file.release()!!; line.release()!!; system.close()!!; file.release()!!; fonts.close()!!;
    checks::check(dw::live_objects==baseline,"Public fractional Atlas and mixed-run owners balance");
}
fn void run()
{
    retained(); public_atlas();
    io::printn("Fractional text V188 native checks passed: authored 15.5px glyph/width/caret/row metrics, exact cache keys, mixed features, source lifetime and actual full/cropped/styled/COLR/wrapped paint");
}

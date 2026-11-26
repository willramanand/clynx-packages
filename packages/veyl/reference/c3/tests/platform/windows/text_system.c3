module native_text_system_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public, font_fixture, fallback_checks, input, ownership, ui, ui::elements @public, gpui, std::math, std::io;
alias dw=module platform::windows::dwrite;
alias checks=module fallback_checks;
alias el=module ui::elements;
dw::Object* geometry_original;
uint geometry_positions,geometry_points,geometry_ranges;
bool geometry_fail_position,geometry_fail_point,geometry_fail_range;
fn int geometry_position(dw::Object* ignored,uint offset,int trailing,float* x,float* y,dw::HitMetrics* hit)
{
    geometry_positions++; if (geometry_fail_position) return -2147467259;
    return ((dw::HitPosition)geometry_original.table[slots::IDWRITETEXTLAYOUT_HITTESTTEXTPOSITION])(geometry_original,offset,trailing,x,y,hit);
}
fn int geometry_point(dw::Object* ignored,float x,float y,int* trailing,int* inside,dw::HitMetrics* hit)
{
    geometry_points++; if (geometry_fail_point) return -2147467259;
    return ((dw::HitPoint)geometry_original.table[slots::IDWRITETEXTLAYOUT_HITTESTPOINT])(geometry_original,x,y,trailing,inside,hit);
}
fn int geometry_range(dw::Object* ignored,uint offset,uint length,float x,float y,dw::HitMetrics* output,uint capacity,uint* count)
{
    geometry_ranges++; if (geometry_fail_range) return -2147467259;
    return ((dw::HitRange)geometry_original.table[slots::IDWRITETEXTLAYOUT_HITTESTTEXTRANGE])(geometry_original,offset,length,x,y,output,capacity,count);
}
fn void wrapped_geometry_probe(text::TextSystem* system,text::TextLine original,text::WrappedLine line) @noinline
{
    dw::Layout* native=text::line_resource(original)!!.layout.state; dw::Object* saved=native.layout; geometry_original=saved;
    void*[slots::IDWRITETEXTLAYOUT_HITTESTTEXTRANGE+1] table;
    table[slots::IDWRITETEXTLAYOUT_HITTESTTEXTPOSITION]=(void*)&geometry_position;
    table[slots::IDWRITETEXTLAYOUT_HITTESTPOINT]=(void*)&geometry_point;
    table[slots::IDWRITETEXTLAYOUT_HITTESTTEXTRANGE]=(void*)&geometry_range;
    dw::Object shim={&table[0]}; native.layout=&shim; defer { native.layout=saved; geometry_original=null; }
    geometry_positions=0; geometry_points=0; geometry_ranges=0; uint baseline=dw::live_objects;
    text::Caret a=line.caret(1)!!; text::Caret b=line.caret(1,text::CaretAffinity.DOWNSTREAM)!!;
    checks::check(a.x==20 && a.y==0 && b.x==0 && b.y==20 && b.height==20 && line.caret(2)!!.x==10 && line.caret(2)!!.y==20 && line.caret(3)!!.x==20 && line.caret(3)!!.y==40,"Actual m/zero wrapped caret affinity matches authored advance/row oracles");
    checks::check(line.caret(1,text::CaretAffinity.DOWNSTREAM,text::TextAlignment.CENTER)!!.x==6 && line.caret(0,text::CaretAffinity.UPSTREAM,text::TextAlignment.END)!!.x==2,"Native wrapped caret alignment uses the same row/container offsets as paint");
    text::TextHit hit=line.hit_text(4,25)!!;
    checks::check(hit.inside && hit.offset==1 && line.hit_text(8,25)!!.offset==2 && line.hit_text(-1,25)!!.offset==1 && !line.hit_text(-1,25)!!.inside && !line.hit_text(11,25)!!.inside,"Native row-local hits preserve leading/trailing indices and outside-edge nearest offsets");
    checks::check(!line.hit_text(5,-1)!!.inside && !line.hit_text(5,100)!!.inside && line.hit_text(1e30f,1e30f)!!.offset==3,"Native wrapped outside/large finite coordinates clamp before integer/native conversion");
    text::Regions selected=line.selection_regions(1,3)!!;
    checks::check(selected.count==2 && selected.storage[0].x==0 && selected.storage[0].y==20 && selected.storage[0].width==10 && selected.storage[0].height==20 && selected.storage[1].x==0 && selected.storage[1].y==40 && selected.storage[1].width==20,"Actual native source selection projects to authored zero/m row rectangles");
    checks::check(geometry_positions && geometry_points && geometry_ranges && dw::live_objects==baseline,"All wrapped queries forward through the original native layout without retained native additions");
    geometry_fail_position=true;
    checks::check(checks::@fault_is(line.caret(1),text::TEXT_FAILED),"Injected original native position HRESULT failure propagates"); geometry_fail_position=false;
    geometry_fail_point=true;
    checks::check(checks::@fault_is(line.hit_text(4,25),text::TEXT_FAILED),"Injected original native point HRESULT failure propagates"); geometry_fail_point=false;
    geometry_fail_range=true;
    checks::check(checks::@fault_is(line.selection_regions(0,3),text::TEXT_FAILED),"Injected original native range HRESULT failure publishes no partial rows"); geometry_fail_range=false;
    system.clear()!!;
    checks::check(line.caret(3)!!.y==40 && line.selection_regions(0,3)!!.count==3 && dw::live_objects<baseline,"Font clear preserves original native geometry while retiring only cached face references");
}
fn void wrapped_geometry() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!; text::TextSystem system; system.init()!!;
    text::FontFile metrics=text::font_bytes(&registry,font_fixture::METRICS[..])!!; text::WeakFontFile weak=metrics.downgrade()!!;
    text::FontId id=system.font_id(metrics.select("GPUI-C3-MetricFont")!!)!!;
    text::TextLine original=system.layout_line("m0m",20,id)!!; text::WrappedLine line=original.wrap(text::line_wrap(22)!!)!!;
    text::TextLine fractional=system.layout_line("m0m",20,id,{.height=20.1f})!!;
    text::WrappedLine fractional_rows=fractional.wrap(text::line_wrap(22)!!)!!;
    float boundary=3.0f*text::line_resource(fractional)!!.snapshot.height;
    uint boundary_bits=bitcast(boundary,uint); float before_boundary=bitcast(boundary_bits-1U,float);
    checks::check(fractional_rows.hit_text(5,before_boundary)!!.inside && fractional_rows.hit_text(5,before_boundary)!!.offset==2 && !fractional_rows.hit_text(5,boundary)!!.inside,"Actual fractional final-row hit matches painted origins without quotient rounding or an out-of-bounds row");
    fractional_rows.release()!!; fractional.release()!!;
    metrics.release()!!; wrapped_geometry_probe(&system,original,line);
    text::WrappedLine clamped=original.wrap(text::line_wrap(22,2)!!)!!;
    checks::check(clamped.caret(3)!!.x==30 && clamped.caret(3)!!.y==20 && clamped.caret(3,text::CaretAffinity.UPSTREAM,text::TextAlignment.END)!!.x==22 && clamped.selection_regions(1,3)!!.count==1,"Clamped original final row keeps overflowing geometry and signed alignment"); clamped.release()!!;
    line.release()!!; original.release()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Final wrapped/original owners retire the old font source after geometry and clear");
    text::FontFile ligatures=text::font_bytes(&registry,font_fixture::LIGATURE[..])!!;
    id=system.font_id(ligatures.select("GPUI-C3-LigatureFont")!!)!!;
    original=system.layout_line("ABAB",20,id)!!; line=original.wrap(text::line_wrap(19)!!)!!;
    text::Caret inside=original.caret(1)!!;
    checks::check(line.caret(1)!!.x==inside.x && line.caret(1)!!.y==0 && line.caret(2)!!.x==18 && line.caret(2,text::CaretAffinity.DOWNSTREAM)!!.y==20,"Ligature intracluster caret reuses original native geometry while wrap-boundary affinity stays explicit");
    text::Regions raw=original.selection_regions(1,2)!!; text::Regions projected=line.selection_regions(1,2)!!;
    checks::check(projected.count==raw.count && projected.storage[0].x==raw.storage[0].x && projected.storage[0].width==raw.storage[0].width,"Partial ligature selection preserves original native selection semantics"); line.release()!!; original.release()!!; ligatures.release()!!;
    text::FontFile narrow=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    id=system.font_id(narrow.select("GPUI-C3-TestFont")!!)!!;
    original=system.layout_line("A😀B",20,id)!!; line=original.wrap(text::line_wrap(13)!!)!!;
    checks::check(checks::@fault_is(line.caret(2),text::INVALID_TEXT) && checks::@fault_is(line.selection_regions(2,5),text::INVALID_TEXT) && line.caret(5,text::CaretAffinity.DOWNSTREAM)!!.y>0,"Wrapped native supplementary text preserves UTF8 byte boundaries and rejects a split scalar"); line.release()!!; original.release()!!;
    text::FontFile bold=text::font_bytes(&registry,font_fixture::BOLD[..])!!;
    text::FontId heavy=system.font_id(bold.select("GPUI-C3-TestFont",700)!!)!!;
    text::FontIdRun[2] fonts={{1,id},{1,heavy}};
    original=system.layout_line_runs("AB",20,fonts[..])!!; line=original.wrap(text::line_wrap(15)!!)!!;
    projected=line.selection_regions(0,2)!!;
    checks::check(line.caret(1)!!.x==12 && line.caret(1,text::CaretAffinity.DOWNSTREAM)!!.x==0 && line.caret(2)!!.x==18 && projected.count==2 && projected.storage[0].width==12 && projected.storage[1].width==18,"Mixed original regular/bold font ranges preserve independent wrapped caret and selection advances"); line.release()!!; original.release()!!; bold.release()!!;
    original=system.layout_line("AB",20,id)!!; line=original.wrap()!!;
    checks::check(line.caret(2)!!.x==24 && line.caret(2)!!.y==0 && line.selection_regions(0,2)!!.count==1,"Native no-wrap geometry preserves one original row"); line.release()!!;
    line=original.wrap(text::line_wrap(0)!!)!!;
    checks::check(line.caret(1,text::CaretAffinity.DOWNSTREAM)!!.y==20,"Native zero-width wrapping preserves whole clusters"); line.release()!!; original.release()!!;
    original=system.layout_line("",20,id,{.height=23})!!; line=original.wrap()!!;
    checks::check(line.caret(0)!!.x==0 && line.caret(0)!!.height==23 && line.hit_text(0,0)!!.offset==0 && !line.hit_text(0,0)!!.inside && !line.selection_regions(0,0)!!.count,"Native empty wrapped geometry stays valid and pixel-free"); line.release()!!; original.release()!!; narrow.release()!!;
    id=system.font_id(text::font("Segoe UI")!!)!!;
    original=system.layout_line("אבגד",20,id)!!; line=original.wrap(text::line_wrap(14)!!)!!;
    text::TextLineData* source=text::line_resource(original)!!; text::WrapPlan plan=line.plan()!!;
    checks::check(plan.count>=2,"Focused RTL probe spans multiple existing visual rows");
    foreach (i,row : plan.rows[:plan.count])
    {
        text::TextHit raw_hit=original.hit_text(row.origin+row.width/2,source.snapshot.height/2)!!;
        text::TextHit wrapped_hit=line.hit_text(row.width/2,((float)i+0.5f)*source.snapshot.height)!!;
        checks::check(wrapped_hit.offset==raw_hit.offset && wrapped_hit.inside,"RTL row-local hit maps back to the same original native source index");
        for (uint j=row.first;j<row.last;j++)
        {
            text::ShapedCluster cluster=source.snapshot.clusters[source.snapshot.visual[j]];
            text::Caret native_caret=original.caret(cluster.start)!!; text::Caret wrapped_caret=line.caret(cluster.start,text::CaretAffinity.DOWNSTREAM)!!;
            checks::check(math::abs(wrapped_caret.x-(native_caret.x-row.origin))<0.001f && wrapped_caret.y==(float)i*source.snapshot.height,"Focused RTL leading caret projection matches independently queried native positions");
        }
    }
    line.release()!!; original.release()!!; system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"All wrapped native geometry/source owners return to baseline");
    io::printn("Native wrapped geometry V169 passed: original position/point/range forwarding and failures, authored affinity/alignment/selection, clamp/empty/no-wrap/zero, ligature/supplementary/RTL and clear/source lifetimes");
}
dw::Object* paint_original;
uint paint_draws,paint_fail_at;
fn int observed_draw(dw::Object* ignored,void* context,dw::Callback* callback,float x,float y)
{
    paint_draws++;
    if (paint_fail_at && paint_draws==paint_fail_at) return -2147467259;
    return ((dw::Draw)paint_original.table[slots::IDWRITETEXTLAYOUT_DRAW])(paint_original,context,callback,x,y);
}
fn void same_retained_pixels(text::Atlas* actual,text::Run a,text::Atlas* reference,text::Run b)
{
    checks::check(a.width==b.width && a.height==b.height && a.offset_x==b.offset_x && a.offset_y==b.offset_y && a.pixel_width==b.pixel_width && a.pixel_height==b.pixel_height && a.span==b.span,"Retained and independently reopened native layouts produce identical logical/raster geometry");
    for (uint y=0;y<a.pixel_height;y++) for (uint x=0;x<a.pixel_width;x++)
    { checks::check(actual.pixels[(a.y+y)*text::WIDTH+a.x+x]==reference.pixels[(b.y+y)*text::WIDTH+b.x+x],"Every retained original-layout coverage byte matches independent native shaping/raster"); }
}
fn void retained_paint_probe(text::TextLine line,text::WrappedLine wrapper) @noinline
{
    text::TextLineData* data=text::line_resource(line)!!;
    dw::Layout* native=data.layout.state;
    dw::Object* saved=native.layout; paint_original=saved;
    void*[slots::IDWRITETEXTLAYOUT_DRAW+1] table; table[slots::IDWRITETEXTLAYOUT_DRAW]=(void*)&observed_draw;
    dw::Object shim={&table[0]}; native.layout=&shim; defer { native.layout=saved; paint_original=null; paint_fail_at=0; }
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas);
    text::Atlas* reference=mem::new(text::Atlas); defer mem::free(reference); atlas.reset()!!; reference.reset()!!;
    String value=(String)data.storage[:data.length]; bool mixed=data.fonts.count>1;
    uint baseline=dw::live_objects; paint_draws=0;
    text::Run expected=mixed ? reference.prepare_runs(value,data.size,data.fonts.entries[:data.fonts.count],data.options)!! : reference.prepare(value,data.size,data.primary,data.options)!!;
    text::Run actual=atlas.prepare_line(line)!!;
    checks::check(paint_draws>0 && dw::live_objects==baseline,"Retained paint forwards Draw through the exact original native layout without closing it or retaining additional native references");
    same_retained_pixels(atlas,actual,reference,expected);
    uint count=paint_draws; (void)atlas.prepare_line(line)!!;
    checks::check(paint_draws==count,"Exact retained atlas hit does not draw again");
    expected=mixed ? reference.prepare_runs_region(value,data.size,4,8,data.fonts.entries[:data.fonts.count],data.options)!! : reference.prepare_region(value,data.size,4,8,data.primary,data.options)!!;
    actual=atlas.prepare_line_region(line,4,8)!!; same_retained_pixels(atlas,actual,reference,expected);
    text::LineWrapOptions wrap=wrapper.options()!!;
    foreach (text::TextAlignment alignment : {text::TextAlignment.START,text::TextAlignment.CENTER,text::TextAlignment.END})
    {
        atlas.reset()!!; reference.reset()!!;
        text::WrappedRun old=mixed ? reference.prepare_wrapped_runs(value,data.size,wrap.width,data.fonts.entries[:data.fonts.count],data.options,wrap.max_lines,alignment)!! : reference.prepare_wrapped(value,data.size,wrap.width,data.primary,data.options,wrap.max_lines,alignment)!!;
        text::WrappedRun painted=atlas.prepare_wrapped_line(wrapper,alignment)!!;
        checks::check(painted.plan.count==old.plan.count && painted.plan.clamped==old.plan.clamped,"Retained wrapped raster preserves the original row plan");
        same_retained_pixels(atlas,painted.run,reference,old.run);
        count=paint_draws; (void)atlas.prepare_wrapped_line(wrapper,alignment)!!;
        checks::check(paint_draws==count,"Exact retained wrapped hit avoids bounds and row draw callbacks");
    }
    atlas.reset()!!; reference.reset()!!;
    text::WrappedRun phased=text::wrapped(reference,value,data.size,wrap.width,wrap.max_lines,text::retained_font_key(data),text::retained_runs_key(data),data.options,true,text::TextAlignment.START,true,0.5f)!!;
    same_retained_pixels(atlas,atlas.prepare_wrapped_line(wrapper,text::TextAlignment.START,0.5f)!!.run,reference,phased.run);
    atlas.reset()!!; paint_fail_at=paint_draws+1;
    checks::check(checks::@fault_is(atlas.prepare_line(line),text::TEXT_FAILED) && !atlas.count && !atlas.string_count && atlas.x==1 && atlas.y==1 && atlas.pixels[1]==0,"Injected original Draw HRESULT failure leaves full-line atlas untouched");
    paint_fail_at=paint_draws+wrapper.plan()!!.count+2;
    checks::check(checks::@fault_is(atlas.prepare_wrapped_line(wrapper),text::TEXT_FAILED) && !atlas.wrapped_count && !atlas.string_count && atlas.x==1 && atlas.y==1 && atlas.pixels[1]==0,"Original wrapped bounds/first-row success followed by later Draw failure publishes no pixels or cache entry");
    paint_fail_at=0;
    checks::check(dw::live_objects==baseline,"Forwarded original draw failure cleanup preserves exact native reference baseline");
}
fn void retained_paint_depth(text::Atlas* atlas,text::TextLine line,text::WrappedLine wrapper,uint depth) @noinline
{
    if (depth) { retained_paint_depth(atlas,line,wrapper,depth-1); return; }
    atlas.reset()!!;
    checks::check(atlas.prepare_line(line)!!.width>0 && atlas.prepare_wrapped_line(wrapper)!!.plan.count>=2,"Retained original-layout atlas paint operates at normal depth-16 stack");
}
fn void retained_paint() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::TextSystem system; system.init()!!;
    text::FontFile metrics=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    text::WeakFontFile weak=metrics.downgrade()!!;
    text::FontId metric_id=system.font_id(metrics.select("GPUI-C3-MetricFont")!!)!!;
    text::TextLine original=system.layout_line("m0m",20,metric_id,{.height=24,.tracking=1})!!;
    text::WrappedLine rows=original.wrap(text::line_wrap(22)!!)!!;
    metrics.release()!!; system.clear()!!;
    retained_paint_probe(original,rows);
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); retained_paint_depth(atlas,original,rows,16);
    rows.release()!!; original.release()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Retained atlas bytes keep no source pin after final independent original-line owner release");
    text::FontFile ligatures=text::font_bytes(&registry,font_fixture::LIGATURE[..])!!;
    text::FontId id=system.font_id(ligatures.select("GPUI-C3-LigatureFont")!!)!!;
    original=system.layout_line("ABAB",20,id)!!; rows=original.wrap(text::line_wrap(19)!!)!!;
    retained_paint_probe(original,rows); rows.release()!!; original.release()!!; ligatures.release()!!;
    text::FontFile bearing=text::font_bytes(&registry,font_fixture::BEARING[..])!!;
    id=system.font_id(bearing.select("GPUI-C3-BearingFont")!!)!!;
    original=system.layout_line("AB",20,id)!!; rows=original.wrap(text::line_wrap(13)!!)!!;
    retained_paint_probe(original,rows); rows.release()!!; original.release()!!; bearing.release()!!;
    text::FontFile narrow=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::FontFile bold=text::font_bytes(&registry,font_fixture::BOLD[..])!!;
    text::FontId normal=system.font_id(narrow.select("GPUI-C3-TestFont")!!)!!;
    text::FontId heavy=system.font_id(bold.select("GPUI-C3-TestFont",700)!!)!!;
    text::FontIdRun[2] runs={{1,normal},{1,heavy}};
    original=system.layout_line_runs("AB",20,runs[..])!!; rows=original.wrap(text::line_wrap(15)!!)!!;
    retained_paint_probe(original,rows); rows.release()!!; original.release()!!;
    original=system.layout_line_runs("AB",20,runs[..])!!; rows=original.wrap()!!;
    atlas.reset()!!;
    checks::check(atlas.prepare_wrapped_line(rows)!!.plan.count==1 && atlas.prepare_wrapped_line(rows)!!.run.width==30,"Disabled retained wrapping preserves one original row and its full logical width"); rows.release()!!; original.release()!!;
    original=system.layout_line("",20,normal,{.height=23})!!; rows=original.wrap()!!;
    atlas.reset()!!;
    checks::check(atlas.prepare_line(original)!!.height==23 && atlas.prepare_wrapped_line(rows)!!.run.height==23 && !atlas.count && !atlas.wrapped_count && checks::@fault_is(atlas.prepare_line_region(original,1,4),text::INVALID_TEXT),"Empty retained originals preserve actual line height with no raster allocation/cache entry"); rows.release()!!; original.release()!!;
    narrow.release()!!; bold.release()!!; system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Retained atlas native probes return every font/layout/draw owner to baseline");
    io::printn("Native retained paint V168 passed: forwarded original Draw, exact independent full/crop/aligned wrapped masks, ligature/bearing/mixed/tracking/height, late draw rollback, empty/depth16 and font-clear/source lifetimes");
}
fn bool names_contain(text::FontNames names,String family)
{
    for (uint i=0;i<names.family_count()!!;i++)
    { char[512] bytes; uint length=names.copy_family(i,bytes[..])!!; if ((String)bytes[:length]==family) return true; }
    return false;
}
fn uint one_family(dw::Object* ignored) => 1;
fn int failed_family_at(dw::Object* ignored,uint index,dw::Object** output)
{ *output=null; return -2147467259; }
fn void font_names_failure(text::TextSystem* system,text::FontRegistry* registry,text::FontSet collection) @noinline
{
    dw::FontCollection* source=text::font_set_resource(collection)!!.data.state;
    dw::Object* saved=source.collection;
    void*[slots::IDWRITEFONTCOLLECTION_GETFONTFAMILY+1] table;
    table[slots::IDWRITEFONTCOLLECTION_GETFONTFAMILYCOUNT]=(void*)&one_family;
    table[slots::IDWRITEFONTCOLLECTION_GETFONTFAMILY]=(void*)&failed_family_at;
    dw::Object shim={&table[0]}; source.collection=&shim; defer source.collection=saved;
    uint before=dw::live_objects; ulong epoch=system.epoch; uint count=system.state.resolution_count;
    checks::check(checks::@fault_is(system.all_font_names(registry),text::TEXT_FAILED) && before==dw::live_objects && epoch==system.epoch && count==system.state.resolution_count,"Real installed enumeration followed by injected provider-family HRESULT failure closes staged buffers/native snapshot without changing generation or resolutions");
}
fn void font_names() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::TextSystem system; system.init()!!;
    text::FontSet installed=text::system_fonts(&registry)!!; uint installed_count=installed.family_count()!!;
    system.set_font_collection(installed)!!;
    text::FontBytes[5] bytes={{font_fixture::NARROW[..]},{font_fixture::BOLD[..]},{font_fixture::ONLY_A[..]},{font_fixture::ONLY_B[..]},{font_fixture::METRICS[..]}};
    system.add_fonts(&registry,bytes[..])!!;
    text::FontSet provider=system.font_collection()!!; text::WeakFontSet weak_provider=provider.downgrade()!!;
    text::FontId id=system.resolve_font(text::font("GPUI-C3-TestFont")!!)!!;
    text::FontNames names=system.all_font_names(&registry)!!;
    checks::check(names.family_count()!!==installed_count+4 && names_contain(names,"GPUI-C3-TestFont") && names_contain(names,"GPUI-C3-OnlyA") && names_contain(names,"GPUI-C3-OnlyB") && names_contain(names,"GPUI-C3-MetricFont"),"Native names union deduplicates installed snapshot and regular/bold styles while adding exactly four original families");
    for (uint i=0;i<installed_count;i++)
    {
        char[512] name; uint length=installed.copy_family(i,name[..])!!;
        checks::check(names_contain(names,(String)name[:length]),"Every independently copied installed family appears in the snapshot union");
    }
    char[512] previous; uint previous_length;
    for (uint i=0;i<names.family_count()!!;i++)
    {
        char[512] current; uint length=names.copy_family(i,current[..])!!;
        if (i) checks::check(text::compare_family_names((String)previous[:previous_length],(String)current[:length])<0,"Actual native copied union is strictly ordered with no duplicate adjacent names");
        previous=current; previous_length=length;
    }
    font_names_failure(&system,&registry,provider);
    checks::check(system.advance(id,20,(input::Scalar)'A')!!.width==12,"Enumeration failure preserves original native FontId/face");
    provider.release()!!; installed.release()!!; system.set_font_collection()!!;
    checks::check(checks::@fault_is(weak_provider.upgrade(),ownership::STALE_HANDLE) && dw::live_objects==baseline && names_contain(names,"GPUI-C3-TestFont"),"Copied catalog retains no native/collection/file owners after provider unset");
    text::FontNames fresh=system.all_font_names(&registry)!!;
    checks::check(fresh.family_count()!!==installed_count && !names_contain(fresh,"GPUI-C3-TestFont") && names_contain(names,"GPUI-C3-TestFont"),"New names reflect provider removal while old copied snapshot remains immutable"); fresh.release()!!;
    system.close()!!;
    checks::check(names_contain(names,"GPUI-C3-MetricFont") && checks::@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Native copied name resource remains independently readable after service closure");
    names.release()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Actual font-family enumeration and failure probes return native owners to baseline");
    io::printn("Native family names V167 passed: independent installed/custom union, regular/bold/installed deduplication, sorted copied families, late HRESULT rollback and native-free immutable snapshots after provider/service closure");
}
fn void font_addition_failure(text::TextSystem* system,text::FontRegistry* registry,text::FontFile file,text::FontId id) @noinline
{
    dw::FontCollection* source=text::font_resource(file)!!.data.state;
    dw::Object* saved=source.collection;
    void*[3] table; table[0]=(void*)&failed_collection_query;
    dw::Object shim={&table[0]}; source.collection=&shim; defer source.collection=saved;
    text::FontFile[1] files={file}; uint before=dw::live_objects; ulong epoch=system.epoch;
    checks::check(checks::@fault_is(system.add_font_files(registry,files[..]),text::TEXT_FAILED) && before==dw::live_objects && system.epoch==epoch && system.resolve_font(text::font("GPUI-C3-TestFont")!!)!!.equals(id),"Successful native base append followed by failed addition query closes partial builder/set/file pins and preserves live provider generation");
}
fn void font_loading() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::TextSystem system; system.init()!!;
    char[font_fixture::NARROW.len] borrowed;
    foreach (i,byte : font_fixture::NARROW) borrowed[i]=byte;
    text::FontBytes[1] bytes={{borrowed[..]}};
    system.add_fonts(&registry,bytes[..])!!;
    foreach (&byte : borrowed) *byte=0;
    text::Font request=text::font("GPUI-C3-TestFont")!!;
    text::FontId id=system.resolve_font(request)!!;
    checks::check(system.advance(id,20,(input::Scalar)'A')!!.width==12,"Add-font bytes are copied before return; subsequent caller storage overwrite cannot alter native face");
    text::FontSet old_owner=system.font_collection()!!;
    text::WeakFontSet old=old_owner.downgrade()!!;
    text::WeakFontFile original=text::font_set_resource(old_owner)!!.files[0].downgrade()!!;
    old_owner.release()!!;
    text::LineCache cache; cache.init(&system)!!;
    text::TextLine previous=cache.layout_line("AB",20,id)!!;
    text::WrappedLine previous_wrap=cache.layout_wrapped_line("AB",20,id,text::line_wrap(12)!!)!!;
    ulong epoch=system.epoch; uint before=dw::live_objects;
    char[3] malformed={1,2,3}; text::FontBytes[2] invalid={{font_fixture::BOLD[..]},{malformed[..]}};
    checks::check(checks::@fault_is(system.add_fonts(&registry,invalid[..]),text::INVALID_FONT_FILE) && system.epoch==epoch && system.resolve_font(request)!!.equals(id) && dw::live_objects==before,"Actual valid first byte source followed by malformed second font rolls back all native loaders/files without changing provider");
    text::FontFile file=text::font_bytes(&registry,font_fixture::BOLD[..])!!;
    font_addition_failure(&system,&registry,file,id);
    bytes[0].bytes=font_fixture::BOLD[..]; system.add_fonts(&registry,bytes[..])!!;
    checks::check(checks::@fault_is(system.font_metrics(id),text::STALE_FONT_ID) && previous.measurements()!!.width==24 && previous_wrap.plan()!!.count==2,"Successful font addition expires old IDs while existing original line/wrapper remain usable");
    text::FontId normal=system.resolve_font(request)!!;
    text::FontId heavy=system.resolve_font(text::font("GPUI-C3-TestFont",700)!!)!!;
    checks::check(system.advance(normal,20,(input::Scalar)'A')!!.width==12 && system.advance(heavy,20,(input::Scalar)'A')!!.width==18,"Native extension preserves original regular file and adds matching bold style across byte calls");
    text::TextLine current=cache.layout_line("AB",20,heavy)!!;
    checks::check(current.measurements()!!.width==36 && cache.state.current.count==1 && !cache.state.current.wrapped_count,"Font addition triggers lazy dual cache refresh and new style shaping"); current.release()!!;
    previous_wrap.release()!!; previous.release()!!;
    checks::check(checks::@fault_is(old.upgrade(),ownership::STALE_HANDLE),"New provider owns flattened file pins instead of an obsolete collection chain");
    text::FontFile retained=original.upgrade()!!; retained.release()!!;
    text::FontSet provider=system.font_collection()!!;
    checks::check(text::font_set_resource(provider)!!.count==2 && provider.has_family("GPUI-C3-TestFont")!!,"Native appended provider has exactly two independently retained constituent files"); provider.release()!!;
    bytes[0].bytes=font_fixture::METRICS[..]; system.add_fonts(&registry,bytes[..])!!;
    frame(system.select_font(text::font("GPUI-C3-MetricFont")!!)!!);
    cache.close()!!; system.set_font_collection()!!;
    checks::check(checks::@fault_is(original.upgrade(),ownership::STALE_HANDLE),"Final unsetting releases flattened original file after obsolete line/cache owners retire");
    text::FontSet installed=text::system_fonts(&registry)!!;
    uint installed_count=installed.family_count()!!;
    system.set_font_collection(installed)!!; installed.release()!!;
    text::FontFile[64] repeated; foreach (&entry : repeated) *entry=file;
    system.add_font_files(&registry,repeated[..])!!;
    provider=system.font_collection()!!;
    checks::check(provider.family_count()!!==installed_count+1 && provider.has_family("Segoe UI")!! && provider.has_family("GPUI-C3-TestFont")!! && text::font_set_resource(provider)!!.count==64,"Actual installed snapshot plus 64 file additions uses 65 private native sources while retaining installed/custom families"); provider.release()!!;
    epoch=system.epoch;
    checks::check(checks::@fault_is(system.add_fonts(&registry,bytes[..]),text::INVALID_TEXT) && system.epoch==epoch,"Actual cumulative 65th file rejects without native mutation");
    file.release()!!; system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Native byte/file additions, failed stages and flattened installed/custom sources return all tracked references to baseline");
    io::printn("Native font addition V166 passed: copied caller bytes, appended style/family matching, staged malformed/HRESULT rollback, old line/wrapper/cache/Frame lifetimes, flattened pins and installed plus 64-file extension");
}
fn void provider_failure(text::TextSystem* system,text::FontSet collection,text::FontFile file) @noinline
{
    dw::FontCollection* state=text::font_set_resource(collection)!!.data.state;
    dw::Object* saved=state.collection;
    void*[slots::IDWRITEFONTCOLLECTION_FINDFAMILYNAME+1] table;
    table[slots::IDWRITEFONTCOLLECTION_FINDFAMILYNAME]=(void*)&failed_family_lookup;
    dw::Object shim={&table[0]}; state.collection=&shim; defer state.collection=saved;
    uint count=system.state.count; uint resolutions=system.state.resolution_count; uint before=dw::live_objects;
    checks::check(checks::@fault_is(collection.has_family("GPUI-C3-TestFont"),text::TEXT_FAILED) && checks::@fault_is(system.resolve_font(text::font("Provider-Uncached-HRESULT-Probe")!!),text::TEXT_FAILED) && count==system.state.count && resolutions==system.state.resolution_count && before==dw::live_objects,"Actual collection membership HRESULT failure is not missing-family fallback and publishes neither faces nor resolutions");
    text::Font explicit_file=file.select("GPUI-C3-TestFont")!!;
    text::FontId id=system.font_id(explicit_file)!!;
    checks::check(system.advance(id,20,(input::Scalar)'A')!!.width==12 && text::file_sourced(system.get_font_for_id(id)!!),"Explicit file lookup bypasses even a failing configured native collection");
}
fn void font_provider() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile regular=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::FontFile bold=text::font_bytes(&registry,font_fixture::BOLD[..])!!;
    text::FontFile a=text::font_bytes(&registry,font_fixture::ONLY_A[..])!!;
    text::FontFile b=text::font_bytes(&registry,font_fixture::ONLY_B[..])!!;
    text::FontFile wide=text::font_bytes(&registry,font_fixture::WIDE[..])!!;
    text::FontFile metrics=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    text::FontFile[4] first_files={regular,bold,a,b}; text::FontFile[2] second_files={wide,metrics};
    text::FontSet first=text::font_set(&registry,first_files[..])!!;
    text::FontSet second=text::font_set(&registry,second_files[..])!!;
    text::WeakFontSet old_set=first.downgrade()!!;
    text::WeakFontFile old_file=regular.downgrade()!!;
    text::TextSystem system; system.init()!!;
    system.set_font_collection(first)!!;
    text::Font requested=text::font("GPUI-C3-TestFont")!!;
    text::FontId normal=system.resolve_font(requested)!!;
    text::FontId heavy=system.resolve_font(text::font("GPUI-C3-TestFont",700)!!)!!;
    checks::check(system.advance(normal,20,(input::Scalar)'A')!!.width==12 && system.advance(heavy,20,(input::Scalar)'A')!!.width==18 && text::same_font(system.select_font(requested)!!,first.select("GPUI-C3-TestFont")!!),"Native provider routes unsourced regular/bold names to aggregate faces and copies the resolved source selector");
    text::FontSet copy=system.font_collection()!!; ulong epoch=system.epoch;
    system.set_font_collection(copy)!!; copy.release()!!;
    checks::check(system.epoch==epoch && system.resolve_font(requested)!!.equals(normal),"Native same-set replacement through a cloned lease preserves cached IDs");
    text::FontId override=system.font_id(second.select("GPUI-C3-TestFont")!!)!!;
    checks::check(system.advance(override,20,(input::Scalar)'A')!!.width==18,"Explicit alternative collection takes priority over provider regular face");
    provider_failure(&system,first,regular);
    text::FontId installed=system.font_id(text::font("Segoe UI")!!)!!;
    checks::check(!text::sourced(system.get_font_for_id(installed)!!),"Confirmed native provider absence falls through to installed family");
    text::LineCache cache; cache.init(&system)!!;
    text::TextLine old_line=cache.layout_line("AB",20,normal)!!;
    text::WrappedLine old_wrap=cache.layout_wrapped_line("AB",20,normal,text::line_wrap(12)!!)!!;
    String[1] names={"GPUI-C3-OnlyB"};
    text::FontFallbacks policy=system.font_fallbacks(&registry,names[..])!!;
    text::FontId sparse=system.resolve_font(text::font("GPUI-C3-OnlyA")!!.with_fallbacks(policy)!!)!!;
    text::TextLine fallback_line=system.layout_line("AB",20,sparse)!!;
    checks::check(math::abs(fallback_line.measurements()!!.width-30)<0.01,"Named provider-aware fallback policy resolves custom sparse target from the configured set");
    system.set_font_collection(second)!!;
    checks::check(checks::@fault_is(system.font_metrics(normal),text::STALE_FONT_ID) && old_line.measurements()!!.width==24 && old_wrap.plan()!!.count==2 && math::abs(fallback_line.measurements()!!.width-30)<0.01,"Provider generation expires old IDs while original line/wrapper/fallback native layouts remain usable");
    text::FontId current=system.resolve_font(requested)!!;
    text::TextLine fresh=cache.layout_line("AB",20,current)!!;
    checks::check(fresh.measurements()!!.width==36 && cache.state.current.count==1 && !cache.state.current.wrapped_count,"Lazy line-cache epoch refresh uses replacement source and drops obsolete cache-owned originals/wrappers"); fresh.release()!!;
    first.release()!!; regular.release()!!; bold.release()!!; a.release()!!; b.release()!!;
    checks::check(checks::@fault_is(registry.close(),ownership::OWNERS_REMAIN) && text::same_set_identity(text::fallback_resource(policy)!!.list.fonts[0].source_set,old_set),"Old immutable policy retains its original collection snapshot after provider replacement");
    frame(system.select_font(text::font("GPUI-C3-MetricFont")!!)!!);
    cache.close()!!; fallback_line.release()!!; policy.release()!!;
    old_wrap.release()!!;
    checks::check(old_line.measurements()!!.width==24,"Independent old line still retains source after cache, wrapper and policy release"); old_line.release()!!;
    checks::check(checks::@fault_is(old_set.upgrade(),ownership::STALE_HANDLE) && checks::@fault_is(old_file.upgrade(),ownership::STALE_HANDLE),"Last old line release retires obsolete provider and constituent files");
    system.clear()!!; second.release()!!; wide.release()!!; metrics.release()!!;
    checks::check(system.has_font_collection()!! && system.advance(system.resolve_font(requested)!!,20,(input::Scalar)'A')!!.width==18,"Clear retains replacement provider for subsequent native resolution");
    checks::check(checks::@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Configured native provider stays explicitly owned until unset or close");
    system.set_font_collection()!!;
    checks::check(!system.has_font_collection()!! && checks::@fault_is(system.font_collection(),text::FONT_COLLECTION_UNSET),"Explicit unset clears provider and issues no borrowed dangling source");
    system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"All provider replacements, fallback snapshots and retained line references return native objects to baseline");
    io::printn("Native provider V165 passed: configured style/source priority, checked HRESULT, installed tail, fallback snapshot, cache generation, old line/wrapper/Frame and source lifetimes");
}
dw::Object* original_face;
uint index_calls,glyph_calls;
bool fail_index,fail_glyph;
uint alias_queries,alias_mode;
String alias_family="GPUI-C3-MetricFont";
fn int ui_font_query(uint action,uint size,void* output,uint flags)
{
    checks::check(action==dw::ICON_TITLE_FONT && size==dw::NativeLogFont::size && !flags && output,"System font query is the exact read-only LOGFONT request");
    alias_queries++;
    if (alias_mode==1) return 0;
    dw::NativeLogFont* info=output; *info={};
    if (alias_mode==2) return 1;
    if (alias_mode==3) { info.family[0]=0xd800; return 1; }
    if (alias_mode==4) { info.family[0]='\n'; return 1; }
    if (alias_mode==5) { foreach (&unit : info.family) *unit='A'; return 1; }
    int count=dw::to_utf16(65001,8,alias_family.ptr,(int)alias_family.len,&info.family[0],31);
    checks::check(count>0,"Alias probe family fits native LOGFONT"); return 1;
}
fn void same_pixels(text::Atlas* atlas,text::Run a,text::Run b)
{
    checks::check(a.width==b.width && a.height==b.height && a.offset_x==b.offset_x && a.offset_y==b.offset_y && a.pixel_width==b.pixel_width && a.pixel_height==b.pixel_height,"Alias and concrete selectors have identical native raster geometry");
    for (uint y=0;y<a.pixel_height;y++) for (uint x=0;x<a.pixel_width;x++)
    { checks::check(atlas.pixels[(a.y+y)*text::WIDTH+a.x+x]==atlas.pixels[(b.y+y)*text::WIDTH+b.x+x],"Every native alias coverage byte matches the independently selected concrete family"); }
}
fn void retained_depth(text::TextSystem* system,text::FontId id,uint depth) @noinline
{
    if (depth) { retained_depth(system,id,depth-1); return; }
    text::TextLine line=system.layout_line("m0m",20,id)!!; defer line.release()!!;
    checks::check(line.measurements()!!.width>49 && line.wrap_plan(22)!!.count==3,"Retained native line and cached-cluster wrapper operate at normal depth-16 stack");
}
fn int failed_collection_query(dw::Object* ignored,dw::Guid* guid,dw::Object** output)
{ *output=null; return -2147467259; }
fn void font_set_failure(text::FontRegistry* registry,text::FontFile first,text::FontFile second) @noinline
{
    dw::FontCollection* file=text::font_resource(second)!!.data.state;
    dw::Object* saved=file.collection;
    void*[3] table; table[0]=(void*)&failed_collection_query;
    dw::Object shim={&table[0]}; file.collection=&shim; defer file.collection=saved;
    text::FontFile[2] files={first,second}; uint before=dw::live_objects;
    checks::check(checks::@fault_is(text::font_set(registry,files[..]),text::TEXT_FAILED) && dw::live_objects==before,"Actual first native source append followed by injected second-source failure closes builder/factory/set references and staged file pins");
}
fn void font_sets() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontSet empty=text::font_set(&registry,{})!!;
    checks::check(empty.family_count()!!==0 && checks::@fault_is(empty.select("Missing"),text::INVALID_TEXT),"Actual empty native aggregate is a valid zero-family source"); empty.release()!!;
    text::FontFile regular=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::FontFile bold=text::font_bytes(&registry,font_fixture::BOLD[..])!!;
    text::FontFile a=text::font_bytes(&registry,font_fixture::ONLY_A[..])!!;
    text::FontFile b=text::font_bytes(&registry,font_fixture::ONLY_B[..])!!;
    text::FontFile metrics=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    font_set_failure(&registry,regular,bold);
    text::FontFile[5] files={regular,bold,a,b,metrics};
    text::FontSet collection=text::font_set(&registry,files[..])!!;
    checks::check(collection.family_count()!!==4,"Native combined set merges regular/bold files into one family and preserves three additional families");
    bool saw_test,saw_a,saw_b,saw_metrics;
    for (uint i=0;i<collection.family_count()!!;i++)
    {
        char[512] bytes; uint length=collection.copy_family(i,bytes[..])!!; String family=(String)bytes[:length];
        saw_test=saw_test || family=="GPUI-C3-TestFont"; saw_a=saw_a || family=="GPUI-C3-OnlyA";
        saw_b=saw_b || family=="GPUI-C3-OnlyB"; saw_metrics=saw_metrics || family=="GPUI-C3-MetricFont";
    }
    checks::check(saw_test && saw_a && saw_b && saw_metrics,"Native collection enumeration copies every original family name");
    text::Font normal=collection.select("GPUI-C3-TestFont")!!;
    text::Font heavy=collection.select("GPUI-C3-TestFont",700)!!;
    text::Font single=bold.select("GPUI-C3-TestFont",700)!!;
    checks::check(!text::same_font(heavy,single) && text::set_sourced(heavy) && !text::file_sourced(heavy),"Collection source identity remains distinct from an individual file selector");
    text::Font ambiguous=heavy; ambiguous.source=bold.downgrade()!!;
    checks::check(checks::@fault_is(ambiguous.canonical(),text::INVALID_TEXT),"Simultaneous live file/collection sources reject before native work");
    text::TextSystem system; system.init()!!;
    text::FontId regular_id=system.font_id(normal)!!;
    text::FontId bold_id=system.font_id(heavy)!!;
    checks::check(system.advance(regular_id,20,(input::Scalar)'A')!!.width==12 && system.advance(bold_id,20,(input::Scalar)'A')!!.width==18,"Native aggregate matches requested regular/bold faces across separate original font files");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    same_pixels(atlas,atlas.prepare("AB",20,heavy)!!,atlas.prepare("AB",20,single)!!);
    text::FontIdRun[2] runs={{1,regular_id},{1,bold_id}};
    text::TextLine mixed=system.layout_line_runs("AB",20,runs[..])!!;
    checks::check(math::abs(mixed.measurements()!!.width-30)<0.01 && math::abs(mixed.caret(1)!!.x-12)<0.01,"Retained mixed regular/bold ranges use the same aggregate source with distinct face selection"); mixed.release()!!;
    frame(collection.select("GPUI-C3-MetricFont")!!);
    text::FontSet duplicate=text::font_set(&registry,files[..])!!;
    text::FontId duplicate_id=system.font_id(duplicate.select("GPUI-C3-TestFont",700)!!)!!;
    checks::check(!duplicate_id.equals(bold_id),"Equivalent independently owned native collections have distinct checked cache identities"); duplicate.release()!!;
    text::FontSet installed=text::system_fonts(&registry)!!;
    char[512] installed_name; uint installed_length=installed.copy_family(0,installed_name[..])!!;
    checks::check(installed.family_count()!!>0 && installed_length>0,"Read-only native installed snapshot enumerates actual families without installation");
    text::FontId ui_id=system.font_id(installed.select(".SystemUIFont")!!)!!;
    checks::check(system.advance(ui_id,20,(input::Scalar)'A')!!.width>0,"Installed collection source uses the shared logical system-UI alias path"); installed.release()!!;
    text::Font[1] targets={collection.select("GPUI-C3-OnlyB")!!};
    text::FontFallbacks policy=text::font_fallback_sources(&registry,targets[..])!!;
    text::WeakFontFallbacks weak_policy=policy.downgrade()!!;
    text::WeakFontSet weak=collection.downgrade()!!;
    text::WeakFontFile weak_regular=regular.downgrade()!!;
    text::Font fallback=collection.select("GPUI-C3-OnlyA")!!.with_fallbacks(policy)!!;
    text::FontId fallback_id=system.font_id(fallback)!!;
    text::TextLine held=system.layout_line("AB",20,fallback_id)!!;
    checks::check(math::abs(held.measurements()!!.width-30)<0.01 && system.character_metrics(fallback_id,(input::Scalar)'B',20)!!.missing,"Native fallback mappings use collection targets while primary metrics stay primary");
    collection.release()!!; policy.release()!!; regular.release()!!; bold.release()!!; a.release()!!; b.release()!!; metrics.release()!!;
    system.clear()!!;
    checks::check(math::abs(held.selection_regions(1,2)!!.storage[0].width-18)<0.01 && checks::@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Retained collection layout pins aggregate, fallback and constituent files after every caller owner and font ID releases");
    held.release()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && checks::@fault_is(weak_regular.upgrade(),ownership::STALE_HANDLE) && checks::@fault_is(weak_policy.upgrade(),ownership::STALE_HANDLE) && checks::@fault_is(heavy.canonical(),ownership::STALE_HANDLE),"Final collection layout release retires all weak source/policy/file identities");
    system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Native combined/system collections, matching/raster/Frame/fallback paths and all loaders return to baseline");
    io::printn("Native font sets V164 passed: aggregate family/style matching, original bold mask equivalence, retained mixed ranges/Frame, installed aliases, set fallback and independent constituent/clear lifetimes");
}
fn void wrapped_cache() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    text::TextSystem system; system.init()!!;
    text::FontId id=system.font_id(file.select("GPUI-C3-MetricFont")!!)!!;
    text::LineCache cache; cache.init(&system)!!;
    text::LineLayoutIndex start=cache.layout_index()!!;
    text::WrappedLine narrow=cache.layout_wrapped_line("m0m",20,id,text::line_wrap(22)!!)!!;
    text::WrappedLineData* original=text::wrapped_line_resource(narrow)!!;
    text::TextLineData* shape=text::line_resource(original.original)!!;
    text::WrappedLine one=cache.layout_wrapped_line("m0m",20,id,text::line_wrap(22,1)!!)!!;
    text::WrappedLine two=cache.layout_wrapped_line("m0m",20,id,text::line_wrap(22,2)!!)!!;
    text::WrappedLine none=cache.layout_wrapped_line("m0m",20,id)!!;
    checks::check(narrow.plan()!!.count==3 && one.plan()!!.count==1 && two.plan()!!.count==2 && one.plan()!!.clamped && two.plan()!!.clamped && none.plan()!!.count==1,"Actual wrapped cache keys separate unclamped, one/two-line clamps and absent width");
    checks::check(text::line_resource(text::wrapped_line_resource(one)!!.original)!!==shape && text::line_resource(text::wrapped_line_resource(two)!!.original)!!==shape && cache.state.current.count==1,"All native width/clamp keys share the same original retained layout");
    one.release()!!; two.release()!!; none.release()!!;
    text::LineLayoutIndex end=cache.layout_index()!!;
    uint held=dw::live_objects;
    one=cache.layout_wrapped_line("m0m",20,id,text::line_wrap(22)!!)!!;
    checks::check(text::wrapped_line_resource(one)!!==original && dw::live_objects==held && cache.layout_index()!!.wrapped_position==4,"Current wrapped hit clones exact original resource without shaping or usage append"); one.release()!!;
    cache.finish_frame()!!;
    text::LineLayoutIndex current_start=cache.layout_index()!!;
    one=cache.layout_wrapped_line("m0m",20,id,text::line_wrap(22)!!)!!; one.release()!!;
    checks::check(!cache.state.current.count && cache.state.current.wrapped_count==1 && cache.layout_index()!!.position==0,"Actual wrapped previous hit does not implicitly promote its underlying cache entry");
    text::LineLayoutIndex bad=end; bad.wrapped_position++;
    checks::check(checks::@fault_is(cache.reuse_layouts(start,bad),text::INVALID_TEXT) && !cache.state.current.count,"Invalid wrapped range preflights before any native base-cache owner movement");
    cache.reuse_layouts(start,end)!!;
    checks::check(cache.state.current.count==1 && cache.state.current.wrapped_count==4 && cache.layout_index()!!.position==1 && cache.layout_index()!!.wrapped_position==5,"Dual native reuse range promotes both maps and records existing wrapped usage");
    cache.truncate_layouts(current_start)!!;
    checks::check(!cache.layout_index()!!.position && !cache.layout_index()!!.wrapped_position && cache.state.current.wrapped_count==4,"Actual dual truncation retains wrapper maps and clears both usage prefixes");
    cache.close()!!;
    cache={}; cache.init(&system)!!;
    char[65] many; foreach (&byte : many) *byte='m';
    text::TextLine base=cache.layout_line((String)many[..],20,id)!!;
    text::TextLineData* long_shape=text::line_resource(base)!!; base.release()!!;
    cache.finish_frame()!!; held=dw::live_objects;
    checks::check(checks::@fault_is(cache.layout_wrapped_line((String)many[..],20,id,text::line_wrap(1)!!),text::TEXT_FULL) && !cache.state.current.count && !cache.state.current.wrapped_count && !cache.state.current.used && !cache.state.current.wrapped_used && cache.state.previous.lines[0].system && dw::live_objects==held,"Actual wrap-plan capacity failure rolls back a prepared previous native base promotion");
    one=cache.layout_wrapped_line((String)many[..],20,id,text::line_wrap(1,64)!!)!!;
    checks::check(one.plan()!!.count==64 && text::line_resource(text::wrapped_line_resource(one)!!.original)!!==long_shape,"Successful explicit clamp publishes both cache layers over the same previously prepared original"); one.release()!!; cache.close()!!;
    cache={}; cache.init(&system)!!;
    one=cache.layout_wrapped_line("0",20,id,text::line_wrap(8)!!)!!;
    text::WeakWrappedLine cached_only=one.downgrade()!!; one.release()!!;
    file.release()!!; system.clear()!!;
    checks::check(cache.layout_index()!!.wrapped_position==0 && checks::@fault_is(cached_only.upgrade(),ownership::STALE_HANDLE) && narrow.plan()!!.count==3 && narrow.size()!!.height==60,"Dual font-epoch refresh retires cache-only wrappers while independent old wrapped source stays usable");
    narrow.release()!!; cache.close()!!; system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Native dual line cache closes all wrapper/base/source owners");
    io::printn("Native wrapped cache V163 passed: clamp-aware keys, exact shared originals, dual current/previous reuse/indices, staged plan-failure rollback and independent font-epoch ownership");
}
fn void wrapped_owners() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile metrics=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    text::TextSystem system; system.init()!!;
    text::FontId id=system.font_id(metrics.select("GPUI-C3-MetricFont")!!)!!;
    text::TextLine line=system.layout_line("m0m",20,id)!!;
    text::TextLineData* original=text::line_resource(line)!!;
    uint held=dw::live_objects;
    text::WrappedLine none=line.wrap()!!;
    text::WrappedLine narrow=line.wrap(text::line_wrap(22)!!)!!;
    text::WrappedLine wide=line.wrap(text::line_wrap(100)!!)!!;
    text::WrappedLine zero=line.wrap(text::line_wrap(0)!!)!!;
    text::WrappedLine clamped=line.wrap(text::line_wrap(22,2)!!)!!;
    checks::check(math::abs(none.width()!!-50)<0.01 && none.plan()!!.count==1 && wide.width()!!==none.width()!! && wide.plan()!!.count==1,"Native no-wrap and wide-wrap intrinsic width match the original line");
    checks::check(narrow.width()!!==22 && narrow.plan()!!.count==3 && narrow.size()!!.height==60 && narrow.size(20.5f)!!.height==61.5f && zero.width()!!==0 && zero.plan()!!.count==3,"Actual original m/zero cluster plan supplies source min-width and fractional row-count dimensions");
    checks::check(clamped.plan()!!.count==2 && clamped.plan()!!.clamped && math::abs(clamped.plan()!!.rows[1].width-30)<0.01 && clamped.size()!!.height==40,"Native line clamp preserves remaining original horizontal overflow in the final row");
    text::TextLine borrowed=narrow.unwrapped()!!;
    checks::check(text::line_resource(borrowed)!!==original && dw::live_objects==held && borrowed.snapshot()!!.count==3,"Every wrap request retains the same original native layout and copied clusters without reshaping"); borrowed.release()!!;
    text::TextLine empty=system.layout_line("",20,id)!!;
    text::WrappedLine empty_wrap=empty.wrap(text::line_wrap(0)!!)!!;
    checks::check(empty_wrap.length()!!==0 && empty_wrap.plan()!!.count==1 && empty_wrap.width()!!==0 && empty_wrap.size()!!.height==20,"Actual empty wrapped line preserves one empty row and its native height"); empty_wrap.release()!!; empty.release()!!;
    text::FontFile ligature=text::font_bytes(&registry,font_fixture::LIGATURE[..])!!;
    text::FontId liga_id=system.font_id(ligature.select("GPUI-C3-LigatureFont")!!)!!;
    text::TextLine shaped=system.layout_line("ABAB",20,liga_id)!!;
    text::WrappedLine ligatures=shaped.wrap(text::line_wrap(10)!!)!!;
    checks::check(shaped.snapshot()!!.count==2 && ligatures.plan()!!.count==2 && ligatures.plan()!!.rows[0].last==1 && ligatures.plan()!!.rows[0].width==18 && ligatures.size()!!.width==10,"Wrapped original GSUB ligatures remain whole while source intrinsic width clips overflowing glyphs"); ligatures.release()!!; shaped.release()!!;
    char[65] many; foreach (&byte : many) *byte='m';
    text::TextLine large=system.layout_line((String)many[..],20,id)!!;
    held=dw::live_objects;
    checks::check(checks::@fault_is(large.wrap(text::line_wrap(1)!!),text::TEXT_FULL) && dw::live_objects==held && large.snapshot()!!.count==65,"Wrap-row capacity failure publishes no wrapper and preserves original native layout");
    text::WrappedLine maximum=large.wrap(text::line_wrap(1,64)!!)!!;
    checks::check(maximum.plan()!!.count==64 && maximum.plan()!!.clamped && maximum.size()!!.height==1280,"Explicit native wrapper clamp reaches 64 rows without atlas allocation"); maximum.release()!!; large.release()!!;
    none.release()!!; wide.release()!!; zero.release()!!; clamped.release()!!;
    text::WeakWrappedLine weak=narrow.downgrade()!!;
    line.release()!!; metrics.release()!!; ligature.release()!!;
    uint count=system.state.count;
    checks::check(checks::@fault_is(system.close(),ownership::OWNERS_REMAIN) && system.state.count==count,"Owned native wrapper preflights service close before font state changes");
    system.clear()!!;
    checks::check(narrow.plan()!!.count==3 && narrow.size()!!.height==60 && checks::@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Wrapped child keeps original source/native geometry alive after caller and font-ID release");
    borrowed=narrow.unwrapped()!!;
    checks::check(text::line_resource(borrowed)!!==original && borrowed.caret(1)!!.x>19,"Unwrapped child upgrade after font clear still queries the exact native original"); borrowed.release()!!;
    narrow.release()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && dw::live_objects==baseline,"Final native wrapper release expires weak identity and closes original/native/source owners");
    system.close()!!; registry.close()!!;
    io::printn("Native wrapped lines V162 passed: original m/zero/ligature plans, source clipped width, clamp overflow, empty/fractional/64-row bounds, no reshaping and independent child/source lifetimes");
}
fn void frame_cache() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    text::Font font=file.select("GPUI-C3-MetricFont")!!;
    text::TextSystem system; system.init()!!;
    text::FontId id=system.font_id(font)!!;
    text::LineCache cache; cache.init(&system)!!;
    text::LineLayoutIndex start=cache.layout_index()!!;
    text::TextLine first=cache.layout_line("m0m",20,id)!!;
    text::TextLineData* original=text::line_resource(first)!!;
    text::LineLayoutIndex end=cache.layout_index()!!;
    uint held=dw::live_objects;
    text::TextLine repeat=cache.layout_line("m0m",20,id)!!;
    checks::check(text::line_resource(repeat)!!==original && dw::live_objects==held && cache.layout_index()!!.position==1,"Actual current-frame hit returns an independent owner of the exact original native layout"); repeat.release()!!;
    text::FontFile features=text::font_bytes(&registry,font_fixture::FEATURES[..])!!;
    text::Font enabled=features.select("GPUI-C3-FeatureFont")!!;
    text::FontId on=system.font_id(enabled)!!;
    text::FontId off=system.font_id(enabled.with_features(text::disable_ligatures())!!)!!;
    text::TextLine a=cache.layout_line("A",20,on)!!;
    text::TextLine b=cache.layout_line("A",20,off)!!;
    checks::check(math::abs(a.measurements()!!.width-18)<0.01 && math::abs(b.measurements()!!.width-12)<0.01 && text::line_resource(a)!!!=text::line_resource(b)!!,"Actual frame keys preserve distinct OpenType feature selectors"); a.release()!!; b.release()!!;
    text::LineLayoutIndex all=cache.layout_index()!!;
    cache.finish_frame()!!;
    text::LineLayoutIndex current_start=cache.layout_index()!!;
    repeat=cache.layout_line("m0m",20,id)!!;
    checks::check(text::line_resource(repeat)!!==original && cache.layout_index()!!.position==1,"Previous exact lookup promotes the same original native line"); repeat.release()!!;
    cache.reuse_layouts(start,all)!!;
    checks::check(cache.state.current.count==3 && cache.layout_index()!!.position==4,"Actual previous-frame range moves unused feature lines and records already promoted usage");
    cache.truncate_layouts(current_start)!!; cache.finish_frame()!!;
    repeat=cache.layout_line("m0m",20,id,text::line_options(30,1)!!)!!;
    checks::check(text::line_resource(repeat)!!!=original && math::abs(repeat.measurements()!!.width-53)<0.01 && repeat.measurements()!!.height==30,"Line options participate in actual frame cache identity"); repeat.release()!!;
    cache.close()!!;
    checks::check(first.measurements()!!.height==20 && first.caret(1)!!.x>19,"External original line remains usable after frame cache closure");
    cache={}; cache.init(&system)!!;
    text::LineLayoutIndex old=cache.layout_index()!!;
    repeat=cache.layout_line("0",20,id)!!;
    text::WeakTextLine cached_only=repeat.downgrade()!!; repeat.release()!!;
    file.release()!!; features.release()!!; system.clear()!!;
    checks::check(cache.layout_index()!!.position==0 && checks::@fault_is(cached_only.upgrade(),ownership::STALE_HANDLE) && first.caret(1)!!.x>19,"Actual lazy font-generation refresh retires cache-only layouts while external original lines remain live");
    checks::check(checks::@fault_is(cache.reuse_layouts(old,old),text::STALE_LAYOUT_INDEX) && checks::@fault_is(cache.layout_line("m0m",20,id),text::STALE_FONT_ID),"Old generation indices and font IDs reject before native frame cache access");
    text::Font borrowed=first.primary_font()!!;
    text::FontId fresh=system.font_id(borrowed)!!;
    repeat=cache.layout_line("m0m",20,fresh)!!;
    checks::check(math::abs(repeat.measurements()!!.width-50)<0.01 && text::line_resource(repeat)!!!=original,"Fresh font epoch can admit a new native layout from an independently pinned old selector"); repeat.release()!!;
    first.release()!!; cache.close()!!; system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Native frame cache releases all current/previous/returned layout and source owners");
    io::printn("Native line cache V161 passed: exact original resource reuse, features/options keys, previous range promotion/truncation, independent cache closure and font-generation lifetimes");
}
fn void retained_lines() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile metrics=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    text::Font font=metrics.select("GPUI-C3-MetricFont")!!;
    text::TextSystem system; system.init()!!;
    text::FontId id=system.font_id(font)!!;
    retained_depth(&system,id,16);
    text::LineOptions options=text::line_options(30,1)!!;
    char[3] source={'m','0','m'};
    text::TextLine line=system.layout_line((String)source[..],20,id,options)!!;
    source[0]='0';
    text::TextLineData* data=text::line_resource(line)!!;
    void* original=data.layout.state; uint held=dw::live_objects;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::ShapedLine independent=atlas.shape("m0m",20,font,options)!!;
    text::ShapedLine copied=line.snapshot()!!;
    checks::check(copied.width==independent.width && copied.height==independent.height && copied.count==independent.count && (String)copied.storage[:copied.length]=="m0m","Retained original native clusters match independent scoped shaping and copied source survives caller mutation");
    foreach (i,cluster : copied.clusters[:copied.count])
    { checks::check(cluster.start==independent.clusters[i].start && cluster.end==independent.clusters[i].end && cluster.x==independent.clusters[i].x && cluster.width==independent.clusters[i].width,"Each retained cluster preserves original native positions and UTF8 boundaries"); }
    text::LineMeasurements measurement=line.measurements()!!;
    checks::check(math::abs(measurement.width-53)<0.01 && measurement.height==30 && line.caret(1)!!.x==atlas.caret("m0m",20,1,font,options)!!.x && line.hit_text(15,0)!!.offset==atlas.hit_text("m0m",20,15,0,font,options)!!.offset,"Retained configured metrics/caret/hit match independent actual native queries");
    text::Regions regions=line.selection_regions(1,2)!!;
    text::Regions expected=atlas.selection_regions("m0m",20,1,2,font,options)!!;
    checks::check(regions.count==expected.count && regions.count==1 && regions.storage[0].width==expected.storage[0].width && line.wrap_plan(22)!!.count==3,"Retained selection and original-cluster wrap reuse agree with native geometry");
    checks::check(data.layout.state==original && dw::live_objects==held,"Repeated retained geometry/snapshot/wrap queries preserve the same native layout and tracked owner count");
    char[3] output; uint length=line.copy_text(output[..])!!;
    checks::check(length==3 && (String)output[..]=="m0m","Retained line returns copied exact source");
    text::FontFile features=text::font_bytes(&registry,font_fixture::FEATURES[..])!!;
    text::Font enabled=features.select("GPUI-C3-FeatureFont")!!;
    text::Font disabled=enabled.with_features(text::disable_ligatures())!!;
    text::FontId enabled_id=system.font_id(enabled)!!;
    text::FontId disabled_id=system.font_id(disabled)!!;
    text::FontIdRun[2] runs={{1,disabled_id},{1,enabled_id}};
    text::TextLine mixed=system.layout_line_runs("AA",20,runs[..])!!;
    checks::check(math::abs(mixed.measurements()!!.width-30)<0.01 && math::abs(mixed.caret(1)!!.x-12)<0.01 && mixed.fonts()!!.count==2,"Typed font-ID runs retain original mixed OpenType feature shaping"); mixed.release()!!;
    text::TextLine empty=system.layout_line("",20,id)!!;
    checks::check(empty.snapshot()!!.count==0 && !empty.copy_text({})!! && empty.caret(0)!!.x==0 && empty.fonts()!!.count==0,"Explicit empty-font line retains native empty geometry and no fabricated run"); empty.release()!!;
    empty=system.layout_line_runs("",20,{},{},id)!!;
    checks::check(empty.measurements()!!.width==0 && empty.primary_font()!!.length==font.length,"Typed-run empty layout uses the explicit empty-font ID"); empty.release()!!;
    text::TextLine unicode=system.layout_line("A😀B",20,id)!!;
    checks::check(checks::@fault_is(unicode.caret(2),text::INVALID_TEXT) && unicode.caret(5)!!.height>0 && unicode.selection_regions(1,5)!!.count>0,"Native retained layout preserves supplementary UTF8 boundaries and rejects a split scalar"); unicode.release()!!;
    text::FontIdRun[1] invalid={{2,id}};
    checks::check(checks::@fault_is(system.layout_line_runs("A",20,invalid[..]),text::INVALID_TEXT) && checks::@fault_is(system.layout_line("A\nB",20,id),text::INVALID_TEXT),"Invalid typed-run coverage and hard lines reject before native owner admission");
    text::TextLine[] clones=mem::new_array(text::TextLine,text::LINE_LEASE_CAPACITY-1); defer mem::free(clones); foreach (&entry : clones) *entry=line.clone()!!;
    held=dw::live_objects;
    checks::check(checks::@fault_is(system.layout_line("m",20,id),ownership::CAPACITY) && dw::live_objects==held && line.measurements()!!.width==measurement.width,"Actual successful native staging followed by line lease exhaustion rolls back every tracked owner");
    foreach (&entry : clones) entry.release()!!;
    text::FontFile primary=text::font_bytes(&registry,font_fixture::ONLY_A[..])!!;
    text::FontFile target=text::font_bytes(&registry,font_fixture::ONLY_B[..])!!;
    text::Font[1] targets={target.select("GPUI-C3-OnlyB")!!};
    text::FontFallbacks policy=text::font_fallback_sources(&registry,targets[..])!!;
    text::WeakFontFallbacks weak_policy=policy.downgrade()!!;
    text::WeakFontFile weak_metrics=metrics.downgrade()!!;
    text::Font selected=primary.select("GPUI-C3-OnlyA")!!.with_fallbacks(policy)!!;
    text::FontId fallback_id=system.font_id(selected)!!;
    text::TextLine fallback=system.layout_line("AB",20,fallback_id)!!;
    policy.release()!!; target.release()!!; primary.release()!!; features.release()!!; metrics.release()!!;
    uint count=system.state.count;
    checks::check(checks::@fault_is(system.close(),ownership::OWNERS_REMAIN) && system.state.count==count && system.font_metrics(id)!!.units_per_em==1000,"Live retained native lines reject service close atomically");
    text::WeakTextLine weak_line=line.downgrade()!!;
    system.clear()!!;
    checks::check(checks::@fault_is(system.font_metrics(id),text::STALE_FONT_ID) && line.measurements()!!.width==measurement.width && line.caret(1)!!.x>20 && math::abs(fallback.measurements()!!.width-30)<0.01 && math::abs(fallback.selection_regions(1,2)!!.storage[0].width-18)<0.01,"Retained native lines preserve original metrics/features/fallback geometry after every caller source owner and font ID is released");
    text::Font copied_font=line.primary_font()!!;
    (void)copied_font.canonical()!!;
    checks::check(checks::@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Independent retained line source and policy pins keep parent registry alive after font clear");
    line.release()!!; fallback.release()!!;
    checks::check(checks::@fault_is(weak_line.upgrade(),ownership::STALE_HANDLE) && checks::@fault_is(weak_policy.upgrade(),ownership::STALE_HANDLE) && checks::@fault_is(weak_metrics.upgrade(),ownership::STALE_HANDLE),"Final line releases retire weak line, source and policy identities");
    checks::check(checks::@fault_is(copied_font.canonical(),ownership::STALE_HANDLE) && dw::live_objects==baseline,"Borrowed selector expires after final retained line release and all tracked native owners close");
    system.close()!!; registry.close()!!;
    io::printn("Native retained lines V160 passed: original clusters/geometry reuse, typed feature runs, empty/supplementary input, depth16, late lease rollback, independent clear lifetimes and atomic close");
}
fn void aliases() @noinline
{
    uint baseline=dw::live_objects;
    dw::UiFamilySnapshot saved=dw::ui_family_snapshot;
    dw::SystemFontQuery saved_query=dw::system_font_query;
    defer { dw::ui_family_snapshot=saved; dw::system_font_query=saved_query; }
    text::Font actual_system=dw::read_system_ui_font();
    text::TextSystem actual; actual.init()!!;
    text::FontId alias_id=actual.font_id(text::font(".SystemUIFont")!!)!!;
    text::FontId direct_id=actual.font_id(actual_system)!!;
    checks::check(actual.font_metrics(alias_id)!!.units_per_em==actual.font_metrics(direct_id)!!.units_per_em && actual.advance(alias_id,20,(input::Scalar)'A')!!.width==actual.advance(direct_id,20,(input::Scalar)'A')!!.width,"Actual Windows UI family query selects the same face metrics as its concrete installed name");
    actual.close()!!;
    dw::system_font_query=&ui_font_query;
    for (uint mode=1;mode<=4;mode++)
    {
        alias_mode=mode; alias_queries=0; dw::ui_family_snapshot={};
        checks::check(dw::system_ui_family()=="Segoe UI" && dw::system_ui_family()=="Segoe UI" && alias_queries==1,"Failed, empty, malformed UTF16 or control UI family falls back to a copied stable Segoe UI snapshot");
    }
    alias_mode=5; dw::ui_family_snapshot={};
    checks::check(dw::system_ui_family()=="AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","Full 32-unit native family is bounded and does not require a terminator beyond the field");
    alias_mode=0; alias_family="Ω Font"; dw::ui_family_snapshot={};
    checks::check(dw::system_ui_family()=="Ω Font","Valid native Unicode family converts to copied UTF8 without replacement");
    alias_family="GPUI-C3-MetricFont"; alias_queries=0; dw::ui_family_snapshot={};
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    text::Font aliased=file.select(".SystemUIFont")!!;
    text::Font concrete=file.select("GPUI-C3-MetricFont")!!;
    text::TextSystem system; system.init()!!;
    text::FontId id=system.resolve_font(aliased)!!;
    text::Font logical=system.get_font_for_id(id)!!;
    checks::check((String)logical.storage[:logical.length]==".SystemUIFont" && system.em_advance(id,20)!!==20 && system.em_width(id,20)!!==18,"Private alias expansion preserves logical selector identity and original primary glyph metrics");
    checks::check(system.layout_width(id,20,(input::Scalar)'m')!!==20,"Alias native layout width agrees with the retained concrete primary face");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    same_pixels(atlas,atlas.prepare("m0m",20,aliased)!!,atlas.prepare("m0m",20,concrete)!!);
    text::FontRun[2] mixed={{1,concrete},{1,aliased}};
    same_pixels(atlas,atlas.prepare_runs("m0",20,mixed[..])!!,atlas.prepare("m0",20,concrete)!!);
    checks::check(atlas.caret_runs("m0",20,1,mixed[..])!!.x==20,"Per-range alias application agrees with native caret geometry");
    frame(aliased);
    checks::check(alias_queries==1,"File membership, native face, whole/range layout, metrics and Frame share one copied UI family snapshot");
    system.close()!!; file.release()!!; registry.close()!!;
    alias_family="GPUI-C3-OnlyB"; alias_queries=0; dw::ui_family_snapshot={};
    text::FontRegistry fallbacks; fallbacks.init()!!;
    text::FontFile primary=text::font_bytes(&fallbacks,font_fixture::ONLY_A[..])!!;
    text::FontFile target=text::font_bytes(&fallbacks,font_fixture::ONLY_B[..])!!;
    text::Font[1] targets={target.select(".SystemUIFont")!!};
    text::FontFallbacks policy=text::font_fallback_sources(&fallbacks,targets[..])!!;
    text::Font selected=primary.select("GPUI-C3-OnlyA")!!.with_fallbacks(policy)!!;
    checks::check(atlas.measure("AB",20,selected)!!.width==30 && alias_queries==1,"Per-character fallback coverage and mapping use the same concrete alias family");
    policy.release()!!; target.release()!!; primary.release()!!; fallbacks.close()!!;
    checks::check(dw::live_objects==baseline,"Alias selection and failure probes leave no tracked native owners");
    io::printn("Native font aliases V159 passed: actual read-only Windows query, strict snapshot fallback, Unicode/bounds, original masks/ranges/Frame, fallback mapping and cleanup");
}
fn int failed_family_lookup(dw::Object* ignored,ushort* name,uint* index,int* exists)
{ *index=0; *exists=0; return -2147467259; }
fn int indices(dw::Object* ignored,uint* scalars,uint count,ushort* output)
{
    index_calls++;
    if (fail_index) return -2147467259;
    return ((dw::GlyphIndex)original_face.table[slots::IDWRITEFONTFACE_GETGLYPHINDICES])(original_face,scalars,count,output);
}
fn int glyph_metrics(dw::Object* ignored,ushort* glyphs,uint count,dw::NativeGlyphMetrics* output,int sideways)
{
    glyph_calls++;
    if (fail_glyph) return -2147467259;
    return ((dw::ReadGlyphMetrics)original_face.table[slots::IDWRITEFONTFACE_GETDESIGNGLYPHMETRICS])(original_face,glyphs,count,output,sideways);
}
fn void native_cache(text::TextSystem* system,text::FontId id) @noinline
{
    dw::NativeFace* stored=system.state.fonts[id.index].face.state;
    original_face=stored.face; defer original_face=null;
    void*[slots::IDWRITEFONTFACE_GETGLYPHINDICES+1] table;
    table[slots::IDWRITEFONTFACE_GETGLYPHINDICES]=(void*)&indices;
    table[slots::IDWRITEFONTFACE_GETDESIGNGLYPHMETRICS]=(void*)&glyph_metrics;
    dw::Object shim={&table[0]}; stored.face=&shim; defer stored.face=original_face;
    index_calls=0; glyph_calls=0; fail_index=false; fail_glyph=false;
    text::GlyphId a=system.glyph_for_char(id,(input::Scalar)'A')!!;
    checks::check(system.glyph_for_char(id,(input::Scalar)'A')!!.equals(a) && index_calls==1,"Actual native scalar mapping runs once and cache reuses its copied index");
    checks::check(system.glyph_metrics(a,20)!!.advance_x==12 && system.glyph_metrics(a,10)!!.advance_x==6 && glyph_calls==1,"Actual native design metrics run once and support multiple scales");
    uint count=system.state.fonts[id.index].scalar_count; fail_index=true;
    checks::check(checks::@fault_is(system.glyph_for_char(id,(input::Scalar)'Z'),text::TEXT_FAILED) && system.state.fonts[id.index].scalar_count==count,"Actual native scalar failure publishes no mapping cache entry");
    fail_index=false;
    text::GlyphId b=system.glyph_for_char(id,(input::Scalar)'B')!!; fail_glyph=true;
    count=system.state.fonts[id.index].glyph_cache_count;
    checks::check(checks::@fault_is(system.glyph_metrics(b,20),text::TEXT_FAILED) && system.state.fonts[id.index].glyph_cache_count==count,"Actual native design metric failure publishes no failed glyph entry");
    fail_glyph=false;
}
fn void frame(text::Font font) @noinline
{
    gpui::App app; app.init()!!; defer app.close()!!;
    el::Tree tree; tree.init(&app)!!; defer tree.close()!!;
    tree.@frame({0,0,22,80},el::box((el::Key)1,0).column(0,0);el::Frame build)
    {
        el::Node node=build.add(build.root()!!,el::box((el::Key)2,0).height(el::content()).shaped_label("m0m",20,ui::rgb(0xffffff)).font(font).text_wrap().line_height(20))!!;
        build.layout()!!;
        checks::check(build.bounds(node)!!.height==60,"Copied service selector renders original em/ch advances through normal responsive Frames");
        build.prepaint()!!; build.paint()!!; build.commit()!!;
    }!!;
    checks::check(tree.quads()!!.len>0,"Service-backed borrowed selector reaches committed ordinary text paint");
}
fn void resolution() @noinline
{
    uint baseline=dw::live_objects;
    text::TextSystem system; system.init()!!;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile metrics=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    text::Font selected=metrics.select("GPUI-C3-MetricFont")!!;
    text::Font missing=text::font("GPUI-C3-Missing-In-Collection")!!; missing.source=selected.source;
    dw::NativeFace probe; bool absent;
    checks::check(!probe.open(missing,&absent) && absent,"Real native family lookup distinguishes successful confirmed absence"); probe.close();
    checks::check(probe.open(selected,&absent) && !absent,"Real successful native face resets the missing-family output"); probe.close();
    void*[slots::IDWRITEFONTCOLLECTION_FINDFAMILYNAME+1] lookup_table;
    lookup_table[slots::IDWRITEFONTCOLLECTION_FINDFAMILYNAME]=(void*)&failed_family_lookup;
    dw::Object collection_shim={&lookup_table[0]}; ushort[1] empty_name;
    absent=true;
    checks::check(!dw::lookup_family(&collection_shim,&empty_name[0],&absent) && !absent,"Native failed HRESULT is not classified as absence even when exists output is zero");
    text::Font[2] candidates={missing,selected}; system.set_primary_fallbacks(candidates[..])!!;
    text::Font requested=text::font("GPUI-C3-Missing-Requested-Primary-837",700,text::Slant.ITALIC)!!;
    text::FontId id=system.resolve_font(requested)!!;
    uint before=dw::live_objects;
    checks::check(system.resolve_font(requested)!!.equals(id) && dw::live_objects==before && text::same_font(system.get_font_for_id(id)!!,selected),"Native resolved hit returns the actual regular bundled selector without reopening its face");
    checks::check(system.em_advance(id,20)!!==20 && system.ch_advance(id,20)!!==10,"Resolved actual face feeds retained metric queries");
    frame(system.get_font_for_id(id)!!);
    text::FontId direct=system.font_id(selected)!!;
    checks::check(direct.equals(id) && system.resolve_font(missing)!!.equals(id) && checks::@fault_is(text::direct_candidate(&system,missing),text::FONT_NOT_FOUND),"Native direct and resolved FontIds share the face while cached fallback remains ineligible as a direct candidate");
    system.set_primary_fallbacks({})!!;
    checks::check(checks::@fault_is(system.resolve_font(requested),text::FONT_NOT_FOUND) && system.em_advance(id,20)!!==20,"Native empty-stack failure leaves previously issued actual FontId valid");
    system.clear()!!; metrics.release()!!;
    text::FontFile primary=text::font_bytes(&registry,font_fixture::ONLY_A[..])!!;
    text::FontFile target=text::font_bytes(&registry,font_fixture::ONLY_B[..])!!;
    text::Font[1] targets={target.select("GPUI-C3-OnlyB")!!};
    text::FontFallbacks policy=text::font_fallback_sources(&registry,targets[..])!!;
    text::WeakFontFallbacks weak_policy=policy.downgrade()!!;
    text::WeakFontFile weak_primary=primary.downgrade()!!;
    text::Font[1] stack={primary.select("GPUI-C3-OnlyA")!!.with_fallbacks(policy)!!};
    system.set_primary_fallbacks(stack[..])!!;
    policy.release()!!; target.release()!!; primary.release()!!;
    checks::check(checks::@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Native configured stack explicitly pins primary file and per-character fallback policy before resolution");
    id=system.resolve_font(requested)!!;
    checks::check(system.character_metrics(id,(input::Scalar)'B',20)!!.missing && system.layout_width(id,20,(input::Scalar)'B')!!==18,"Resolved primary stack preserves separate per-character native fallback behavior");
    system.clear()!!;
    checks::check(system.primary_fallback_count()!!==1 && system.resolve_font(requested)!!.epoch!=id.epoch,"Native clear keeps stack owners while expiring prior face and resolution epochs");
    text::FontFile doomed=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    text::Font stale=text::font("GPUI-C3-Does-Not-Exist")!!; stale.source=doomed.downgrade()!!;
    (void)system.resolve_font(stale)!!; doomed.release()!!;
    checks::check(checks::@fault_is(system.resolve_font(stale),ownership::STALE_HANDLE),"Actual cached fallback validates expired requested source before returning an ID");
    system.clear()!!; system.set_primary_fallbacks({})!!;
    checks::check(checks::@fault_is(weak_policy.upgrade(),ownership::STALE_HANDLE) && checks::@fault_is(weak_primary.upgrade(),ownership::STALE_HANDLE),"Clearing faces then replacing stack closes final native source/policy pins");
    system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Native primary resolution returns every tracked owner to baseline");
    io::printn("Native primary resolution V158 passed: confirmed absence, actual selector/metrics/Frame, direct versus fallback cache, source/policy pins and cleanup");
}
fn void run() @noinline
{
    wrapped_geometry();
    retained_paint();
    font_names();
    font_loading();
    font_provider();
    font_sets();
    wrapped_cache();
    wrapped_owners();
    frame_cache();
    retained_lines();
    aliases();
    resolution();
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    text::Font font=file.select("GPUI-C3-MetricFont")!!;
    text::TextSystem system; system.init()!!;
    uint before=dw::live_objects;
    text::FontId id=system.font_id(font)!!;
    checks::check(dw::live_objects==before+1 && system.font_id(font)!!.equals(id) && dw::live_objects==before+1,"Retained service owns one scoped native face; exact font hits allocate none");
    text::FontMetrics metrics=system.font_metrics(id)!!;
    checks::check(metrics.units_per_em==1000 && metrics.bounding_box.x==50 && metrics.bounding_box.width==900 && system.ascent(id,20)!!==16 && system.descent(id,20)!!==-4 && system.line_gap(id,20)!!==0,"Actual original font metrics cache preserves design box and signed scaling");
    checks::check(system.cap_height(id,20)!!==14 && system.x_height(id,20)!!==10 && system.underline_position(id,20)!!==-2 && system.underline_thickness(id,20)!!==1,"Retained native cap/x/underline fields match original explicit OS/2 v2 font data");
    checks::check(system.em_width(id,20)!!==18 && system.em_advance(id,20)!!==20 && system.ch_width(id,20)!!==8 && system.ch_advance(id,20)!!==10,"Actual m/zero contours distinguish em/ch bounds from ideal advances");
    checks::check(math::abs(system.em_width(id,15.5f)!!-13.95f)<0.00001f && system.em_advance(id,15.5f)!!==15.5f,"Actual design glyph cache preserves fractional helper sizes");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::GlyphMeasurements legacy=atlas.character_metrics((input::Scalar)'m',20,font)!!;
    text::GlyphId m=system.glyph_for_char(id,(input::Scalar)'m')!!;
    text::GlyphMeasurements retained=system.glyph_metrics(m,20)!!;
    checks::check(retained.glyph_index==5 && retained.advance_x==legacy.advance_x && retained.bounds.x==legacy.bounds.x && retained.bounds.y==legacy.bounds.y && retained.bounds.width==legacy.bounds.width && retained.bounds.height==legacy.bounds.height,"Retained typed glyph output matches existing independent scoped native primary query");
    native_cache(&system,id);
    checks::check(checks::@fault_is(system.glyph_for_char(id,(input::Scalar)0x1f600),text::MISSING_GLYPH) && system.character_metrics(id,(input::Scalar)0x1f600,20)!!.missing,"Actual missing primary glyph is explicit, with optional .notdef diagnostics");
    text::GlyphId invalid={id,6};
    checks::check(checks::@fault_is(system.glyph_metrics(invalid,20),text::INVALID_GLYPH_ID),"Real six-glyph face rejects a forged out-of-range glyph before native call");
    uint count=system.state.count; before=dw::live_objects;
    checks::check(checks::@fault_is(system.font_id(text::font("GPUI-C3-ABSENT-SERVICE-FAMILY-91")!!),text::TEXT_FAILED) && system.state.count==count && dw::live_objects==before,"Missing native primary admission closes scoped factory/collection without publishing a FontId");
    text::FontFile features=text::font_bytes(&registry,font_fixture::FEATURES[..])!!;
    text::Font selected=features.select("GPUI-C3-FeatureFont")!!;
    text::FontId enabled=system.font_id(selected)!!;
    text::FontId disabled=system.font_id(selected.with_features(text::disable_ligatures())!!)!!;
    checks::check(!enabled.equals(disabled) && system.advance(enabled,20,(input::Scalar)'A')!!.width==12 && system.layout_width(enabled,20,(input::Scalar)'A')!!==18 && system.layout_width(disabled,20,(input::Scalar)'A')!!==12,"Primary ideal metrics remain separate from actual OpenType-shaped width and feature-specific identity");
    text::FontFile primary=text::font_bytes(&registry,font_fixture::ONLY_A[..])!!;
    text::FontFile target=text::font_bytes(&registry,font_fixture::ONLY_B[..])!!;
    text::Font[1] families={target.select("GPUI-C3-OnlyB")!!};
    text::FontFallbacks policy=text::font_fallback_sources(&registry,families[..])!!;
    text::Font fallback=primary.select("GPUI-C3-OnlyA")!!.with_fallbacks(policy)!!;
    text::FontId fallback_id=system.font_id(fallback)!!;
    policy.release()!!; target.release()!!; primary.release()!!; features.release()!!; file.release()!!;
    checks::check(system.character_metrics(fallback_id,(input::Scalar)'B',20)!!.missing && system.layout_width(fallback_id,20,(input::Scalar)'B')!!==18,"Retained policy/primary pins outlive every caller file/policy owner and preserve shaped fallback");
    text::Font borrowed=system.get_font_for_id(id)!!;
    frame(borrowed);
    checks::check(checks::@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Registry closure observes explicit service pins");
    system.clear()!!;
    checks::check(checks::@fault_is(system.glyph_metrics(m,20),text::STALE_FONT_ID) && checks::@fault_is(borrowed.canonical(),ownership::STALE_HANDLE) && dw::live_objects==baseline,"Clear expires IDs, closes faces before pins and retires all now-unowned source resources");
    system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline && !atlas.count && !atlas.string_count && atlas.x==1,"Retained metrics/shaping queries never publish atlas pixels or leak tracked native owners");
    io::printn("Native text service V157 passed: retained face/cache counts and failures, original m/zero fractional metrics, typed glyphs, features/fallback shaping, borrowed Frame selectors and explicit clear/owner cleanup");
}

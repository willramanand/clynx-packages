// Original independent DirectWrite retained-glyph regression probes. Fixture
// outlines are authored by this project; selected shaping contracts are from
// Zed Industries' GPUI (Apache-2.0), see docs/third-party-notices.md.
module native_shaped_glyph_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public, font_fixture, fallback_checks, ownership, std::math, std::io;
alias dw=module platform::windows::dwrite;
alias checks=module fallback_checks;

dw::Object* original;
uint draws,draw_mode,callback_calls;
dw::Glyphs forwarded_glyphs;

// A native Draw implementation may ignore an individual callback's HRESULT.
// The retained collector must latch its own failure and discard staged refs.
fn int intercepted_glyphs(dw::Callback* callback,void* context,float x,float y,uint measuring,dw::GlyphRun* run,void* description,dw::Object* effect)
{
    callback_calls++;
    if (draw_mode==4)
    {
        for (uint i=0;i<=text::SHAPED_RUN_LIMIT;i++)
        { (void)forwarded_glyphs(callback,context,x,y,measuring,run,description,effect); }
    }
    else
    {
        (void)forwarded_glyphs(callback,context,x,y,measuring,run,description,effect);
        dw::GlyphRun invalid=*run; invalid.size=0;
        (void)forwarded_glyphs(callback,context,x,y,measuring,&invalid,description,effect);
    }
    return 0;
}
fn int observed_draw(dw::Object* ignored,void* context,dw::Callback* callback,float x,float y)
{
    draws++;
    if (draw_mode==1) return -2147467259;
    dw::CallbackTable table=*callback.table; dw::CallbackTable* saved=callback.table;
    if (draw_mode>=3)
    {
        forwarded_glyphs=table.glyphs; table.glyphs=&intercepted_glyphs;
        callback.table=&table;
    }
    int status=((dw::Draw)original.table[slots::IDWRITETEXTLAYOUT_DRAW])(original,context,callback,x,y);
    callback.table=saved;
    return draw_mode==2 ? -2147467259 : status;
}
fn void capture_failures(text::TextLine line) @noinline
{
    dw::Layout* native=text::line_resource(line)!!.layout.state;
    dw::Object* saved=native.layout; original=saved;
    void*[slots::IDWRITETEXTLAYOUT_DRAW+1] table;
    table[slots::IDWRITETEXTLAYOUT_DRAW]=(void*)&observed_draw;
    dw::Object shim={&table[0]}; native.layout=&shim;
    defer { native.layout=saved; original=null; draw_mode=0; }
    uint baseline=dw::live_objects; draws=0; callback_calls=0;
    for (uint mode=1;mode<=4;mode++)
    {
        draw_mode=mode;
        checks::check(checks::@fault_is(line.shaped_counts(),mode==4 ? text::TEXT_FULL : text::TEXT_FAILED),"Original Draw HRESULT, ignored callback failure and bounded run overflow remain retryable");
        checks::check(dw::live_objects==baseline,"Failed original-layout capture retires every staged physical-face reference");
    }
    checks::check(callback_calls>=2 && draws==4,"Failure probes actually reach original Draw callbacks after staged capture");
    draw_mode=0;
    text::ShapedCounts counts=line.shaped_counts()!!;
    checks::check(counts.fonts==1 && counts.runs==1 && counts.glyphs==3 && draws==5 && dw::live_objects>baseline,"Successful retry publishes one complete physical-font snapshot from the original Draw");
    uint retained=dw::live_objects;
    (void)line.shaped_counts()!!;
    text::ShapedRun[2] runs; text::ShapedGlyph[4] glyphs;
    checks::check(line.copy_shaped_runs(0,runs[..])!!==1 && line.copy_shaped_glyphs(0,glyphs[..])!!==3 && draws==5 && dw::live_objects==retained,"Repeated counts and chunk copies reuse the captured data without another Draw or native owner");
}

// Read the original native callback stream independently of the facade. This
// oracle copies native cluster maps and design metrics before callbacks return.
struct OracleGlyph { uint id,index; float x,y; dw::Object* face; float size; bool is_emoji; }
struct OracleRun { uint first,count; float size; bool rtl; }
OracleGlyph[text::SHAPED_GLYPH_LIMIT] oracle_glyphs;
OracleRun[text::SHAPED_RUN_LIMIT] oracle_runs;
uint oracle_count,oracle_run_count;
String oracle_text;
float oracle_baseline;
bool oracle_raster;
dw::Object* oracle_factory;
char[32768] oracle_mask,replayed_mask;
fn bool singleton_color_oracle(dw::Object* face,ushort glyph)
{
    dw::Object* factory; dw::Object* enumerator;
    defer { dw::release(&enumerator); dw::release(&factory); }
    int status=((dw::QueryObject)oracle_factory.table[0])(oracle_factory,&dw::factory4_guid,&factory);
    checks::check(dw::acquired(status,factory),"Independent emoji oracle opens the native color factory without a Face4 image-format query");
    float advance=0; dw::GlyphOffset offset;
    dw::GlyphRun singleton={.face=face,.size=14,.count=1,.indices=&glyph,.advances=&advance,.offsets=&offset};
    status=((dw::TranslateColor)factory.table[slots::IDWRITEFACTORY4_TRANSLATECOLORGLYPHRUN])(factory,{0,0},&singleton,null,4|8|16|32|128,0,null,0,&enumerator);
    bool opened=dw::acquired(status,enumerator);
    checks::check(status==dw::COLOR_ABSENT || opened,"Independent emoji oracle returns a native singleton translation or NOCOLOR");
    return status>=0;
}
fn uint byte_for_unit(uint unit)
{
    uint byte=0; uint units=0;
    while (units<unit && byte<oracle_text.len)
    {
        char first=oracle_text[byte];
        units+=first>=0xf0 ? 2 : 1;
        byte+=first<0x80 ? 1 : first<0xe0 ? 2 : first<0xf0 ? 3 : 4;
    }
    checks::check(units==unit && byte<oracle_text.len,"Native cluster starts map to original leading UTF8 bytes");
    return byte;
}
fn int oracle_callback(dw::Callback* callback,void* ignored,float x,float y,uint measuring,dw::GlyphRun* run,void* raw,dw::Object* effect)
{
    dw::GlyphDescription* description=raw;
    checks::check(run && description && description.clusters && run.count && oracle_run_count<text::SHAPED_RUN_LIMIT && run.count<=text::SHAPED_GLYPH_LIMIT-oracle_count,"Independent original Draw callback has bounded native glyph data");
    text::FontMetrics metrics;
    checks::check(dw::face_metrics(run.face,&metrics),"Independent original physical face exposes valid design metrics");
    dw::Object* face3; defer dw::release(&face3);
    int face_status=((dw::QueryObject)run.face.table[0])(run.face,&dw::font_face3_guid,&face3);
    checks::check(dw::acquired(face_status,face3),"Independent emoji oracle obtains the physical Face3");
    bool color_font=((dw::ReadFaceBool)face3.table[slots::IDWRITEFONTFACE2_ISCOLORFONT])(face3)!=0;
    bool rtl=(run.bidi&1)!=0;
    if (oracle_raster)
    {
        dw::Callback raster={.factory=oracle_factory,.bitmap=&oracle_mask[0],.width=256,.height=128};
        checks::check(dw::analyse_glyphs(&raster,x+32,y+32,measuring,run)>=0,"Independent raw RTL run rasterizes at its original native baseline");
    }
    oracle_runs[oracle_run_count++]={oracle_count,run.count,run.size,rtl};
    float pen=0;
    for (uint i=0;i<run.count;i++)
    {
        uint cluster=0; bool found=false;
        // Multi-glyph clusters inherit the nearest preceding glyph boundary.
        uint boundary=0;
        for (uint j=0;j<description.length;j++)
        {
            uint start=description.clusters[j];
            if (start<=i && (!found || start>boundary)) { boundary=start; cluster=j; found=true; }
        }
        checks::check(found,"Each emitted native glyph belongs to an original cluster");
        dw::NativeGlyphMetrics design; ushort id=run.indices[i];
        checks::check(((dw::ReadGlyphMetrics)run.face.table[slots::IDWRITEFONTFACE_GETDESIGNGLYPHMETRICS])(run.face,&id,1,&design,0)>=0,"Independent callback reads the actual emitted glyph's physical-face advance");
        dw::GlyphOffset offset; if (run.offsets) offset=((dw::GlyphOffset*)run.offsets)[i];
        float origin=rtl ? x-pen-offset.advance-(float)design.advance_width*run.size/(float)metrics.units_per_em : x+pen+offset.advance;
        dw::Object* held;
        if (oracle_raster)
        { held=run.face; (void)((dw::AddRef)held.table[1])(held); dw::live_objects++; }
        bool is_emoji=color_font && singleton_color_oracle(face3,id);
        oracle_glyphs[oracle_count++]={id,byte_for_unit(description.position+cluster),origin,y-oracle_baseline-offset.ascender,held,run.size,is_emoji};
        pen+=run.advances[i];
    }
    return 0;
}
fn void original_oracle(text::TextLine line,bool raster=false) @noinline
{
    text::TextLineData* data=text::line_resource(line)!!;
    dw::Layout* native=data.layout.state;
    oracle_count=0; oracle_run_count=0; oracle_text=(String)data.storage[:data.length]; oracle_baseline=native.baseline;
    oracle_raster=raster; oracle_factory=native.factory;
    if (raster) { foreach (&byte : oracle_mask) *byte=0; foreach (&byte : replayed_mask) *byte=0; }
    dw::CallbackTable table=dw::callback_table; table.glyphs=&oracle_callback;
    dw::Callback callback={.table=&table,.refs=1,.active=true};
    uint baseline=dw::live_objects;
    checks::check(((dw::Draw)native.layout.table[slots::IDWRITETEXTLAYOUT_DRAW])(native.layout,null,&callback,0,0)>=0 && callback.refs==1 && dw::live_objects==baseline+(raster ? oracle_count : 0),"Independent original-layout Draw oracle owns only explicit temporary replay face references");
    callback.active=false;
    text::ShapedCounts counts=line.shaped_counts()!!;
    uint captured_objects=dw::live_objects;
    checks::check(counts.runs==oracle_run_count && counts.glyphs==oracle_count,"Facade preserves the original native run and glyph counts");
    text::ShapedRun[1] runs; text::ShapedGlyph[1] glyphs;
    for (uint i=0;i<counts.runs;i++)
    {
        checks::check(line.copy_shaped_runs(i,runs[..])!!==1,"Every original native run can be copied in a one-entry chunk");
        OracleRun expected=oracle_runs[i];
        checks::check(runs[0].first==expected.first && runs[0].count==expected.count && runs[0].font_size==expected.size && runs[0].rtl==expected.rtl,"Copied run uses original native glyph range, em size and bidi direction");
    }
    for (uint i=0;i<counts.glyphs;i++)
    {
        checks::check(line.copy_shaped_glyphs(i,glyphs[..])!!==1,"Every original glyph can be copied in a one-entry chunk");
        OracleGlyph expected=oracle_glyphs[i];
        checks::check(glyphs[0].id.value==expected.id && glyphs[0].index==expected.index && math::abs(glyphs[0].position.x-expected.x)<0.001f && math::abs(glyphs[0].position.y-expected.y)<0.001f,"Copied glyph preserves original physical glyph, visual pen/offset origin and leading UTF8 provenance");
        checks::check(glyphs[0].is_emoji==expected.is_emoji,"Copied per-glyph emoji metadata matches independent native 14-em singleton translation gated by physical color-font capability");
        if (raster)
        {
            ushort id=(ushort)glyphs[0].id.value; float advance=0;
            dw::GlyphRun replay={.face=expected.face,.size=expected.size,.count=1,.indices=&id,.advances=&advance};
            dw::Callback target={.factory=oracle_factory,.bitmap=&replayed_mask[0],.width=256,.height=128};
            checks::check(dw::analyse_glyphs(&target,glyphs[0].position.x+32,glyphs[0].position.y+oracle_baseline+32,0,&replay)>=0,"Copied visual RTL glyph origin drives an independent single-glyph LTR raster");
            dw::release(&oracle_glyphs[i].face);
        }
    }
    if (raster)
    {
        uint ink=0;
        foreach (i,byte : oracle_mask)
        {
            checks::check(byte==replayed_mask[i],"Every original RTL coverage byte matches independent LTR replay at copied visual glyph positions");
            if (byte) ink++;
        }
        checks::check(ink>0,"Independent RTL origin replay compares actual ink rather than two empty masks");
    }
    checks::check(dw::live_objects==captured_objects-(raster ? oracle_count : 0),"Independent direct-run/replayed-glyph oracle releases every temporary native face and analysis");
    oracle_text=""; oracle_factory=null; oracle_raster=false;
}
fn bool family_is(text::TextLine line,text::ShapedFontId font,String expected)
{
    char[512] family; uint length=line.copy_shaped_font_family(font,family[..])!!;
    return (String)family[:length]==expected;
}

fn void metrics_and_lifetime() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!; text::TextSystem system; system.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    text::WeakFontFile source=file.downgrade()!!;
    text::FontId id=system.font_id(file.select("GPUI-C3-MetricFont")!!)!!;
    text::TextLine line=system.layout_line("m0m",20,id)!!;
    capture_failures(line); original_oracle(line);
    text::ShapedRun[2] runs; text::ShapedGlyph[4] glyphs;
    runs[1].first=888; glyphs[3].index=999;
    checks::check(line.copy_shaped_runs(0,runs[..])!!==1 && runs[1].first==888 && line.copy_shaped_glyphs(0,glyphs[..])!!==3 && glyphs[3].index==999,"Oversized caller buffers copy exactly the available entries and preserve the tail");
    checks::check(glyphs[0].id.value==5 && glyphs[1].id.value==4 && glyphs[2].id.value==5 && glyphs[0].position.x==0 && glyphs[1].position.x==20 && glyphs[2].position.x==30 && glyphs[0].position.y==0 && glyphs[1].index==1 && glyphs[2].index==2,"Authored m/zero fixture has exact 5/4/5 glyphs, 0/20/30 origins and source byte indices");
    text::ShapedFontId view=runs[0].font;
    text::LineFontInfo info=line.shaped_font(view)!!;
    text::FontMeasurements scaled=info.metrics.at_size(20)!!;
    text::GlyphMeasurements m=line.shaped_glyph_metrics(view,glyphs[0].id,20)!!;
    checks::check(info.metrics.units_per_em==1000 && info.metrics.ascent==800 && info.metrics.descent==-200 && info.glyph_count==6 && info.weight==400 && !info.color_font && family_is(line,view,"GPUI-C3-MetricFont"),"Physical line font reports authored design units, six glyphs, regular weight and copied actual family");
    checks::check(scaled.ascent==16 && scaled.descent==-4 && m.advance_x==20 && m.bounds.x==1 && m.bounds.width==18 && line.shaped_glyph_metrics(view,glyphs[1].id,20)!!.advance_x==10,"Physical glyph measurements scale the retained face's original design metrics to requested pixels");
    checks::check(checks::@fault_is(line.shaped_glyph_metrics(view,{6},20),text::INVALID_GLYPH_ID) && checks::@fault_is(line.shaped_glyph_metrics(view,{5},0),text::INVALID_TEXT),"Invalid physical glyph indices and pixel sizes reject before querying the native face");
    text::ShapedGlyph[1] untouched={{{777},{123,456},789,false}};
    text::ShapedRun[1] unchanged; unchanged[0].first=432;
    checks::check(checks::@fault_is(line.copy_shaped_glyphs(4,untouched[..]),text::INVALID_TEXT) && untouched[0].id.value==777 && untouched[0].index==789 && checks::@fault_is(line.copy_shaped_runs(2,unchanged[..]),text::INVALID_TEXT) && unchanged[0].first==432,"Invalid chunk starts reject atomically before caller output writes");
    checks::check(line.copy_shaped_glyphs(3,untouched[..])!!==0 && untouched[0].index==789 && line.copy_shaped_runs(1,unchanged[..])!!==0 && unchanged[0].first==432 && line.copy_shaped_glyphs(0,untouched[:0])!!==0,"End-position and empty chunks are valid zero-entry copies");
    char[1] short_name={'!'};
    checks::check(checks::@fault_is(line.copy_shaped_font_family(view,short_name[..]),text::TEXT_FULL) && short_name[0]=='!',"Undersized physical-family output rejects without partial UTF8 writes");
    text::TextLine foreign=system.layout_line("m",20,id)!!;
    checks::check(checks::@fault_is(foreign.shaped_font(view),text::STALE_SHAPED_FONT) && checks::@fault_is(foreign.shaped_glyph_metrics(view,{5},20),text::STALE_SHAPED_FONT),"A physical-font view cannot be used by another live line"); foreign.release()!!;
    text::TextLine clone=line.clone()!!; text::WeakTextLine weak=line.downgrade()!!;
    file.release()!!; system.clear()!!; line.release()!!;
    checks::check(family_is(clone,view,"GPUI-C3-MetricFont") && clone.shaped_glyph_metrics(view,{5},20)!!.advance_x==20,"Clone shares original line-scoped font views after font clear and source/first-owner release");
    text::FontFile still_live=source.upgrade()!!; still_live.release()!!;
    clone.release()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && checks::@fault_is(source.upgrade(),ownership::STALE_HANDLE),"Only the final retained line owner expires weak original line and bundled source identities");
    id=system.font_id(text::font("Segoe UI")!!)!!; text::TextLine replacement=system.layout_line("m",20,id)!!;
    checks::check(checks::@fault_is(replacement.shaped_font(view),text::STALE_SHAPED_FONT),"Reused line slots reject an older physical-font generation"); replacement.release()!!;
    checks::check(checks::@fault_is(clone.shaped_font(view),ownership::STALE_HANDLE),"Released owner rejects before native physical-font access");
    system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Physical capture, failed retries and final source/line closure restore actual native object baseline");
}

fn void mixed_and_ligatures() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!; text::TextSystem system; system.init()!!;
    text::FontFile regular=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::FontFile bold=text::font_bytes(&registry,font_fixture::BOLD[..])!!;
    text::FontId regular_id=system.font_id(regular.select("GPUI-C3-TestFont")!!)!!;
    text::FontId bold_id=system.font_id(bold.select("GPUI-C3-TestFont",700)!!)!!;
    text::FontIdRun[2] fonts={{1,regular_id},{1,bold_id}};
    text::TextLine line=system.layout_line_runs("AB",20,fonts[..])!!;
    regular.release()!!; bold.release()!!; system.clear()!!;
    original_oracle(line);
    text::ShapedCounts counts=line.shaped_counts()!!; text::ShapedRun[2] runs; text::ShapedGlyph[2] glyphs;
    checks::check(counts.fonts==2 && counts.runs==2 && counts.glyphs==2 && line.copy_shaped_runs(0,runs[..])!!==2 && line.copy_shaped_glyphs(0,glyphs[..])!!==2,"Separate-file regular/bold range capture survives clear before its first lazy Draw");
    checks::check(runs[0].font.index!=runs[1].font.index && line.shaped_font(runs[0].font)!!.weight==400 && line.shaped_font(runs[1].font)!!.weight==700 && family_is(line,runs[0].font,"GPUI-C3-TestFont") && family_is(line,runs[1].font,"GPUI-C3-TestFont"),"Same-family range views distinguish actual physical regular and bold files");
    checks::check(glyphs[0].position.x==0 && glyphs[1].position.x==12 && line.shaped_glyph_metrics(runs[0].font,glyphs[0].id,20)!!.advance_x==12 && line.shaped_glyph_metrics(runs[1].font,glyphs[1].id,20)!!.advance_x==18 && line.measurements()!!.width==30,"Actual mixed physical faces preserve authored 12/18 advances and thirty-pixel line width"); line.release()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::LIGATURE[..])!!;
    text::FontId id=system.font_id(file.select("GPUI-C3-LigatureFont")!!)!!;
    line=system.layout_line("ABAB",20,id)!!; original_oracle(line);
    counts=line.shaped_counts()!!;
    checks::check(counts.fonts==1 && counts.runs==1 && counts.glyphs==2 && line.copy_shaped_glyphs(0,glyphs[..])!!==2 && glyphs[0].id.value==4 && glyphs[1].id.value==4 && glyphs[0].index==0 && glyphs[1].index==2 && glyphs[0].position.x==0 && glyphs[1].position.x==18,"Original GSUB ABAB capture contains two authored ligature glyphs at 0/18 with source bytes 0/2");
    line.release()!!; file.release()!!; system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Mixed physical-face and ligature captures close all actual native owners");
}

fn void fallback_unicode_and_color() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!; text::TextSystem system; system.init()!!;
    text::FontFile primary=text::font_bytes(&registry,font_fixture::ONLY_A[..])!!;
    text::FontFile target=text::font_bytes(&registry,font_fixture::ONLY_B[..])!!;
    text::Font[1] targets={target.select("GPUI-C3-OnlyB")!!};
    text::FontFallbacks policy=text::font_fallback_sources(&registry,targets[..])!!;
    text::FontId id=system.font_id(primary.select("GPUI-C3-OnlyA")!!.with_fallbacks(policy)!!)!!;
    text::TextLine line=system.layout_line("AB",20,id)!!;
    primary.release()!!; target.release()!!; policy.release()!!; system.clear()!!;
    original_oracle(line);
    text::ShapedCounts counts=line.shaped_counts()!!; text::ShapedRun[8] runs; text::ShapedGlyph[8] glyphs;
    checks::check(counts.fonts==2 && counts.runs==2 && counts.glyphs==2 && line.copy_shaped_runs(0,runs[..])!!==2 && line.copy_shaped_glyphs(0,glyphs[..])!!==2,"Sparse custom fallback captures both original physical faces after caller file/policy release and clear");
    checks::check(family_is(line,runs[0].font,"GPUI-C3-OnlyA") && family_is(line,runs[1].font,"GPUI-C3-OnlyB") && runs[0].font.index!=runs[1].font.index && glyphs[0].id.value==2 && glyphs[1].id.value==3 && glyphs[0].position.x==0 && glyphs[1].position.x==12 && line.measurements()!!.width==30,"Fallback glyph IDs, physical family names and 12/18 advances come from the actual original fallback faces"); line.release()!!;
    id=system.font_id(text::font("Segoe UI")!!)!!;
    line=system.layout_line("A😀B",20,id)!!; original_oracle(line); counts=line.shaped_counts()!!;
    checks::check(counts.glyphs>=3 && counts.glyphs<=8 && line.copy_shaped_glyphs(0,glyphs[..])!!==counts.glyphs,"Supplementary scalar produces bounded copied original native glyphs");
    bool supplementary=false;
    foreach (glyph : glyphs[:counts.glyphs])
    {
        checks::check(glyph.index==0 || glyph.index==1 || glyph.index==5,"Supplementary source provenance never points at a UTF8 continuation byte or trailing surrogate");
        if (glyph.index==1) supplementary=true;
    }
    checks::check(supplementary,"Original native supplementary cluster retains its four-byte scalar's leading source index"); line.release()!!;
    line=system.layout_line("אבגד",20,id)!!; original_oracle(line,true); counts=line.shaped_counts()!!;
    checks::check(counts.runs<=8 && counts.glyphs==4 && line.copy_shaped_runs(0,runs[..])!!==counts.runs && line.copy_shaped_glyphs(0,glyphs[..])!!==4,"Focused Hebrew RTL probe keeps four original physical glyphs");
    bool rtl=false; foreach (run : runs[:counts.runs]) if (run.rtl) rtl=true;
    checks::check(rtl && glyphs[0].position.x>glyphs[3].position.x && glyphs[0].index==0 && glyphs[1].index==2 && glyphs[2].index==4 && glyphs[3].index==6,"RTL physical origins run visually right-to-left while provenance remains the original leading UTF8 bytes"); line.release()!!;
    text::FontFile color=text::font_bytes(&registry,font_fixture::COLOR[..])!!;
    id=system.font_id(color.select("GPUI-C3-ColorFont")!!)!!;
    line=system.layout_line("ABA",20,id)!!; original_oracle(line); counts=line.shaped_counts()!!;
    checks::check(counts.fonts==1 && counts.runs==1 && counts.glyphs==2 && line.copy_shaped_runs(0,runs[..])!!==1 && runs[0].color_font && line.shaped_font(runs[0].font)!!.color_font && family_is(line,runs[0].font,"GPUI-C3-ColorFont"),"Original COLR fixture retains physical font and run color capability alongside per-glyph emoji classification");
    line.release()!!; color.release()!!;
    line=system.layout_line("",20,id)!!;
    counts=line.shaped_counts()!!;
    checks::check(!counts.fonts && !counts.runs && !counts.glyphs && !line.copy_shaped_runs(0,runs[:0])!! && !line.copy_shaped_glyphs(0,glyphs[:0])!!,"Empty retained native layout captures no physical glyph/font entries"); line.release()!!;
    system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Fallback, supplementary, RTL, color-face and empty captures restore native object baseline");
}
dw::GlyphImageApi emoji_original_api;
uint emoji_queries,emoji_translations;
fn int emoji_query(dw::Object* object,dw::Guid* guid,dw::Object** output)
{
    emoji_queries++;
    checks::check(dw::equals(*guid,dw::factory4_guid),"Shaping emoji classification never requires optional Face4 or advertised image formats");
    return emoji_original_api.query(object,guid,output);
}
fn int emoji_translate(dw::Object* factory,dw::NativePoint origin,dw::GlyphRun* run,dw::GlyphDescription* description,uint formats,uint measuring,dw::Matrix* transform,uint palette,dw::Object** output)
{
    emoji_translations++;
    dw::GlyphOffset* offset=run.offsets;
    checks::check(!origin.x && !origin.y && !description && formats==0xbc && !measuring && !transform && !palette &&
        run.size==14 && run.count==1 && run.indices && run.advances && !run.advances[0] && offset &&
        !offset.advance && !offset.ascender && !run.sideways && !run.bidi,
        "Shaping uses pinned singleton 14-em, zero origin/advance/offset, natural measuring, palette0 and five color formats");
    return emoji_original_api.translate(factory,origin,run,description,formats,measuring,transform,palette,output);
}
fn void emoji_metadata() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!; text::TextSystem system; system.init()!!;
    text::FontFile color=text::font_bytes(&registry,font_fixture::COLOR[..])!!;
    text::FontId id=system.font_id(color.select("GPUI-C3-ColorFont")!!)!!;
    // B is monochrome, AB is a colored ligature, A is colored: one color-font run.
    text::TextLine line=system.layout_line("BABA",37,id)!!;
    emoji_original_api=dw::glyph_image_api; emoji_queries=emoji_translations=0;
    dw::glyph_image_api={&emoji_query,null,&emoji_translate};
    text::ShapedCounts counts=line.shaped_counts()!!;
    dw::glyph_image_api=emoji_original_api;
    checks::check(counts.fonts==1 && counts.runs==1 && counts.glyphs==3 && emoji_queries==3 && emoji_translations==3,
        "Mixed authored color run classifies each glyph through singleton translation without an image-format function");
    original_oracle(line);
    text::ShapedGlyph[3] glyphs;
    checks::check(line.copy_shaped_glyphs(0,glyphs[..])!!==3 && glyphs[0].id.value==3 && !glyphs[0].is_emoji &&
        glyphs[1].id.value==4 && glyphs[1].is_emoji && glyphs[2].id.value==2 && glyphs[2].is_emoji,
        "One color-capable run retains false for authored monochrome B and true for its colored AB ligature and A");
    text::TextLine clone=line.clone()!!;
    text::TextLineSplit pair=line.split_at(1)!!;
    text::TextLine forced=system.layout_line("BABA",37,id,{},text::line_force_width(8)!!)!!;
    text::ShapedGlyph[3] raw,effective;
    checks::check(forced.copy_original_shaped_glyphs(0,raw[..])!!==3 && forced.copy_shaped_glyphs(0,effective[..])!!==3,
        "Original and forced glyph views expose complete mixed-color values");
    foreach (i,glyph : glyphs) checks::check(raw[i].is_emoji==glyph.is_emoji && effective[i].is_emoji==glyph.is_emoji,
        "Force-width position projection preserves per-glyph emoji metadata in both copied views");
    color.release()!!; system.clear()!!; line.release()!!;
    checks::check(clone.copy_shaped_glyphs(0,effective[..])!!==3 && !effective[0].is_emoji && effective[1].is_emoji && effective[2].is_emoji,
        "Clone preserves per-glyph emoji values after original owner and font source release");
    checks::check(pair.prefix.copy_shaped_glyphs(0,effective[..])!!==1 && !effective[0].is_emoji &&
        pair.suffix.copy_shaped_glyphs(0,effective[..])!!==2 && effective[0].is_emoji && effective[1].is_emoji &&
        effective[0].index==0 && effective[1].index==2,
        "Stored split preserves monochrome/colored flags while rebasing source byte indices");
    pair.dispose(); clone.release()!!; forced.release()!!; system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Emoji probes, clones, forced views and stored splits release every native owner");
}
fn void run() @noinline
{
    metrics_and_lifetime(); mixed_and_ligatures(); fallback_unicode_and_color(); emoji_metadata();
    io::printn("Native shaped glyphs V170 passed: original Draw/retry/failure cleanup, authored physical faces/positions, independent singleton emoji metadata, clone/view/split preservation and weak line/source lifetimes");
}

// Real retained physical-face metadata, an independent native oracle and
// injected ABI failures. No window/surface/image raster operations.
module native_glyph_image_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public;
import font_fixture, glyph_image_checks, ownership, std::io;
alias dw=module platform::windows::dwrite;
alias checks=module glyph_image_checks;
enum Failure { NONE, FACE_UNAVAILABLE, FACTORY_UNAVAILABLE, FACE_NULL, FACTORY_NULL, FACE_ERROR_REF, FACTORY_ERROR_REF,
    FORMAT_ERROR, FORMAT_UNKNOWN, FORMAT_UNWRITTEN, TRANSLATE_ERROR, TRANSLATE_NULL, TRANSLATE_ERROR_REF, NOCOLOR_REF, NOCOLOR, ZERO_FORMATS_COLOR, ALL_FORMATS }
dw::GlyphImageApi original_api;
Failure failure;
uint queries,format_calls,translations,last_first,last_last,unexpected_draws;
fn int query(dw::Object* object,dw::Guid* guid,dw::Object** output)
{
    queries++;
    bool face=dw::equals(*guid,dw::font_face4_guid);
    if ((face && failure==Failure.FACE_UNAVAILABLE) || (!face && failure==Failure.FACTORY_UNAVAILABLE)) { *output=null; return dw::IMAGE_NO_INTERFACE; }
    if ((face && failure==Failure.FACE_NULL) || (!face && failure==Failure.FACTORY_NULL)) { *output=null; return 0; }
    int status=original_api.query(object,guid,output);
    if ((face && failure==Failure.FACE_ERROR_REF) || (!face && failure==Failure.FACTORY_ERROR_REF)) return -2147467259;
    return status;
}
fn int formats(dw::Object* face,ushort glyph,uint first,uint last,uint* output)
{
    format_calls++; last_first=first; last_last=last;
    if (failure==Failure.FORMAT_ERROR) { *output=4; return -2147467259; }
    if (failure==Failure.FORMAT_UNKNOWN) { *output=0x200; return 0; }
    if (failure==Failure.FORMAT_UNWRITTEN) return 0;
    if (failure==Failure.NOCOLOR) { *output=4; return 0; }
    if (failure==Failure.ZERO_FORMATS_COLOR) { *output=0; return 0; }
    if (failure==Failure.ALL_FORMATS) { *output=0x1ff; return 0; }
    return original_api.formats(face,glyph,first,last,output);
}
fn int translate(dw::Object* factory,dw::NativePoint origin,dw::GlyphRun* run,dw::GlyphDescription* description,uint requested,uint measuring,dw::Matrix* transform,uint palette,dw::Object** output)
{
    translations++;
    checks::check(!origin.x && !origin.y && !description && requested==0xbc && !measuring && !transform && !palette &&
        run.count==1 && run.indices && run.advances && !run.advances[0] && run.offsets && !run.sideways && !run.bidi,
        "Native diagnostic uses the pinned independent singleton/palette0/natural color probe without raster work");
    if (failure==Failure.TRANSLATE_ERROR) { *output=null; return -2147467259; }
    if (failure==Failure.TRANSLATE_NULL) { *output=null; return 0; }
    if (failure==Failure.NOCOLOR) { *output=null; return dw::COLOR_ABSENT; }
    int status=original_api.translate(factory,origin,run,description,requested,measuring,transform,palette,output);
    if (failure==Failure.TRANSLATE_ERROR_REF) return -2147467259;
    if (failure==Failure.NOCOLOR_REF) return dw::COLOR_ABSENT;
    return status;
}
fn bool same_formats(text::GlyphImageFormats a,text::GlyphImageFormats b)
{
    return a.truetype==b.truetype && a.cff==b.cff && a.colr==b.colr && a.svg==b.svg && a.png==b.png &&
        a.jpeg==b.jpeg && a.tiff==b.tiff && a.bgra==b.bgra && a.colr_paint_tree==b.colr_paint_tree;
}
fn text::GlyphImageInfo oracle(dw::Layout* native,uint font,ushort glyph,uint ppem)
{
    dw::Object* face; dw::Object* factory; dw::Object* enumerator;
    defer { dw::release(&enumerator); dw::release(&factory); dw::release(&face); }
    dw::Object* physical=native.shaped.faces[font].face;
    int status=((dw::QueryObject)physical.table[0])(physical,&dw::font_face4_guid,&face);
    checks::check(dw::acquired(status,face),"Independent SDK oracle obtains the actual retained Face4");
    uint flags=uint::max;
    status=((dw::ReadGlyphFormats)face.table[slots::IDWRITEFONTFACE4_GETGLYPHIMAGEFORMATS])(face,glyph,ppem,ppem,&flags);
    checks::check(status>=0 && !(flags&~511u),"Independent SDK oracle returns known per-glyph ppem format metadata");
    status=((dw::QueryObject)native.factory.table[0])(native.factory,&dw::factory4_guid,&factory);
    checks::check(dw::acquired(status,factory),"Independent SDK oracle obtains a scratch color factory");
    float advance=0; dw::GlyphOffset offset;
    dw::GlyphRun run={.face=face,.size=(float)ppem,.count=1,.indices=&glyph,.advances=&advance,.offsets=&offset};
    status=((dw::TranslateColor)factory.table[slots::IDWRITEFACTORY4_TRANSLATECOLORGLYPHRUN])(factory,{0,0},&run,null,4|8|16|32|128,0,null,0,&enumerator);
    bool opened=dw::acquired(status,enumerator);
    checks::check(status==dw::COLOR_ABSENT || opened,"Independent original singleton translation returns color or explicit NOCOLOR");
    return {.advertised={(flags&1)!=0,(flags&2)!=0,(flags&4)!=0,(flags&8)!=0,(flags&16)!=0,(flags&32)!=0,(flags&64)!=0,(flags&128)!=0,(flags&256)!=0},
        .missing=glyph==0,.color_translation=opened};
}
fn void agree(text::TextLine line,text::ShapedFontId font,ushort glyph,uint ppem)
{
    dw::Layout* native=text::line_resource(line)!!.layout.state;
    uint live=dw::live_objects;
    text::GlyphImageInfo expected=oracle(native,font.index,glyph,ppem);
    text::GlyphImageInfo actual=line.shaped_glyph_image_info(font,{glyph},ppem)!!;
    checks::check(same_formats(actual.advertised,expected.advertised) && actual.missing==expected.missing && actual.color_translation==expected.color_translation && dw::live_objects==live,
        "Public copied glyph diagnostics match an independent physical-face SDK query and singleton color probe with balanced refs");
}
fn int unexpected_draw(dw::Object* object,void* context,dw::Callback* callback,float x,float y)
{ unexpected_draws++; return -2147467259; }
fn void failure_probes(text::TextLine line,text::ShapedFontId font)
{
    dw::Layout* native=text::line_resource(line)!!.layout.state;
    original_api=dw::glyph_image_api; defer { dw::glyph_image_api=original_api; failure=Failure.NONE; }
    dw::glyph_image_api={&query,&formats,&translate}; queries=format_calls=translations=0;
    checks::guarded_queries(line,font,line.shaped_font(font)!!.glyph_count);
    checks::check(!queries && !format_calls && !translations,"Physical glyph/ppem validation rejects before any native diagnostic calls");
    uint live=dw::live_objects;
    Failure[2] unavailable={Failure.FACE_UNAVAILABLE,Failure.FACTORY_UNAVAILABLE};
    foreach (selected : unavailable)
    {
        failure=selected;
        checks::check(checks::@fault_is(line.shaped_glyph_image_info(font,{2}),text::GLYPH_IMAGE_UNAVAILABLE) && dw::live_objects==live,
            "Unavailable Face4 or factory4 is distinct and retires every scratch QI reference");
    }
    Failure[11] failed={Failure.FACE_NULL,Failure.FACTORY_NULL,Failure.FACE_ERROR_REF,Failure.FACTORY_ERROR_REF,
        Failure.FORMAT_ERROR,Failure.FORMAT_UNKNOWN,Failure.FORMAT_UNWRITTEN,Failure.TRANSLATE_ERROR,Failure.TRANSLATE_NULL,Failure.TRANSLATE_ERROR_REF,Failure.NOCOLOR_REF};
    foreach (selected : failed)
    {
        failure=selected;
        text::GlyphImageInfo output={.advertised={.png=true},.missing=true};
        checks::check(native.read_glyph_image_info(font.index,2,14,&output)==backend::GlyphImageResult.FAILED && output.advertised.png && output.missing && !output.color_translation && dw::live_objects==live,
            "HRESULT, unknown flags and malformed success never publish partial diagnostics or leak QI/enumerator refs");
        checks::check(checks::@fault_is(line.shaped_glyph_image_info(font,{2}),text::TEXT_FAILED) && dw::live_objects==live,
            "Native diagnostic failures surface as retryable TEXT_FAILED");
    }
    failure=Failure.NOCOLOR;
    text::GlyphImageInfo absent=line.shaped_glyph_image_info(font,{2})!!;
    checks::check(absent.advertised.colr && !absent.color_translation,"Advertised COLR never substitutes for a successful independent translation probe");
    failure=Failure.ZERO_FORMATS_COLOR;
    bool saved_color=native.shaped.faces[font.index].info.color_font;
    native.shaped.faces[font.index].info.color_font=false;
    text::GlyphImageInfo translated=line.shaped_glyph_image_info(font,{2})!!;
    native.shaped.faces[font.index].info.color_font=saved_color;
    checks::check(!translated.advertised.truetype && !translated.advertised.colr && translated.color_translation,
        "Successful color translation is independent of zero advertised formats and false per-face color metadata");
    failure=Failure.ALL_FORMATS;
    text::GlyphImageInfo all=line.shaped_glyph_image_info(font,{3})!!;
    checks::check(all.advertised.truetype && all.advertised.cff && all.advertised.colr && all.advertised.svg && all.advertised.png &&
        all.advertised.jpeg && all.advertised.tiff && all.advertised.bgra && all.advertised.colr_paint_tree && !all.color_translation,
        "Nine SDK flags map independently to copied boolean values");
    failure=Failure.NONE;
    (void)line.shaped_glyph_image_info(font,{2},32)!!;
    checks::check(last_first==32 && last_last==32 && dw::live_objects==live,"Per-glyph SDK format query uses exactly the selected ppem and closes scratch refs");
    dw::Object* saved_layout=native.layout;
    void*[slots::IDWRITETEXTLAYOUT_DRAW+1] table; table[slots::IDWRITETEXTLAYOUT_DRAW]=(void*)&unexpected_draw;
    dw::Object shim={&table[0]}; native.layout=&shim; defer native.layout=saved_layout;
    unexpected_draws=0;
    checks::check(line.shaped_glyph_image_info(font,{2})!!.color_translation && !unexpected_draws && dw::live_objects==live,
        "Successful diagnostics retry reuses original retained capture without an additional Draw");
}
fn void run() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::COLOR[..])!!;
    text::Font selected=file.select("GPUI-C3-ColorFont")!!;
    text::TextSystem system; system.init()!!;
    text::FontId id=system.font_id(selected.with_features(text::disable_ligatures())!!)!!;
    text::TextLine line=system.layout_line("AB ",20,id)!!;
    text::ShapedRun[4] runs; (void)line.copy_shaped_runs(0,runs[..])!!;
    text::ShapedFontId font=runs[0].font;
    checks::check(line.shaped_font(font)!!.color_font,"Original fixture face advertises a font-wide color table");
    text::GlyphImageInfo a=line.shaped_glyph_image_info(font,{2})!!;
    text::GlyphImageInfo b=line.shaped_glyph_image_info(font,{3})!!;
    checks::check(a.color_translation && !b.color_translation && !a.missing && !b.missing,
        "Color A and monochrome B on the same color-font face have independent physical glyph diagnostics");
    checks::check(line.shaped_glyph_image_info(font,{0})!!.missing && !line.shaped_glyph_image_info(font,{1})!!.missing,
        "Physical glyph zero alone means missing; a valid space glyph remains nonmissing");
    for (ushort glyph=0;glyph<4;glyph++) { agree(line,font,glyph,14); agree(line,font,glyph,32); }
    failure_probes(line,font);
    text::FontId ligature_id=system.font_id(selected)!!;
    text::TextLine ligature=system.layout_line("AB",20,ligature_id)!!;
    text::ShapedGlyph[2] glyphs; (void)ligature.copy_shaped_runs(0,runs[..])!!;
    checks::check(ligature.copy_shaped_glyphs(0,glyphs[..])!!==1 && glyphs[0].id.value==4 &&
        ligature.shaped_glyph_image_info(runs[0].font,glyphs[0].id)!!.color_translation,"Original AB ligature uses its actual retained color glyph4");
    agree(ligature,runs[0].font,4,20);
    text::FontFile primary=text::font_bytes(&registry,font_fixture::ONLY_A[..])!!;
    text::Font[1] fallback_fonts={selected};
    text::FontFallbacks policy=text::font_fallback_sources(&registry,fallback_fonts[..])!!;
    text::Font fallback=primary.select("GPUI-C3-OnlyA")!!.with_fallbacks(policy)!!;
    text::TextLine mixed=system.layout_line("AB",20,system.font_id(fallback)!!)!!;
    uint count=mixed.copy_shaped_runs(0,runs[..])!!;
    checks::check(count==2 && mixed.shaped_counts()!!.fonts==2,"Sparse primary and color-font fallback retain two actual physical faces");
    for (uint i=0;i<count;i++)
    {
        (void)mixed.copy_shaped_glyphs(runs[i].first,glyphs[:1])!!;
        agree(mixed,runs[i].font,(ushort)glyphs[0].id.value,14);
    }
    text::TextLine clone=line.clone()!!; text::TextLine stale=line; line.release()!!;
    uint queried=queries;
    checks::check(checks::@fault_is(stale.shaped_glyph_image_info(font,{2}),ownership::STALE_HANDLE) && queries==queried,
        "Released physical-line alias rejects before native diagnostics");
    checks::check(checks::@fault_is(mixed.shaped_glyph_image_info(font,{2}),text::STALE_SHAPED_FONT),"Foreign physical font view rejects before native diagnostics");
    uint thread=system.thread; system.thread++;
    checks::check(checks::@fault_is(clone.shaped_glyph_image_info(font,{2}),text::WRONG_THREAD),"Physical image query keeps optimized thread guards"); system.thread=thread;
    file.release()!!; primary.release()!!; policy.release()!!;
    system.clear()!!;
    checks::check(clone.shaped_glyph_image_info(font,{2})!!.color_translation && !clone.shaped_glyph_image_info(font,{3})!!.color_translation,
        "Old line/physical-face diagnostics survive caller file/policy release and font service clear");
    clone.release()!!; mixed.release()!!; ligature.release()!!;
    system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Physical glyph diagnostics close every scratch interface and preserve original source/face teardown order");
    io::printn("Glyph image V176 native checks passed: same-face color/mono, ligature/space/zero/fallback SDK oracle, QI/HRESULT cleanup and retained lifetime");
}

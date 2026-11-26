// Physical-face/run capture adapted from selected GPUI Windows DirectWrite
// contracts. Zed Industries, Apache-2.0; see docs/port-map.md.
// Original bounded staging, UTF8 mapping and visual-origin validation.
module platform::windows::dwrite @private;
import text @public, text::backend @public, text::unicode, std::math, platform::windows::dwrite::slots @public;
Guid font_face3_guid={0xd37d7598,0x09be,0x4222,{0xa2,0x36,0x20,0x81,0x34,0x1c,0xc1,0xf2}};
alias ReadFaceBool=fn int(Object*);
struct ShapedFace { Object* face; Object* identity; text::LineFontInfo info; }
struct ShapedCapture
{
    ShapedFace[text::SHAPED_FONT_LIMIT] faces;
    text::backend::ShapeRun[text::SHAPED_RUN_LIMIT] runs;
    text::ShapedGlyph[text::SHAPED_GLYPH_LIMIT] glyphs;
    text::ShapedCounts counts;
    // Scratch stays on the heap even at nested render/capture call depths.
    ushort[2048] wide;
    char[2048] covered;
    uint[2049] byte_offsets;
    uint[text::SHAPED_GLYPH_LIMIT] sources;
    uint length;
    float baseline;
    bool full;
}
fn void close_shaped(ShapedCapture** capture)
{
    if (!*capture) return;
    foreach (&entry : (*capture).faces[:(*capture).counts.fonts])
    { release(&entry.face); release(&entry.identity); }
    mem::free(*capture); *capture=null;
}
fn bool ShapedCapture.source(&self,String value)
{
    if (value.len>2048 || !unicode::single_line(value)) return false;
    uint? units=unicode::utf16_offset(value,(uint)value.len); if (catch units) return false;
    self.length=units;
    int converted=value.len ? to_utf16(65001,8,value.ptr,(int)value.len,&self.wide[0],2048) : 0;
    if (converted!=(int)units) return false;
    for (uint i=0;i<=units;i++) self.byte_offsets[i]=uint::max;
    uint cursor=0;
    while (cursor<value.len)
    {
        uint? offset=unicode::utf16_offset(value,cursor); if (catch offset) return false;
        self.byte_offsets[offset]=cursor;
        char first=value[cursor];
        cursor+=first<0x80 ? 1 : first<0xe0 ? 2 : first<0xf0 ? 3 : 4;
    }
    self.byte_offsets[units]=(uint)value.len; return true;
}
fn int ShapedCapture.face_index(&self,Object* original,uint* output)
{
    if (!original || !output) return -2147024809;
    Object* face; Object* identity;
    defer { release(&identity); release(&face); }
    int status=((QueryObject)original.table[0])(original,&font_face3_guid,&face);
    if (!acquired(status,face)) return -2147467259;
    status=((QueryObject)face.table[0])(face,&unknown_guid,&identity);
    if (!acquired(status,identity)) return -2147467259;
    foreach (index,entry : self.faces[:self.counts.fonts])
    { if (entry.identity==identity) { *output=(uint)index; return 0; } }
    if (self.counts.fonts==text::SHAPED_FONT_LIMIT) { self.full=true; return -2147024774; }
    text::LineFontInfo info;
    if (!face_metrics(face,&info.metrics)) return -2147467259;
    info.glyph_count=((ReadGlyphCount)face.table[slots::IDWRITEFONTFACE_GETGLYPHCOUNT])(face);
    info.weight=((GetFaceValue)face.table[slots::IDWRITEFONTFACE3_GETWEIGHT])(face);
    uint slant=((GetFaceValue)face.table[slots::IDWRITEFONTFACE3_GETSTYLE])(face);
    uint stretch=((GetFaceValue)face.table[slots::IDWRITEFONTFACE3_GETSTRETCH])(face);
    if (!info.glyph_count || info.weight<1 || info.weight>999 || slant>2 || stretch<1 || stretch>9) return -2147024809;
    info.slant=(text::Slant)slant; info.stretch=(text::Stretch)stretch;
    info.color_font=((ReadFaceBool)face.table[slots::IDWRITEFONTFACE2_ISCOLORFONT])(face)!=0;
    *output=self.counts.fonts;
    self.faces[self.counts.fonts++]={face,identity,info}; face=null; identity=null;
    return 0;
}
fn int capture_glyphs(Callback* callback,float x,float y,GlyphRun* run,GlyphDescription* description)
{
    ShapedCapture* capture=callback.capture;
    if (!capture || !run || !math::is_finite(x) || !math::is_finite(y) || math::abs(x)>1000000 || math::abs(y)>1000000) return -2147024809;
    if (!run.count) return 0;
    if (!description || !description.string || !description.clusters || !run.face || !run.indices || !run.advances || run.sideways ||
        !math::is_finite(run.size) || run.size<=0 || run.size>1000000 || !description.length ||
        description.position>capture.length || description.length>capture.length-description.position) return -2147024809;
    if (capture.counts.runs==text::SHAPED_RUN_LIMIT || run.count>text::SHAPED_GLYPH_LIMIT-capture.counts.glyphs)
    { capture.full=true; return -2147024774; }
    for (uint i=0;i<run.count;i++) capture.sources[i]=uint::max;
    for (uint i=0;i<description.length;i++)
    {
        uint unit=description.position+i;
        if (description.string[i]!=capture.wide[unit]) return -2147024809;
        uint glyph=description.clusters[i]; if (glyph>=run.count) return -2147024809;
        // A supplementary scalar has one source byte index; its low surrogate
        // must repeat the same native cluster and cannot introduce a boundary.
        if (capture.byte_offsets[unit]==uint::max)
        { if (!i || glyph!=description.clusters[i-1]) return -2147024809; continue; }
        capture.sources[glyph]=math::min(capture.sources[glyph],capture.byte_offsets[unit]);
    }
    if (capture.sources[0]==uint::max || capture.byte_offsets[description.position+description.length]==uint::max) return -2147024809;
    uint font;
    int status=capture.face_index(run.face,&font); if (status<0) return status;
    ShapedFace* face=&capture.faces[font];
    bool rtl=(run.bidi&1)!=0;
    double pen=x; uint source=uint::max;
    for (uint i=0;i<run.count;i++)
    {
        if (capture.sources[i]!=uint::max) source=capture.sources[i];
        uint glyph=run.indices[i];
        if (glyph>=face.info.glyph_count || !math::is_finite(run.advances[i]) || math::abs(run.advances[i])>1000000) return -2147024809;
        GlyphOffset offset=run.offsets ? ((GlyphOffset*)run.offsets)[i] : (GlyphOffset){};
        if (!math::is_finite(offset.advance) || !math::is_finite(offset.ascender) || math::abs(offset.advance)>1000000 || math::abs(offset.ascender)>1000000) return -2147024809;
        double origin=pen+(double)offset.advance;
        if (rtl)
        {
            // RTL DirectWrite pens sit at the glyph's right advance edge.
            // Use the physical glyph width, not the shaped pen advance (which
            // may include kerning/spacing), to recover the font's own origin.
            NativeGlyphMetrics metrics; ushort id=(ushort)glyph;
            if (((ReadGlyphMetrics)face.face.table[slots::IDWRITEFONTFACE_GETDESIGNGLYPHMETRICS])(face.face,&id,1,&metrics,0)<0) return -2147467259;
            origin=pen-(double)offset.advance-(double)metrics.advance_width*(double)run.size/(double)face.info.metrics.units_per_em;
        }
        double vertical=(double)y-(double)capture.baseline-(double)offset.ascender;
        if (!math::is_finite(origin) || !math::is_finite(vertical) || math::abs(origin)>1000000 || math::abs(vertical)>1000000) return -2147024809;
        // GPUI direct_write.rs1436-1446: color-capable face AND independent
        // singleton translation. Monochrome glyphs in a color run stay false.
        bool is_emoji=face.info.color_font && is_color_glyph(callback.factory,face.face,(ushort)glyph);
        capture.glyphs[capture.counts.glyphs+i]={{glyph},{(float)origin,(float)vertical},source,is_emoji};
        pen+=rtl ? -(double)run.advances[i] : (double)run.advances[i];
        if (!math::is_finite(pen) || math::abs(pen)>1000000) return -2147024809;
    }
    capture.runs[capture.counts.runs++]={font,capture.counts.glyphs,run.count,run.size,rtl,face.info.color_font};
    capture.counts.glyphs+=run.count;
    for (uint i=0;i<description.length;i++) capture.covered[description.position+i]=1;
    return 0;
}
fn text::backend::ShapeResult Layout.capture_shaped(&self,String value,text::ShapedCounts* output)
{
    if (!self.layout || !output) return text::backend::ShapeResult.FAILED;
    if (self.shaped) { *output=self.shaped.counts; return text::backend::ShapeResult.OK; }
    ShapedCapture* staged=mem::new(ShapedCapture); defer close_shaped(&staged);
    if (!staged.source(value) || !math::is_finite(self.baseline)) return text::backend::ShapeResult.FAILED;
    staged.baseline=self.baseline;
    Callback callback={.table=&callback_table,.factory=self.factory,.refs=1,.active=true,.capture=staged};
    int status=((Draw)self.layout.table[slots::IDWRITETEXTLAYOUT_DRAW])(self.layout,null,&callback,0,0);
    callback.active=false;
    if (status<0 || callback.draw_error<0 || callback.refs!=1)
    { return staged.full ? text::backend::ShapeResult.FULL : text::backend::ShapeResult.FAILED; }
    if (value.len && !staged.counts.glyphs) return text::backend::ShapeResult.FAILED;
    for (uint i=0;i<staged.length;i++) if (!staged.covered[i]) return text::backend::ShapeResult.FAILED;
    self.shaped=staged; staged=null; *output=self.shaped.counts;
    return text::backend::ShapeResult.OK;
}
fn uint shaped_family(Object* face,char[] output)
{
    if (!face || !output.len || output.len>int::max) return 0;
    Object* names; defer release(&names);
    int status=((CreateObject)face.table[slots::IDWRITEFONTFACE3_GETFAMILYNAMES])(face,&names);
    if (!acquired(status,names) || !((GetFaceValue)names.table[slots::IDWRITELOCALIZEDSTRINGS_GETCOUNT])(names)) return 0;
    ushort[6] locale={'e','n','-','u','s',0}; uint chosen; int exists;
    if (((LocaleIndex)names.table[slots::IDWRITELOCALIZEDSTRINGS_FINDLOCALENAME])(names,&locale[0],&chosen,&exists)<0) return 0;
    if (!exists) chosen=0;
    uint length;
    if (((StringLength)names.table[slots::IDWRITELOCALIZEDSTRINGS_GETSTRINGLENGTH])(names,chosen,&length)<0 || !length || length>511) return 0;
    ushort[512] wide;
    if (((LocalizedString)names.table[slots::IDWRITELOCALIZEDSTRINGS_GETSTRING])(names,chosen,&wide[0],length+1)<0) return 0;
    int count=from_utf16(65001,STRICT_UTF16,&wide[0],(int)length,output.ptr,(int)output.len,null,null);
    return count>0 ? (uint)count : 0;
}

module text::backend;
import text, platform::windows::dwrite @public, platform::windows::dwrite::slots @public;
alias dw=module platform::windows::dwrite;
fn ShapeResult Layout.shaped_counts(&self,String value,text::ShapedCounts* output)
{ dw::Layout* state=self.state; return state ? state.capture_shaped(value,output) : ShapeResult.FAILED; }
fn ShapeRun[] Layout.shaped_runs(&self)
{ dw::Layout* state=self.state; if (!state || !state.shaped) return {}; return state.shaped.runs[:state.shaped.counts.runs]; }
fn text::ShapedGlyph[] Layout.shaped_glyphs(&self)
{ dw::Layout* state=self.state; if (!state || !state.shaped) return {}; return state.shaped.glyphs[:state.shaped.counts.glyphs]; }
fn bool Layout.shaped_font_info(&self,uint index,text::LineFontInfo* output)
{
    dw::Layout* state=self.state;
    if (!state || !state.shaped || !output || index>=state.shaped.counts.fonts) return false;
    *output=state.shaped.faces[index].info; return true;
}
fn uint Layout.shaped_font_family(&self,uint index,char[] output)
{
    dw::Layout* state=self.state;
    return state && state.shaped && index<state.shaped.counts.fonts ? dw::shaped_family(state.shaped.faces[index].face,output) : 0;
}
fn bool Layout.shaped_glyph_metrics(&self,uint font,uint glyph,text::GlyphMeasurements* output)
{
    dw::Layout* state=self.state;
    if (!state || !state.shaped || !output || font>=state.shaped.counts.fonts) return false;
    dw::ShapedFace* face=&state.shaped.faces[font];
    if (glyph>=face.info.glyph_count) return false;
    ushort id=(ushort)glyph; dw::NativeGlyphMetrics metrics;
    if (((dw::ReadGlyphMetrics)face.face.table[slots::IDWRITEFONTFACE_GETDESIGNGLYPHMETRICS])(face.face,&id,1,&metrics,0)<0) return false;
    *output=dw::glyph_value(metrics,glyph,1); return true;
}

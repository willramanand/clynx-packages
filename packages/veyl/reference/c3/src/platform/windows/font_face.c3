// Private retained primary-face adapter for copied C3 text service queries.
module platform::windows::dwrite @private;
import text @public, platform::windows::dwrite::slots @public;
struct NativeFace { Object* face; uint count; }
alias ReadGlyphCount=fn ushort(Object*);
fn void NativeFace.close(&self) { release(&self.face); self.count=0; }
fn bool NativeFace.open(&self,text::Font font,bool* missing=null)
{
    if (missing) *missing=false;
    if (self.face) return false;
    Object* factory; defer release(&factory);
    int status=create_factory(0,&factory_guid,&factory);
    if (!acquired(status,factory)) return false;
    RangeFont family; defer family.close(); ushort[128] wide;
    if (!family.open(factory,font,wide[..],missing) || !family_face(family.collection,font,&self.face)) return false;
    self.count=((ReadGlyphCount)self.face.table[slots::IDWRITEFONTFACE_GETGLYPHCOUNT])(self.face);
    return self.count>0;
}

module text::backend;
import text, platform::windows::dwrite @public, platform::windows::dwrite::slots @public;
alias dw=module platform::windows::dwrite;
fn bool FaceData.open(&self,text::Font font,bool* missing=null)
{
    if (missing) *missing=false;
    if (self.state) return false;
    dw::NativeFace* state=mem::new(dw::NativeFace);
    if (!state.open(font,missing)) { state.close(); mem::free(state); return false; }
    self.state=state; return true;
}
fn void FaceData.close(&self)
{
    dw::NativeFace* state=self.state;
    if (state) { state.close(); mem::free(state); self.state=null; }
}
fn bool FaceData.metrics(&self,text::FontMetrics* output)
{ dw::NativeFace* state=self.state; return state && dw::face_metrics(state.face,output); }
fn uint FaceData.glyph_count(&self)
{ dw::NativeFace* state=self.state; return state ? state.count : 0; }
fn bool FaceData.glyph_index(&self,uint scalar,uint* output)
{
    dw::NativeFace* state=self.state;
    if (!state || !output) return false;
    ushort glyph;
    if (((dw::GlyphIndex)state.face.table[slots::IDWRITEFONTFACE_GETGLYPHINDICES])(state.face,&scalar,1,&glyph)<0 || glyph>=state.count) return false;
    *output=glyph; return true;
}
fn bool FaceData.glyph_metrics(&self,uint index,text::GlyphMeasurements* output)
{
    dw::NativeFace* state=self.state;
    if (!state || !output || index>=state.count) return false;
    ushort glyph=(ushort)index; dw::NativeGlyphMetrics metrics;
    if (((dw::ReadGlyphMetrics)state.face.table[slots::IDWRITEFONTFACE_GETDESIGNGLYPHMETRICS])(state.face,&glyph,1,&metrics,0)<0) return false;
    *output=dw::glyph_value(metrics,index,1); return true;
}

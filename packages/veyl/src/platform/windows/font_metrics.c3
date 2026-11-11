// Metric mapping adapted from GPUI Windows direct_write.rs, pinned in
// docs/port-map.md. Copyright Zed Industries, Apache-2.0.
module platform::windows::dwrite @private;
import text @public, platform::windows::dwrite::slots @public;
struct NativeFontMetrics
{
    ushort units,ascent,descent; short gap; ushort cap,xheight;
    short underline; ushort underline_thickness; short strike; ushort strike_thickness;
    short left,top,right,bottom; short[8] script; int has_typographic;
}
struct NativeGlyphMetrics { int left; uint advance_width; int right,top; uint advance_height; int bottom,vertical_origin; }
alias MatchFont=fn int(Object*,uint,uint,uint,Object**);
alias QueryObject=fn int(Object*,Guid*,Object**);
alias ReadFontMetrics=fn void(Object*,NativeFontMetrics*);
alias GlyphIndex=fn int(Object*,uint*,uint,ushort*);
alias ReadGlyphMetrics=fn int(Object*,ushort*,uint,NativeGlyphMetrics*,int);
Guid font_face1_guid={0xa71efdb4,0x9fdb,0x4838,{0xad,0x90,0xcf,0xc3,0xbe,0x8c,0x3d,0xaf}};
fn bool Layout.face(&self,Object** output)
{
    *output=null;
    if (!self.collection || !self.format || !self.layout) return false;
    return family_face(self.collection,self.selected,output);
}
fn bool family_face(Object* collection,text::Font selected,Object** output)
{
    *output=null;
    if (!collection) return false;
    ushort[128] wide;
    int length=to_utf16(65001,8,&selected.storage[0],(int)selected.length,&wide[0],127);
    if (length<=0) return false;
    wide[length]=0;
    uint index; int exists;
    if (((FindFamily)collection.table[slots::IDWRITEFONTCOLLECTION_FINDFAMILYNAME])(collection,&wide[0],&index,&exists)<0 || !exists) return false;
    Object* family; Object* font; Object* base;
    defer { release(&base); release(&font); release(&family); }
    int status=((FamilyAt)collection.table[slots::IDWRITEFONTCOLLECTION_GETFONTFAMILY])(collection,index,&family);
    if (!acquired(status,family)) return false;
    status=((MatchFont)family.table[slots::IDWRITEFONTFAMILY_GETFIRSTMATCHINGFONT])(family,selected.weight,(uint)selected.stretch,(uint)selected.slant,&font);
    if (!acquired(status,font)) return false;
    status=((CreateObject)font.table[slots::IDWRITEFONT_CREATEFONTFACE])(font,&base);
    if (!acquired(status,base)) return false;
    status=((QueryObject)base.table[0])(base,&font_face1_guid,output);
    return acquired(status,*output);
}
fn bool Layout.read_font_metrics(&self,text::FontMetrics* output)
{
    Object* face; defer release(&face);
    if (!self.face(&face)) return false;
    return face_metrics(face,output);
}
fn bool face_metrics(Object* face,text::FontMetrics* output)
{
    if (!face || !output) return false;
    NativeFontMetrics metrics;
    ((ReadFontMetrics)face.table[slots::IDWRITEFONTFACE1_GETMETRICS])(face,&metrics);
    if (!metrics.units || metrics.right<metrics.left || metrics.top<metrics.bottom) return false;
    *output={.units_per_em=metrics.units,.ascent=(float)metrics.ascent,.descent=-(float)metrics.descent,.line_gap=(float)metrics.gap,
        .underline_position=(float)metrics.underline,.underline_thickness=(float)metrics.underline_thickness,.cap_height=(float)metrics.cap,.x_height=(float)metrics.xheight,
        .bounding_box={(float)metrics.left,(float)metrics.bottom,(float)((int)metrics.right-(int)metrics.left),(float)((int)metrics.top-(int)metrics.bottom)}};
    return true;
}
fn bool Layout.read_character_metrics(&self,uint scalar,uint pixels,text::GlyphMeasurements* output)
{
    Object* face; defer release(&face);
    if (!self.face(&face)) return false;
    NativeFontMetrics font;
    ((ReadFontMetrics)face.table[slots::IDWRITEFONTFACE1_GETMETRICS])(face,&font);
    if (!font.units) return false;
    ushort glyph;
    if (((GlyphIndex)face.table[slots::IDWRITEFONTFACE_GETGLYPHINDICES])(face,&scalar,1,&glyph)<0) return false;
    NativeGlyphMetrics metrics;
    if (((ReadGlyphMetrics)face.table[slots::IDWRITEFONTFACE_GETDESIGNGLYPHMETRICS])(face,&glyph,1,&metrics,0)<0) return false;
    double factor=(double)pixels/(double)font.units;
    // Use wide arithmetic for the checked native-to-value boundary.
    *output=glyph_value(metrics,glyph,factor);
    return true;
}

fn text::GlyphMeasurements glyph_value(NativeGlyphMetrics metrics,uint glyph,double factor)
{
    return {.glyph_index=glyph,.advance_x=(float)((double)metrics.advance_width*factor),.advance_y=0,
        .bounds={(float)((double)metrics.left*factor),
                 (float)(((double)metrics.vertical_origin+(double)metrics.bottom-(double)metrics.advance_height)*factor),
                 (float)(((double)metrics.advance_width-(double)metrics.left-(double)metrics.right)*factor),
                 (float)(((double)metrics.advance_height-(double)metrics.top-(double)metrics.bottom)*factor)},.missing=glyph == 0};

}

module text::backend;
import text, platform::windows::dwrite @public;
alias dw=module platform::windows::dwrite;
fn bool Layout.font_metrics(&self,text::FontMetrics* output)
{ dw::Layout* state=self.state; return state && state.read_font_metrics(output); }
fn bool Layout.character_metrics(&self,uint scalar,uint pixels,text::GlyphMeasurements* output)
{ dw::Layout* state=self.state; return state && state.read_character_metrics(scalar,pixels,output); }

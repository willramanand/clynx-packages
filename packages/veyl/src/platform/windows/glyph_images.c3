// Private per-glyph image metadata and independent singleton color translation.
// Adapted probe: Zed GPUI direct_write.rs1754+, pinned f0d896f2c18a543335eb155f729d36b624695591,
// blob82ff963c1d7136af3d387f05169f9f3fcbcc0455, Apache-2.0.
module platform::windows::dwrite @private;
import text @public, text::backend @public, platform::windows::dwrite::slots @public;
Guid font_face4_guid={0x27f2a904,0x4eb8,0x441d,{0x96,0x78,0x05,0x63,0xf5,0x3e,0x3e,0x2f}};
const int IMAGE_NO_INTERFACE=-2147467262;
const uint GLYPH_IMAGE_FORMAT_MASK=0x1ff;
// Exactly the pinned GPUI probe policy: COLR | SVG | PNG | JPEG | BGRA.
// TIFF and COLR paint trees remain advertised metadata, outside this probe.
const uint GLYPH_COLOR_PROBE_FORMATS=0xbc;
alias ReadGlyphFormats=fn int(Object*,ushort,uint,uint,uint*);
alias ImageResult=text::backend::GlyphImageResult;
struct GlyphImageApi { QueryObject query; ReadGlyphFormats formats; TranslateColor translate; }
fn int image_query(Object* object,Guid* guid,Object** output) @private
    => ((QueryObject)object.table[0])(object,guid,output);
fn int image_formats(Object* face,ushort glyph,uint first,uint last,uint* output) @private
    => ((ReadGlyphFormats)face.table[slots::IDWRITEFONTFACE4_GETGLYPHIMAGEFORMATS])(face,glyph,first,last,output);
fn int image_translate(Object* factory,NativePoint origin,GlyphRun* run,GlyphDescription* description,uint formats,uint measuring,Matrix* transform,uint palette,Object** output) @private
    => ((TranslateColor)factory.table[slots::IDWRITEFACTORY4_TRANSLATECOLORGLYPHRUN])(factory,origin,run,description,formats,measuring,transform,palette,output);
GlyphImageApi glyph_image_api={&image_query,&image_formats,&image_translate};
// Shaping uses translation success at the pinned 14-em probe size, rather
// than Face4's optional advertised image formats or the shaped run size.
fn bool is_color_glyph(Object* original_factory,Object* face,ushort glyph) @private
{
    if (!original_factory || !face || !glyph_image_api.query || !glyph_image_api.translate) return false;
    Object* factory; Object* enumerator;
    defer { release(&enumerator); release(&factory); }
    int status=glyph_image_api.query(original_factory,&factory4_guid,&factory);
    if (!acquired(status,factory)) return false;
    float advance=0; GlyphOffset offset;
    GlyphRun singleton={.face=face,.size=14,.count=1,.indices=&glyph,.advances=&advance,.offsets=&offset};
    status=glyph_image_api.translate(factory,{0,0},&singleton,null,GLYPH_COLOR_PROBE_FORMATS,0,null,0,&enumerator);
    (void)acquired(status,enumerator);
    return status>=0;
}
fn text::backend::GlyphImageResult Layout.read_glyph_image_info(&self,uint font,uint glyph,uint ppem,text::GlyphImageInfo* output)
{
    if (!self.shaped || !self.factory || !output || font>=self.shaped.counts.fonts ||
        glyph>=self.shaped.faces[font].info.glyph_count || !ppem || ppem>1000000) return ImageResult.FAILED;
    if (!glyph_image_api.query || !glyph_image_api.formats || !glyph_image_api.translate) return ImageResult.UNAVAILABLE;
    Object* face; Object* factory; Object* enumerator;
    defer { release(&enumerator); release(&factory); release(&face); }
    int status=glyph_image_api.query(self.shaped.faces[font].face,&font_face4_guid,&face);
    bool opened=acquired(status,face);
    if (!opened) return status==IMAGE_NO_INTERFACE && !face ? ImageResult.UNAVAILABLE : ImageResult.FAILED;
    uint formats=uint::max;
    status=glyph_image_api.formats(face,(ushort)glyph,ppem,ppem,&formats);
    if (status<0 || (formats & ~GLYPH_IMAGE_FORMAT_MASK)) return ImageResult.FAILED;
    status=glyph_image_api.query(self.factory,&factory4_guid,&factory);
    opened=acquired(status,factory);
    if (!opened) return status==IMAGE_NO_INTERFACE && !factory ? ImageResult.UNAVAILABLE : ImageResult.FAILED;
    ushort index=(ushort)glyph; float advance=0; GlyphOffset offset;
    GlyphRun singleton={.face=face,.size=(float)ppem,.count=1,.indices=&index,.advances=&advance,.offsets=&offset};
    status=glyph_image_api.translate(factory,{0,0},&singleton,null,GLYPH_COLOR_PROBE_FORMATS,0,null,0,&enumerator);
    opened=acquired(status,enumerator);
    bool translated=false;
    if (status==COLOR_ABSENT)
    {
        if (enumerator) return ImageResult.FAILED;
    }
    else
    {
        if (!opened) return ImageResult.FAILED;
        translated=true;
    }
    text::GlyphImageInfo result={
        .advertised={.truetype=(formats&1)!=0,.cff=(formats&2)!=0,.colr=(formats&4)!=0,.svg=(formats&8)!=0,
            .png=(formats&16)!=0,.jpeg=(formats&32)!=0,.tiff=(formats&64)!=0,.bgra=(formats&128)!=0,.colr_paint_tree=(formats&256)!=0},
        .missing=glyph==0,.color_translation=translated};
    *output=result; return ImageResult.OK;
}

module text::backend;
import text, platform::windows::dwrite @public;
alias dw=module platform::windows::dwrite;
fn GlyphImageResult Layout.shaped_glyph_image_info(&self,uint font,uint glyph,uint ppem,text::GlyphImageInfo* output)
{
    dw::Layout* state=self.state;
    return state ? state.read_glyph_image_info(font,glyph,ppem,output) : GlyphImageResult.FAILED;
}

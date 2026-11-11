// Unicode coverage mappings followed by system defaults adapt pinned GPUI
// gpui_windows/direct_write.rs. Zed Industries, Apache-2.0. Bundled sources and
// explicit checked C3 owner/pin conventions are original extensions.
module platform::windows::dwrite @private;
import text @public, platform::windows::dwrite::slots @public;
struct NativeUnicodeRange { uint first,last; }
struct NativeFallback { Object* fallback; }
alias ReadUnicodeRanges=fn int(Object*,uint,NativeUnicodeRange*,uint*);
alias AddFallbackMapping=fn int(Object*,NativeUnicodeRange*,uint,ushort**,uint,Object*,ushort*,ushort*,float);
alias AddFallbackMappings=fn int(Object*,Object*);
alias SetFallback=fn int(Object*,Object*);
Guid format1_guid={0x5f174b49,0x0d8b,0x4cfb,{0x8b,0xca,0xf1,0xcc,0xe9,0xd0,0x6c,0x67}};
Guid layout2_guid={0x1093c18f,0x8d5e,0x43f0,{0xb0,0x64,0x09,0x17,0x31,0x1b,0x52,0x5e}};
const int RANGE_BUFFER_SMALL=-2147024774; // HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER)
const uint NATIVE_RANGE_LIMIT=4096;
fn void NativeFallback.close(&self) { release(&self.fallback); }
fn bool append_fallback(Object* factory,Object* builder,text::Font selected)
{
    RangeFont family; defer family.close(); ushort[128] name;
    // Pinned GPUI skips unavailable fallback family names. Primary family
    // existence keeps its existing strict failure contract.
    if (!family.open(factory,selected,name[..])) return !text::sourced(selected);
    Object* face; defer release(&face);
    if (!family_face(family.collection,selected,&face)) return false;
    uint count;
    int status=((ReadUnicodeRanges)face.table[slots::IDWRITEFONTFACE1_GETUNICODERANGES])(face,0,null,&count);
    if ((status<0 && status!=RANGE_BUFFER_SMALL) || count>NATIVE_RANGE_LIMIT) return false;
    if (!count) return true;
    NativeUnicodeRange[] ranges=mem::new_array(NativeUnicodeRange,count); defer mem::free(ranges);
    uint actual;
    status=((ReadUnicodeRanges)face.table[slots::IDWRITEFONTFACE1_GETUNICODERANGES])(face,count,ranges.ptr,&actual);
    if (status<0 || !actual || actual>count) return false;
    foreach (i,range : ranges[:actual])
    {
        if (range.first>range.last || range.last>0x10ffff || (i && ranges[i-1].last>=range.first)) return false;
    }
    ushort* pointer=&name[0];
    return ((AddFallbackMapping)builder.table[slots::IDWRITEFONTFALLBACKBUILDER_ADDMAPPING])(builder,ranges.ptr,actual,&pointer,1,family.collection,null,null,1)>=0;
}
fn bool NativeFallback.open(&self,text::Font[] families)
{
    if (self.fallback || families.len>text::FALLBACK_FAMILY_LIMIT) return false;
    Object* factory; defer release(&factory);
    int status=create_factory(0,&factory5_guid,&factory);
    if (!acquired(status,factory)) return false;
    return self.build(factory,families);
}
fn bool NativeFallback.build(&self,Object* factory,text::Font[] families)
{
    if (self.fallback || !factory || families.len>text::FALLBACK_FAMILY_LIMIT) return false;
    Object* builder; Object* system;
    defer { release(&system); release(&builder); }
    int status=((CreateObject)factory.table[slots::IDWRITEFACTORY2_CREATEFONTFALLBACKBUILDER])(factory,&builder);
    if (!acquired(status,builder)) return false;
    foreach (font : families) if (!append_fallback(factory,builder,font)) return false;
    status=((CreateObject)factory.table[slots::IDWRITEFACTORY2_GETSYSTEMFONTFALLBACK])(factory,&system);
    if (!acquired(status,system)) return false;
    if (((AddFallbackMappings)builder.table[slots::IDWRITEFONTFALLBACKBUILDER_ADDMAPPINGS])(builder,system)<0) return false;
    status=((CreateObject)builder.table[slots::IDWRITEFONTFALLBACKBUILDER_CREATEFONTFALLBACK])(builder,&self.fallback);
    return acquired(status,self.fallback);
}
fn bool Layout.apply_fallbacks(&self,text::Font font)
{
    if (!text::sourced_fallbacks(font)) return true;
    text::FontFallbacks? pin=font.fallbacks.upgrade(); if (catch pin) return false;
    self.fallback_pin=pin;
    NativeFallback* fallback=text::fallback_resource(self.fallback_pin)!!.data.state;
    if (!fallback || !fallback.fallback) return false;
    Object* format; defer release(&format);
    int status=((QueryObject)self.format.table[0])(self.format,&format1_guid,&format);
    if (!acquired(status,format)) return false;
    return ((SetFallback)format.table[slots::IDWRITETEXTFORMAT1_SETFONTFALLBACK])(format,fallback.fallback)>=0;
}

module text::backend;
import platform::windows::dwrite @public, text;
alias dw=module platform::windows::dwrite;
fn bool FallbackData.open(&self,text::Font[] families)
{
    if (self.state) return false;
    dw::NativeFallback* state=mem::new(dw::NativeFallback);
    if (!state.open(families)) { state.close(); mem::free(state); return false; }
    self.state=state; return true;
}
fn void FallbackData.close(&self)
{
    dw::NativeFallback* state=self.state;
    if (state) { state.close(); mem::free(state); self.state=null; }
}

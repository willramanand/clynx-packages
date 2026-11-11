// Selected single-layout/ranged font application adapted from pinned GPUI
// gpui_windows/direct_write.rs, Zed Industries, Apache-2.0. Private native ABI.
module platform::windows::dwrite;
import platform::windows::dwrite::slots @public, text @public;
alias slots=module platform::windows::dwrite::slots;
struct RangeFont { Object* collection; Object* typography; text::FontFile pin; }
alias SetCollection=fn int(Object*,Object*,TextRange);
alias SetFamily=fn int(Object*,ushort*,TextRange);
alias SetFace=fn int(Object*,uint,TextRange);
fn void RangeFont.close(&self)
{ release(&self.typography); release(&self.collection); self.pin.dispose(); }
fn bool RangeFont.open(&self,Object* factory,text::Font font,ushort[] family,bool* missing=null)
{
    if (missing) *missing=false;
    if (self.collection || self.typography || self.pin.registry || family.len<128) return false;
    text::Font? selected=text::canonical_font(font); if (catch selected) return false;
    int length=to_utf16(65001,8,&selected.storage[0],(int)selected.length,family.ptr,127);
    if (length<=0) return false; family[length]=0;
    if (text::sourced(selected))
    {
        text::FontFile? pin=selected.source.upgrade(); if (catch pin) return false; self.pin=pin;
        FontCollection* source=text::font_resource(self.pin)!!.data.state;
        self.collection=source.collection;
        (void)((AddRef)self.collection.table[1])(self.collection); live_objects++;
    }
    else
    {
        int status=((GetCollection)factory.table[slots::IDWRITEFACTORY_GETSYSTEMFONTCOLLECTION])(factory,&self.collection,0);
        if (!acquired(status,self.collection)) return false;
    }
    return lookup_family(self.collection,family.ptr,missing);
}
fn bool lookup_family(Object* collection,ushort* family,bool* missing=null)
{
    if (missing) *missing=false;
    uint index; int exists;
    int status=((FindFamily)collection.table[slots::IDWRITEFONTCOLLECTION_FINDFAMILYNAME])(collection,family,&index,&exists);
    if (status<0) return false;
    if (missing) *missing=!exists;
    return exists!=0;
}
fn bool apply_run(Object* layout,Object* collection,ushort* family,text::Font font,TextRange range)
{
    if (((SetCollection)layout.table[slots::IDWRITETEXTLAYOUT_SETFONTCOLLECTION])(layout,collection,range)<0) return false;
    if (((SetFamily)layout.table[slots::IDWRITETEXTLAYOUT_SETFONTFAMILYNAME])(layout,family,range)<0) return false;
    if (((SetFace)layout.table[slots::IDWRITETEXTLAYOUT_SETFONTWEIGHT])(layout,font.weight,range)<0) return false;
    if (((SetFace)layout.table[slots::IDWRITETEXTLAYOUT_SETFONTSTYLE])(layout,(uint)font.slant,range)<0) return false;
    return ((SetFace)layout.table[slots::IDWRITETEXTLAYOUT_SETFONTSTRETCH])(layout,(uint)font.stretch,range)>=0;
}
fn bool Layout.open_runs(&self,ushort[] value,uint size,text::FontRuns runs,uint[] lengths)
{
    if (runs.count>text::FONT_RUN_LIMIT || lengths.len != runs.count || (!runs.count && value.len)) return false;
    uint total=0;
    foreach (length : lengths) { if (!length || length>value.len-total) return false; total+=length; }
    if (total != value.len) return false;
    if (!self.open_font(value,size,runs.count ? runs.entries[0].font : (text::Font){})) return false;
    uint offset=runs.count ? lengths[0] : 0;
    for (uint i=1;i<runs.count;i++)
    {
        RangeFont* entry=&self.range_fonts[i]; ushort[128] family;
        text::Font font=runs.entries[i].font;
        if (!entry.open(self.factory,font,family[..])) return false;
        TextRange range={offset,lengths[i]}; offset+=lengths[i];
        if (!apply_run(self.layout,entry.collection,&family[0],font,range)) return false;
        if (!apply_features_range(self.factory,self.layout,font.features,range,&entry.typography)) return false;
    }
    return self.refresh_metrics();
}

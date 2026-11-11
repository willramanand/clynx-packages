// Private DirectWrite 5 in-memory collection backend, no global font installation.
module platform::windows::dwrite @private;
import platform::windows::dwrite::slots @public, libc;
alias CreateObject=fn int(Object*,Object**);
alias LoaderRegistration=fn int(Object*,Object*);
alias MemoryReference=fn int(Object*,Object*,void*,uint,Object*,Object**);
alias AddFile=fn int(Object*,Object*);
alias CollectionFromSet=fn int(Object*,Object*,Object**);
alias FamilyAt=fn int(Object*,uint,Object**);
alias StringLength=fn int(Object*,uint,uint*);
alias LocalizedString=fn int(Object*,uint,ushort*,uint);
alias LocaleIndex=fn int(Object*,ushort*,uint*,int*);
extern fn int from_utf16(uint codepage,uint flags,ushort* source,int length,char* output,int capacity,char* fallback,int* substituted) @cname("WideCharToMultiByte");
Guid factory5_guid={0x958db99a,0xbe2a,0x4f09,{0xaf,0x7d,0x65,0x18,0x98,0x03,0xd1,0xd3}};
struct FontCollection { Object* factory; Object* loader; Object* collection; bool registered; }
fn void FontCollection.close(&self)
{
    release(&self.collection);
    if (self.registered)
    {
        if (((LoaderRegistration)self.factory.table[slots::IDWRITEFACTORY_UNREGISTERFONTFILELOADER])(self.factory,self.loader) < 0) libc::abort();
        self.registered=false;
    }
    release(&self.loader); release(&self.factory);
}
fn bool FontCollection.open(&self,char[] bytes)
{
    if (self.factory || !bytes.len || bytes.len > 16*1024*1024) return false;
    Object* file; Object* builder; Object* set;
    defer { release(&set); release(&builder); release(&file); }
    int status=create_factory(0,&factory5_guid,&self.factory); // shared text/loader context; per-resource registration lifetime
    if (!acquired(status,self.factory)) return false;
    status=((CreateObject)self.factory.table[slots::IDWRITEFACTORY5_CREATEINMEMORYFONTFILELOADER])(self.factory,&self.loader);
    if (!acquired(status,self.loader)) return false;
    if (((LoaderRegistration)self.factory.table[slots::IDWRITEFACTORY_REGISTERFONTFILELOADER])(self.factory,self.loader)<0) return false;
    self.registered=true;
    // A null owner asks DirectWrite to copy the caller's bytes.
    status=((MemoryReference)self.loader.table[slots::IDWRITEINMEMORYFONTFILELOADER_CREATEINMEMORYFONTFILEREFERENCE])(self.loader,self.factory,bytes.ptr,(uint)bytes.len,null,&file);
    if (!acquired(status,file)) return false;
    status=((CreateObject)self.factory.table[slots::IDWRITEFACTORY5_CREATEFONTSETBUILDER])(self.factory,&builder);
    if (!acquired(status,builder)) return false;
    if (((AddFile)builder.table[slots::IDWRITEFONTSETBUILDER1_ADDFONTFILE])(builder,file)<0) return false;
    status=((CreateObject)builder.table[slots::IDWRITEFONTSETBUILDER_CREATEFONTSET])(builder,&set);
    if (!acquired(status,set)) return false;
    status=((CollectionFromSet)self.factory.table[slots::IDWRITEFACTORY3_CREATEFONTCOLLECTIONFROMFONTSET])(self.factory,set,&self.collection);
    return acquired(status,self.collection) && self.family_count()>0;
}
fn uint FontCollection.family_count(&self)
    => self.collection ? ((GetFaceValue)self.collection.table[slots::IDWRITEFONTCOLLECTION_GETFONTFAMILYCOUNT])(self.collection) : 0;
fn bool FontCollection.contains(&self,String family)
{
    bool exists;
    return self.find_family(family,&exists) && exists;
}
fn bool FontCollection.find_family(&self,String family,bool* exists)
{
    if (!exists || !self.collection || !family.len || family.len>127) return false;
    *exists=false; ushort[128] wide;
    if (!family_to_utf16(family,wide[..])) return false;
    bool missing;
    bool found=lookup_family(self.collection,&wide[0],&missing);
    if (!found && !missing) return false;
    *exists=found; return true;
}
fn uint FontCollection.family(&self,uint index,char[] output)
{
    if (index>=self.family_count()) return 0;
    Object* family; Object* names;
    defer { release(&names); release(&family); }
    int status=((FamilyAt)self.collection.table[slots::IDWRITEFONTCOLLECTION_GETFONTFAMILY])(self.collection,index,&family);
    if (!acquired(status,family)) return 0;
    status=((CreateObject)family.table[slots::IDWRITEFONTFAMILY_GETFAMILYNAMES])(family,&names);
    if (!acquired(status,names)) return 0;
    if (!((GetFaceValue)names.table[slots::IDWRITELOCALIZEDSTRINGS_GETCOUNT])(names)) return 0;
    ushort[6] locale={'e','n','-','u','s',0}; uint chosen; int exists;
    if (((LocaleIndex)names.table[slots::IDWRITELOCALIZEDSTRINGS_FINDLOCALENAME])(names,&locale[0],&chosen,&exists)<0) return 0;
    if (!exists) chosen=0;
    uint length;
    if (((StringLength)names.table[slots::IDWRITELOCALIZEDSTRINGS_GETSTRINGLENGTH])(names,chosen,&length)<0 || !length || length>127) return 0;
    ushort[128] wide;
    if (((LocalizedString)names.table[slots::IDWRITELOCALIZEDSTRINGS_GETSTRING])(names,chosen,&wide[0],length+1)<0) return 0;
    int count=from_utf16(65001,0,&wide[0],(int)length,output.ptr,(int)output.len,null,null);
    return count>0 ? (uint)count : 0;
}

module text::backend;
import platform::windows::dwrite @public;
alias dw=module platform::windows::dwrite;
fn bool FontData.open(&self,char[] bytes)
{
    if (self.state) return false;
    dw::FontCollection* data=mem::new(dw::FontCollection);
    if (!data.open(bytes)) { data.close(); mem::free(data); return false; }
    self.state=data; return true;
}
fn void FontData.close(&self)
{
    if (!self.state) return;
    dw::FontCollection* data=self.state;
    data.close(); mem::free(data); self.state=null;
}
fn uint FontData.family_count(&self) { dw::FontCollection* data=self.state; return data ? data.family_count() : 0; }
fn uint FontData.family(&self,uint index,char[] output) { dw::FontCollection* data=self.state; return data ? data.family(index,output) : 0; }
fn bool FontData.contains(&self,String name) { dw::FontCollection* data=self.state; return data && data.contains(name); }
fn bool FontData.find_family(&self,String name,bool* exists)
{ dw::FontCollection* data=self.state; return data && data.find_family(name,exists); }

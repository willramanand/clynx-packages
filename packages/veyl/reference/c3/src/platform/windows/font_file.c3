// Private DirectWrite 5 in-memory collection backend, no global font installation.
module platform::windows::dwrite @private;
import platform::windows::dwrite::slots @public, platform, libc, std::atomic;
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
struct MemoryRegion { void* base; void* allocation_base; uint allocation_protect; ushort partition; usz size; uint state, protect, type; }
extern fn usz query_memory(void* address,MemoryRegion* info,usz length) @cname("VirtualQuery");
// Borrowed bytes must sit in committed, image-backed (loaded module), read-only
// pages: rejects heap/stack buffers and writable data. Images can still be
// unloaded (FreeLibrary), so this narrows misuse without proving lifetime.
fn bool image_read_only(char[] bytes)
{
    usz cursor=(usz)bytes.ptr; usz end=cursor+bytes.len;
    if (end<cursor) return false;
    while (cursor<end)
    {
        MemoryRegion info;
        if (query_memory((void*)cursor,&info,MemoryRegion::size)!=MemoryRegion::size) return false;
        if (info.state!=0x1000 || info.type!=0x1000000) return false; // MEM_COMMIT, MEM_IMAGE
        if (info.protect & 0x100 || (info.protect & 0xff)!=0x02 && (info.protect & 0xff)!=0x20) return false; // no PAGE_GUARD; READONLY or EXECUTE_READ only
        usz region_end=(usz)info.base+info.size;
        if (region_end<=cursor) return false;
        cursor=region_end;
    }
    return true;
}
Guid factory5_guid={0x958db99a,0xbe2a,0x4f09,{0xaf,0x7d,0x65,0x18,0x98,0x03,0xd1,0xd3}};
// IUnknown owner passed to CreateInMemoryFontFileReference so DirectWrite
// borrows the bytes instead of copying them. DirectWrite AddRefs it per file
// reference and drops it when its last file/face/loader user goes away, which
// may happen on any thread that releases a DirectWrite object. The refcount
// is atomic and final release only frees libc memory, so no main-thread C3
// state (lease registries, C3 allocator) is touched from that path.
alias OwnerQuery=fn int(FontBytesOwner*,Guid*,void**);
alias OwnerRef=fn uint(FontBytesOwner*);
struct FontBytesOwnerTable { OwnerQuery query; OwnerRef add, release; }
struct FontBytesOwner { FontBytesOwnerTable* table; uint refs; char* bytes; usz len; bool owned; }
// Diagnostics: owners created, finally released, last final-release thread,
// total bytes copied into owners (borrowing owners add none).
Atomic{uint} font_owners_created;
Atomic{uint} font_owners_released;
Atomic{uint} font_owner_release_thread;
Atomic{usz} font_owner_copied_bytes;
fn int owner_query(FontBytesOwner* self,Guid* iid,void** result)
{
    if (!result) return -2147467261; // E_POINTER
    if (!iid || !equals(*iid,unknown_guid)) { *result=null; return -2147467262; } // E_NOINTERFACE
    (void)owner_add(self); *result=self; return 0;
}
fn uint owner_add(FontBytesOwner* self) => atomic::fetch_add(&self.refs,(uint)1)+1;
fn uint owner_release(FontBytesOwner* self)
{
    uint previous=atomic::fetch_sub(&self.refs,(uint)1);
    if (previous==0) libc::abort(); // over-release is a DirectWrite/bridge bug, never recoverable
    if (previous>1) return previous-1;
    font_owner_release_thread.store(platform::thread_id());
    if (self.owned) libc::free(self.bytes);
    libc::free(self);
    font_owners_released.add(1);
    return 0;
}
FontBytesOwnerTable font_bytes_owner_table={&owner_query,&owner_add,&owner_release};
// Copying owners take one libc copy that lives until DirectWrite's final
// Release; borrowing owners reference caller bytes that must outlive the process.
fn FontBytesOwner* new_font_bytes_owner(char[] bytes,bool borrow)
{
    FontBytesOwner* owner=libc::malloc(FontBytesOwner::size);
    if (!owner) return null;
    *owner={.table=&font_bytes_owner_table,.refs=1,.len=bytes.len,.owned=!borrow};
    owner.bytes=bytes.ptr;
    if (!borrow)
    {
        owner.bytes=libc::malloc(bytes.len);
        if (!owner.bytes) { libc::free(owner); return null; }
        libc::memcpy(owner.bytes,bytes.ptr,bytes.len);
        font_owner_copied_bytes.add(bytes.len);
    }
    font_owners_created.add(1);
    return owner;
}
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
fn bool FontCollection.open(&self,char[] bytes,bool borrow=false)
{
    if (self.factory || !bytes.len || bytes.len > 16*1024*1024) return false;
    if (borrow && !image_read_only(bytes)) return false;
    Object* file; Object* builder; Object* set; FontBytesOwner* owner;
    defer { release(&set); release(&builder); release(&file); if (owner) (void)owner_release(owner); }
    int status=create_factory(0,&factory5_guid,&self.factory); // shared text/loader context; per-resource registration lifetime
    if (!acquired(status,self.factory)) return false;
    status=((CreateObject)self.factory.table[slots::IDWRITEFACTORY5_CREATEINMEMORYFONTFILELOADER])(self.factory,&self.loader);
    if (!acquired(status,self.loader)) return false;
    if (((LoaderRegistration)self.factory.table[slots::IDWRITEFACTORY_REGISTERFONTFILELOADER])(self.factory,self.loader)<0) return false;
    self.registered=true;
    // A null owner would make DirectWrite copy the bytes. The owner instead
    // keeps one buffer alive (or vouches for static bytes) until DirectWrite's
    // final Release; our creation reference drops in the defer above.
    owner=new_font_bytes_owner(bytes,borrow);
    if (!owner) return false;
    status=((MemoryReference)self.loader.table[slots::IDWRITEINMEMORYFONTFILELOADER_CREATEINMEMORYFONTFILEREFERENCE])(self.loader,self.factory,owner.bytes,(uint)owner.len,(Object*)owner,&file);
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
fn bool FontData.open(&self,char[] bytes,bool borrow=false)
{
    if (self.state) return false;
    dw::FontCollection* data=mem::new(dw::FontCollection);
    if (!data.open(bytes,borrow)) { data.close(); mem::free(data); return false; }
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

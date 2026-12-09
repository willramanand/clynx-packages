// Explicit immutable C3 collections over private platform font sets.
// Native aggregation adapts pinned GPUI Windows add_fonts collection behavior;
// Zed Industries, Apache-2.0. C3 lease/source policy is original.
module text;
import ownership, ownership::lease @public, text::backend @public;
const FONT_SET_FILE_LIMIT=64;
struct FontSetData @private { backend::FontData data; FontFile[FONT_SET_FILE_LIMIT] files; uint count; }
struct FontSetResource @private { FontSetData* value; }
fn void FontSetResource.dispose(&self)
{
    if (self.value)
    {
        self.value.data.close();
        for (uint i=self.value.count;i>0;i--) self.value.files[i-1].dispose();
        mem::free(self.value);
    }
    *self={};
}
alias FontSetLeases=lease::Registry{FontSetResource};
alias FontSetOwner=lease::Owner{FontSetResource};
alias FontSetToken=lease::Weak{FontSetResource};
struct FontSet { FontRegistry* registry; FontSetOwner token; }
struct WeakFontSet { FontRegistry* registry; FontSetToken token; }
fn bool font_set_owner_present(FontSet value) @private
{ return value.registry || value.token.registry || value.token.registry_identity || value.token.lease || value.token.generation; }
fn FontSetData*? font_set_resource(FontSet value) @private
{
    if (!value.registry) return ownership::STALE_HANDLE~;
    font_registry_ok(value.registry)!;
    if (!value.registry.sets || value.token.registry!=value.registry.sets) return ownership::STALE_HANDLE~;
    return lease::access{FontSetResource}(value.token)!.value;
}
fn FontSet? make_font_set(FontRegistry* registry,FontFile[] files,bool system,FontSet base={}) @private
{
    font_registry_ok(registry)!;
    if (files.len>FONT_SET_FILE_LIMIT) return INVALID_TEXT~;
    FontSetData* original;
    if (font_set_owner_present(base)) original=font_set_resource(base)!;
    if (original && (uint)files.len>FONT_SET_FILE_LIMIT-original.count) return INVALID_TEXT~;
    FontSetResource work={mem::new(FontSetData)}; bool published=false;
    defer { if (!published) work.dispose(); }
    backend::FontData[FONT_SET_FILE_LIMIT+1] sources; uint source_count;
    if (original)
    {
        sources[source_count++]=original.data;
        foreach (file : original.files[:original.count])
        { work.value.files[work.value.count]=file.clone()!; work.value.count++; }
    }
    foreach (file : files)
    {
        work.value.files[work.value.count]=file.clone()!;
        uint index=work.value.count++;
        sources[source_count++]=font_resource(work.value.files[index])!.data;
    }
    if (system)
    { if (!work.value.data.open_system()) return TEXT_FAILED~; }
    else { if (!work.value.data.open_sources(sources[:source_count])) return TEXT_FAILED~; }
    if (!registry.sets) registry.sets=mem::new(FontSetLeases);
    FontSetOwner token=registry.sets.new(work)!; published=true;
    return {registry,token};
}
fn FontSet? font_set(FontRegistry* registry,FontFile[] files) => make_font_set(registry,files,false);
fn FontSet? extend_font_set(FontRegistry* registry,FontSet base,FontFile[] files) @private
    => make_font_set(registry,files,false,base);
fn FontSet? system_fonts(FontRegistry* registry) => make_font_set(registry,{},true);
fn FontSet? FontSet.clone(self) { (void)font_set_resource(self)!; return {self.registry,self.token.clone()!}; }
fn FontSet FontSet.take(&self) { FontSet value=*self; *self={}; return value; }
fn void? FontSet.release(&self) { (void)font_set_resource(*self)!; self.token.release()!; *self={}; }
fn void FontSet.dispose(&self) { if (self.registry) self.release()!!; }
fn WeakFontSet? FontSet.downgrade(self) { (void)font_set_resource(self)!; return {self.registry,self.token.downgrade()!}; }
fn FontSet? WeakFontSet.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    font_registry_ok(self.registry)!;
    if (!self.registry.sets || self.token.registry!=self.registry.sets) return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
fn uint? FontSet.family_count(self) => font_set_resource(self)!.data.family_count();
fn bool? FontSet.has_family(self,String family)
{
    FontSetData* value=font_set_resource(self)!; (void)font(family)!;
    bool exists;
    if (!value.data.find_family(family,&exists)) return TEXT_FAILED~;
    return exists;
}
fn uint? FontSet.copy_family(self,uint index,char[] output)
{
    FontSetData* value=font_set_resource(self)!; char[512] scratch;
    uint count=value.data.family(index,scratch[..]);
    if (!count) return INVALID_TEXT~;
    if (output.len<count) return TEXT_FULL~;
    foreach (i,byte : scratch[:count]) output[i]=byte;
    return count;
}
fn Font? FontSet.select(self,String family,uint weight=400,Slant slant=Slant.NORMAL,Stretch stretch=Stretch.NORMAL)
{
    Font value=font(family,weight,slant,stretch)!;
    if (!font_set_resource(self)!.data.contains(family)) return INVALID_TEXT~;
    value.source_set=self.downgrade()!; return value;
}

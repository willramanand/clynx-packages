// Sorted/unique font-name union follows pinned GPUI TextSystem::all_font_names,
// Zed Industries, Apache-2.0. Bounded copied snapshots and C3 leases are original.
module text;
import ownership, ownership::lease @public, text::backend @public, text::unicode;
const FONT_NAME_LIMIT=4096;
struct FamilyName @private { char[512] storage; uint length; }
struct FamilyNameSpan @private { uint offset,length; }
struct FontNamesResource @private { FamilyNameSpan[] names; char[] bytes; }
struct FontNamesStaging @private { FamilyName[] names; uint count; }
fn void FontNamesResource.dispose(&self) { mem::free(self.names); mem::free(self.bytes); *self={}; }
alias FontNamesLeases=lease::Registry{FontNamesResource};
alias FontNamesOwner=lease::Owner{FontNamesResource};
alias FontNamesToken=lease::Weak{FontNamesResource};
struct FontNames { FontRegistry* registry; FontNamesOwner token; }
struct WeakFontNames { FontRegistry* registry; FontNamesToken token; }
fn FontNamesResource*? font_names_resource(FontNames value) @private
{
    if (!value.registry) return ownership::STALE_HANDLE~;
    font_registry_ok(value.registry)!;
    if (!value.registry.names || value.token.registry!=value.registry.names) return ownership::STALE_HANDLE~;
    return lease::access{FontNamesResource}(value.token);
}
fn int compare_family_names(String a,String b) @private
{
    usz common=a.len<b.len ? (usz)a.len : (usz)b.len;
    for (usz i=0;i<common;i++)
    { if (a[i]<b[i]) return -1; if (a[i]>b[i]) return 1; }
    return a.len<b.len ? -1 : (a.len>b.len ? 1 : 0);
}
fn void? append_family_names(FontNamesStaging* output,backend::FontData* source,uint count) @private
{
    for (uint i=0;i<count;i++)
    {
        FamilyName selected; selected.length=source.family(i,selected.storage[..]);
        if (!selected.length || selected.length>=selected.storage.len || !text::unicode::single_line((String)selected.storage[:selected.length])) return TEXT_FAILED~;
        String name=(String)selected.storage[:selected.length]; uint position=0; bool duplicate=false;
        while (position<output.count)
        {
            FamilyName* other=&output.names[position];
            int order=compare_family_names(name,(String)other.storage[:other.length]);
            if (!order) { duplicate=true; break; }
            if (order<0) break;
            position++;
        }
        if (duplicate) continue;
        if (output.count==output.names.len) return TEXT_FULL~;
        for (uint at=output.count;at>position;at--) output.names[at]=output.names[at-1];
        output.names[position]=selected; output.count++;
    }
}
fn FontNames? TextSystem.all_font_names(&self,FontRegistry* registry)
{
    text_system_ok(self)!; font_registry_ok(registry)!;
    backend::FontData installed; defer installed.close();
    if (!installed.open_system()) return TEXT_FAILED~;
    uint installed_count=installed.family_count(); uint provider_count;
    FontSetData* provider;
    if (font_set_owner_present(self.state.provider))
    { provider=font_set_resource(self.state.provider)!; provider_count=provider.data.family_count(); }
    if (installed_count>FONT_NAME_LIMIT || provider_count>FONT_NAME_LIMIT) return TEXT_FULL~;
    uint capacity=installed_count+provider_count;
    if (capacity>FONT_NAME_LIMIT) capacity=FONT_NAME_LIMIT;
    FontNamesStaging staged={.names=mem::new_array(FamilyName,capacity)}; defer mem::free(staged.names);
    append_family_names(&staged,&installed,installed_count)!;
    if (provider) append_family_names(&staged,&provider.data,provider_count)!;
    uint byte_count; foreach (name : staged.names[:staged.count]) byte_count+=name.length;
    FontNamesResource work={.names=mem::new_array(FamilyNameSpan,staged.count),.bytes=mem::new_array(char,byte_count)}; bool published=false;
    defer { if (!published) work.dispose(); }
    uint offset;
    foreach (i,name : staged.names[:staged.count])
    {
        work.names[i]={offset,name.length};
        foreach (j,byte : name.storage[:name.length]) work.bytes[offset+j]=byte;
        offset+=name.length;
    }
    if (!registry.names) registry.names=mem::new(FontNamesLeases);
    FontNamesOwner token=registry.names.new(work)!; published=true;
    return {registry,token};
}
fn FontNames? FontNames.clone(self) { (void)font_names_resource(self)!; return {self.registry,self.token.clone()!}; }
fn FontNames FontNames.take(&self) { FontNames result=*self; *self={}; return result; }
fn void? FontNames.release(&self) { (void)font_names_resource(*self)!; self.token.release()!; *self={}; }
fn void FontNames.dispose(&self) { if (self.registry) self.release()!!; }
fn WeakFontNames? FontNames.downgrade(self) { (void)font_names_resource(self)!; return {self.registry,self.token.downgrade()!}; }
fn FontNames? WeakFontNames.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    font_registry_ok(self.registry)!;
    if (!self.registry.names || self.token.registry!=self.registry.names) return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
fn uint? FontNames.family_count(self) => (uint)font_names_resource(self)!.names.len;
fn uint? FontNames.copy_family(self,uint index,char[] output)
{
    FontNamesResource* value=font_names_resource(self)!;
    if (index>=value.names.len) return INVALID_TEXT~;
    FamilyNameSpan name=value.names[index];
    if (output.len<name.length) return TEXT_FULL~;
    foreach (i,byte : value.bytes[name.offset:name.length]) output[i]=byte;
    return name.length;
}

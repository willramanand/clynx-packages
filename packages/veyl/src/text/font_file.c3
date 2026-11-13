// font_bytes copies input once; font_static_bytes borrows process-lifetime
// bytes. Selectors are weak borrowed identities, never implicit owners. Registry storage must outlive use.
module text;
import ownership, ownership::lease @public, platform, text::backend @public;
struct FontResource @private { backend::FontData data; }
fn void FontResource.dispose(&self) { self.data.close(); *self={}; }
alias FontLeases=lease::Registry{FontResource};
alias FontOwner=lease::Owner{FontResource};
alias FontToken=lease::Weak{FontResource};
struct FontRegistry { FontRegistry* anchor; FontLeases leases; FallbackLeases* fallbacks; FontSetLeases* sets; FontNamesLeases* names; uint thread; bool closed; }
struct FontFile { FontRegistry* registry; FontOwner token; }
struct WeakFontFile { FontRegistry* registry; FontToken token; }
excuse { FONT_REGISTRY_CLOSED, FONT_REGISTRY_MOVED, FONT_ALREADY_INITIALIZED, INVALID_FONT_FILE }
const MAX_FONT_BYTES=16*1024*1024;
fn void? font_registry_ok(FontRegistry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return FONT_REGISTRY_CLOSED~;
    if (registry.anchor != registry) return FONT_REGISTRY_MOVED~;
    if (registry.thread != platform::thread_id()) return WRONG_THREAD~;
}
fn FontResource*? font_resource(FontFile file) @private
{
    if (!file.registry) return ownership::STALE_HANDLE~;
    font_registry_ok(file.registry)!;
    if (file.token.registry != &file.registry.leases) return ownership::STALE_HANDLE~;
    return lease::access{FontResource}(file.token);
}
fn void? FontRegistry.init(&self)
{ if (self.anchor) return FONT_ALREADY_INITIALIZED~; self.anchor=self; self.thread=platform::thread_id(); }
fn void? FontRegistry.close(&self)
{
    font_registry_ok(self)!;
    if (self.names) self.names.close()!;
    if (self.fallbacks) self.fallbacks.close()!;
    if (self.sets) self.sets.close()!;
    self.leases.close()!;
    mem::free(self.fallbacks); self.fallbacks=null;
    mem::free(self.sets); self.sets=null; self.closed=true;
    mem::free(self.names); self.names=null;
}
fn FontFile? font_bytes(FontRegistry* registry,char[] bytes) => open_font_file(registry,bytes,false);
// Borrows `bytes` without any copy. Only for immutable bytes that stay valid for
// the rest of the process, e.g. `$embed` constants: the platform text service
// may keep reading them after every FontFile and the registry are released.
// Windows checks the bytes lie in image-backed read-only memory (heap/stack
// buffers reject with INVALID_FONT_FILE); that narrows misuse but does not
// prove lifetime (a module can still unload). Use font_bytes for buffers.
fn FontFile? font_static_bytes(FontRegistry* registry,char[] bytes) => open_font_file(registry,bytes,true);
fn FontFile? open_font_file(FontRegistry* registry,char[] bytes,bool borrow) @private
{
    font_registry_ok(registry)!;
    if (!bytes.len || bytes.len > MAX_FONT_BYTES) return INVALID_FONT_FILE~;
    FontResource value;
    bool published=false;
    defer { if (!published) value.dispose(); }
    if (!value.data.open(bytes,borrow)) return INVALID_FONT_FILE~;
    FontOwner token=registry.leases.new(value)!;
    published=true;
    return {registry,token};
}
fn FontFile? FontFile.clone(self) { (void)font_resource(self)!; return {self.registry,self.token.clone()!}; }
fn FontFile FontFile.take(&self) { FontFile result=*self; *self={}; return result; }
fn void? FontFile.release(&self) { (void)font_resource(*self)!; self.token.release()!; *self={}; }
fn void FontFile.dispose(&self) { if (self.registry) self.release()!!; }
fn WeakFontFile? FontFile.downgrade(self) { (void)font_resource(self)!; return {self.registry,self.token.downgrade()!}; }
fn FontFile? WeakFontFile.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    font_registry_ok(self.registry)!;
    if (self.token.registry != &self.registry.leases) return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
fn uint? FontFile.family_count(self) => font_resource(self)!.data.family_count();
fn uint? FontFile.copy_family(self,uint index,char[] output)
{
    FontResource* value=font_resource(self)!;
    char[512] scratch;
    uint count=value.data.family(index,scratch[..]);
    if (!count) return INVALID_TEXT~;
    if (output.len < count) return TEXT_FULL~;
    foreach (i,byte : scratch[:count]) output[i]=byte;
    return count;
}
fn Font? FontFile.select(self,String family,uint weight=400,Slant slant=Slant.NORMAL,Stretch stretch=Stretch.NORMAL)
{
    Font value=font(family,weight,slant,stretch)!;
    if (!font_resource(self)!.data.contains(family)) return INVALID_TEXT~;
    value.source=self.downgrade()!;
    return value;
}
fn bool file_sourced(Font font) @private
    => font.source.registry || font.source.token.registry || font.source.token.registry_identity || font.source.token.slot || font.source.token.generation;
fn void? validate_source(Font font) @private
{
    if (file_sourced(font) && set_sourced(font)) return INVALID_TEXT~;
    SourcePin pin=pin_font_source(font)!; pin.dispose();
}
fn bool same_source(Font a,Font b) @private
    => a.source.registry == b.source.registry && a.source.token.registry == b.source.token.registry &&
       a.source.token.registry_identity == b.source.token.registry_identity && a.source.token.slot == b.source.token.slot && a.source.token.generation == b.source.token.generation &&
       a.source_set.registry==b.source_set.registry && a.source_set.token.registry==b.source_set.token.registry &&
       a.source_set.token.registry_identity==b.source_set.token.registry_identity && a.source_set.token.slot==b.source_set.token.slot && a.source_set.token.generation==b.source_set.token.generation;

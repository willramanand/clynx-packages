// Ordered family fallback follows pinned GPUI FontFallbacks/direct_write.rs.
// Copyright Zed Industries, Apache-2.0. Explicit C3 leases replace Arc ownership.
module text;
import ownership, ownership::lease @public, text::backend @public;
const FALLBACK_FAMILY_LIMIT=8;
struct FallbackList @private
{
    Font[FALLBACK_FAMILY_LIMIT] fonts;
    SourcePin[FALLBACK_FAMILY_LIMIT] pins;
    uint count;
}
struct FallbackResource @private { FallbackList* list; backend::FallbackData data; }
fn void FallbackResource.dispose(&self)
{
    self.data.close();
    if (self.list)
    {
        foreach (&pin : self.list.pins) pin.dispose();
        mem::free(self.list);
    }
    *self={};
}
alias FallbackLeases=lease::Registry{FallbackResource};
alias FallbackOwner=lease::Owner{FallbackResource};
alias FallbackToken=lease::Weak{FallbackResource};
struct FontFallbacks { FontRegistry* registry; FallbackOwner token; }
struct WeakFontFallbacks { FontRegistry* registry; FallbackToken token; }
fn FallbackResource*? fallback_resource(FontFallbacks value) @private
{
    if (!value.registry) return ownership::STALE_HANDLE~;
    font_registry_ok(value.registry)!;
    if (!value.registry.fallbacks || value.token.registry!=value.registry.fallbacks) return ownership::STALE_HANDLE~;
    return lease::access{FallbackResource}(value.token);
}
fn FontFallbacks? font_fallback_sources(FontRegistry* registry,Font[] families)
{
    font_registry_ok(registry)!;
    if (families.len>FALLBACK_FAMILY_LIMIT) return INVALID_TEXT~;
    FallbackResource value; value.list=mem::new(FallbackList);
    bool published=false; defer { if (!published) value.dispose(); }
    foreach (i,font : families)
    {
        // These selectors identify a family/source. Native fallback matches the
        // primary requested face properties; nested policies are not admitted.
        if (sourced_fallbacks(font)) return INVALID_TEXT~;
        font=canonical_font(font)!;
        if (font.weight!=400 || font.slant!=Slant.NORMAL || font.stretch!=Stretch.NORMAL || font.features.count) return INVALID_TEXT~;
        value.list.fonts[i]=font;
        if (sourced(font)) value.list.pins[i]=pin_font_source(font)!;
        value.list.count++;
    }
    if (!value.data.open(value.list.fonts[:value.list.count])) return TEXT_FAILED~;
    // Lazy heap storage keeps ordinary FontRegistry values small and stable.
    if (!registry.fallbacks) registry.fallbacks=mem::new(FallbackLeases);
    FallbackOwner token=registry.fallbacks.new(value)!;
    published=true;
    return {registry,token};
}
fn FontFallbacks? font_fallbacks(FontRegistry* registry,String[] families)
{
    font_registry_ok(registry)!;
    if (families.len>FALLBACK_FAMILY_LIMIT) return INVALID_TEXT~;
    Font[FALLBACK_FAMILY_LIMIT] fonts;
    foreach (i,family : families) fonts[i]=font(family)!;
    return font_fallback_sources(registry,fonts[:families.len]);
}
fn FontFallbacks? FontFallbacks.clone(self)
{ (void)fallback_resource(self)!; return {self.registry,self.token.clone()!}; }
fn FontFallbacks FontFallbacks.take(&self) { FontFallbacks value=*self; *self={}; return value; }
fn void? FontFallbacks.release(&self)
{ (void)fallback_resource(*self)!; self.token.release()!; *self={}; }
fn void FontFallbacks.dispose(&self) { if (self.registry) self.release()!!; }
fn WeakFontFallbacks? FontFallbacks.downgrade(self)
{ (void)fallback_resource(self)!; return {self.registry,self.token.downgrade()!}; }
fn FontFallbacks? WeakFontFallbacks.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    font_registry_ok(self.registry)!;
    if (!self.registry.fallbacks || self.token.registry!=self.registry.fallbacks) return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
fn uint? FontFallbacks.family_count(self) => fallback_resource(self)!.list.count;
fn uint? FontFallbacks.copy_family(self,uint index,char[] output)
{
    FallbackList* list=fallback_resource(self)!.list;
    if (index>=list.count) return INVALID_TEXT~;
    Font font=list.fonts[index];
    if (output.len<font.length) return TEXT_FULL~;
    foreach (i,byte : font.storage[:font.length]) output[i]=byte;
    return font.length;
}
fn bool sourced_fallbacks(Font font) @private =>
    font.fallbacks.registry || font.fallbacks.token.registry || font.fallbacks.token.registry_identity || font.fallbacks.token.slot || font.fallbacks.token.generation;
fn void? validate_fallbacks(Font font) @private
{
    if (!sourced_fallbacks(font)) return;
    FontFallbacks pin=font.fallbacks.upgrade()!; pin.release()!;
}
fn bool same_fallbacks(Font a,Font b) @private =>
    a.fallbacks.registry==b.fallbacks.registry && a.fallbacks.token.registry==b.fallbacks.token.registry &&
    a.fallbacks.token.registry_identity==b.fallbacks.token.registry_identity && a.fallbacks.token.slot==b.fallbacks.token.slot && a.fallbacks.token.generation==b.fallbacks.token.generation;
fn Font? Font.with_fallbacks(self,FontFallbacks value)
{
    if (value.registry || value.token.registry || value.token.registry_identity || value.token.lease || value.token.generation) { self.fallbacks=value.downgrade()!; }
    else { self.fallbacks={}; }
    return canonical_font(self);
}

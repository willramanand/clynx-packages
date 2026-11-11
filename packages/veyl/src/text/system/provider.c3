// Explicit per-service provider configuration is original C3 policy around
// pinned GPUI font loading/resolution generation behavior. Zed Industries,
// Apache-2.0 source attribution retained; no process font installation.
module text;
excuse { FONT_COLLECTION_UNSET }
fn bool font_set_owner_present(FontSet value) @private
{ return value.registry || value.token.registry || value.token.registry_identity || value.token.lease || value.token.generation; }
fn bool same_set_identity(WeakFontSet a,WeakFontSet b) @private
{
    return a.registry==b.registry && a.token.registry==b.token.registry && a.token.registry_identity==b.token.registry_identity &&
        a.token.slot==b.token.slot && a.token.generation==b.token.generation;
}
fn void? TextSystem.set_font_collection(&self,FontSet collection={})
{
    text_system_ok(self)!;
    bool incoming=font_set_owner_present(collection);
    if (incoming) (void)font_set_resource(collection)!;
    bool previous=font_set_owner_present(self.state.provider);
    if (!incoming && !previous) return;
    if (incoming && previous && same_set_identity(collection.downgrade()!,self.state.provider.downgrade()!)) return;
    if (self.epoch==ulong::max) return FONT_IDENTITY_EXHAUSTED~;
    FontSet staged; defer staged.dispose();
    if (incoming) staged=collection.clone()!;
    discard_fonts(self); self.state.provider.dispose();
    self.state.provider=staged.take(); self.epoch++;
}
fn bool? TextSystem.has_font_collection(&self)
{ text_system_ok(self)!; return font_set_owner_present(self.state.provider); }
fn FontSet? TextSystem.font_collection(&self)
{
    text_system_ok(self)!;
    if (!font_set_owner_present(self.state.provider)) return FONT_COLLECTION_UNSET~;
    return self.state.provider.clone();
}
fn Font? provider_font(TextSystem* system,Font font) @private
{
    if (sourced(font) || !font_set_owner_present(system.state.provider)) return font;
    if (system.state.provider.has_family((String)font.storage[:font.length])!) font.source_set=system.state.provider.downgrade()!;
    return font;
}
fn Font? TextSystem.select_font(&self,Font requested={})
{ return self.get_font_for_id(self.resolve_font(requested)!); }
fn FontFallbacks? TextSystem.font_fallbacks(&self,FontRegistry* registry,String[] families)
{
    text_system_ok(self)!;
    if (families.len>FALLBACK_FAMILY_LIMIT) return INVALID_TEXT~;
    Font[FALLBACK_FAMILY_LIMIT] selected;
    foreach (i,family : families) selected[i]=provider_font(self,font(family)!)!;
    return font_fallback_sources(registry,selected[:families.len]);
}

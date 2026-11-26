// Primary lookup/cache order adapts pinned GPUI text_system.rs, Zed Industries,
// Apache-2.0. Explicit stack replacement/pins and checked faults are C3 policy.
module text;
struct PrimaryCandidate @private { Font font; SourcePin file; FontFallbacks policy; }
struct PrimaryFallbacks @private { PrimaryCandidate[PRIMARY_FALLBACK_LIMIT] entries; uint count; }
enum ResolutionKind : uint @private { DIRECT, MISSING, FALLBACK }
struct ResolutionEntry @private { Font font; FontId id; ResolutionKind kind; }
fn void PrimaryFallbacks.dispose(&self)
{
    for (uint i=self.count;i>0;i--)
    { self.entries[i-1].policy.dispose(); self.entries[i-1].file.dispose(); }
    *self={};
}
fn void default_primary_fallbacks(TextSystem* system) @private
{
    String[10] names={".ZedMono",".ZedSans","Helvetica","Segoe UI","Ubuntu","Adwaita Sans","Cantarell","Noto Sans","DejaVu Sans","Arial"};
    foreach (i,name : names) system.state.primary.entries[i].font=font(name)!!;
    system.state.primary.count=10;
}
fn uint? TextSystem.primary_fallback_count(&self)
{ text_system_ok(self)!; return self.state.primary.count; }
fn Font? TextSystem.primary_fallback(&self,uint index)
{
    text_system_ok(self)!;
    if (index>=self.state.primary.count) return INVALID_TEXT~;
    return canonical_font(self.state.primary.entries[index].font);
}
fn void? TextSystem.set_primary_fallbacks(&self,Font[] candidates)
{
    text_system_ok(self)!;
    if (candidates.len>PRIMARY_FALLBACK_LIMIT) return TEXT_FULL~;
    missing_reporting_reset_preflight(self)!;
    PrimaryFallbacks* work=mem::new(PrimaryFallbacks); bool published=false;
    defer { if (!published) work.dispose(); mem::free(work); }
    foreach (i,candidate : candidates)
    {
        PrimaryCandidate* entry=&work.entries[i]; work.count++;
        entry.font=canonical_font(candidate)!;
        if (sourced(entry.font)) entry.file=pin_font_source(entry.font)!;
        if (sourced_fallbacks(entry.font)) entry.policy=entry.font.fallbacks.upgrade()!;
    }
    self.state.primary.dispose(); self.state.primary=*work; published=true;
    self.state.resolution_count=0; self.state.resolution_next=0;
    missing_reporting_reset(self);
}
fn ResolutionEntry* cached_resolution(TextSystem* system,Font font) @private
{
    foreach (&entry : system.state.resolutions[:system.state.resolution_count])
        if (same_font(entry.font,font)) return entry;
    return null;
}
fn void cache_resolution(TextSystem* system,Font font,ResolutionKind kind,FontId id={}) @private
{
    ResolutionEntry* entry=cached_resolution(system,font);
    if (!entry)
    {
        uint index;
        if (system.state.resolution_count<FONT_RESOLUTION_CACHE) { index=system.state.resolution_count++; }
        else { index=system.state.resolution_next; system.state.resolution_next=(index+1)%FONT_RESOLUTION_CACHE; }
        entry=&system.state.resolutions[index];
    }
    *entry={font,id,kind};
}
fn FontId? direct_candidate(TextSystem* system,Font font) @private
{
    font=canonical_font(font)!;
    ResolutionEntry* cached=cached_resolution(system,font);
    if (cached)
    {
        if (cached.kind==ResolutionKind.DIRECT) return cached.id;
        return FONT_NOT_FOUND~;
    }
    bool missing;
    FontId? id=admit_font(system,font,&missing);
    if (catch err=id)
    {
        if (!missing) return err~;
        cache_resolution(system,font,ResolutionKind.MISSING);
        return FONT_NOT_FOUND~;
    }
    cache_resolution(system,font,ResolutionKind.DIRECT,id);
    return id;
}
fn FontId? TextSystem.resolve_font(&self,Font requested={})
{
    text_system_ok(self)!; requested=canonical_font(requested)!;
    ResolutionEntry* cached=cached_resolution(self,requested);
    if (cached && cached.kind!=ResolutionKind.MISSING) return cached.id;
    FontId? direct=direct_candidate(self,requested);
    if (catch err=direct)
    { if (err!=FONT_NOT_FOUND) return err~; }
    else { return direct; }
    foreach (entry : self.state.primary.entries[:self.state.primary.count])
    {
        FontId? candidate=direct_candidate(self,entry.font);
        if (catch err=candidate)
        { if (err!=FONT_NOT_FOUND) return err~; }
        else
        {
            cache_resolution(self,requested,ResolutionKind.FALLBACK,candidate);
            return candidate;
        }
    }
    return FONT_NOT_FOUND~;
}

module text;
import platform, text::backend @public, ownership::lease @public;
struct ScalarGlyph @private { uint scalar,index; }
struct DesignGlyph @private { uint index; GlyphMeasurements design; }
struct IsolatedWidth @private { uint scalar; float size; LineOptions options; float width; }
struct FontEntry @private
{
    Font font; SourcePin file; FontFallbacks policy; backend::FaceData face;
    FontMetrics metrics; uint glyph_count;
    ScalarGlyph[FONT_QUERY_CACHE] scalars;
    DesignGlyph[FONT_QUERY_CACHE] glyphs;
    IsolatedWidth[FONT_QUERY_CACHE] widths;
    uint scalar_count,glyph_cache_count,width_count,scalar_next,glyph_next,width_next;
}
fn void FontEntry.dispose(&self)
{ self.face.close(); self.policy.dispose(); self.file.dispose(); *self={}; }
struct TextSystemState @private
{
    FontEntry[FONT_SERVICE_LIMIT] fonts; uint count;
    PrimaryFallbacks primary;
    ResolutionEntry[FONT_RESOLUTION_CACHE] resolutions; uint resolution_count,resolution_next;
    LineLeases lines;
    WrappedLineLeases wrapped_lines;
    StyledTextLineLeases styled_lines;
    StyledWrappedLineLeases styled_wrapped_lines;
    StyledLineCursorLeases cursors;
    LineWrapperPool wrappers;
    MissingGlyphReporting* reporting;
    uptr reporting_app; ulong reporting_app_identity;
    uint window_services;
    FontSet provider;
}
struct TextSystem
{
    TextSystem* anchor; TextSystemState* state;
    ulong identity,epoch; uint thread; bool closed;
}
ulong next_text_system_identity=1;
fn void? text_system_ok(TextSystem* system) @private
{
    if (!system.anchor || system.closed) return TEXT_SYSTEM_CLOSED~;
    if (system.anchor!=system) return TEXT_SYSTEM_MOVED~;
    if (system.thread!=platform::thread_id()) return WRONG_THREAD~;
    if (!system.state || !system.identity || !system.epoch || system.state.count>FONT_SERVICE_LIMIT) return INVALID_TEXT~;
}
fn void? TextSystem.init(&self)
{
    if (self.anchor) return TEXT_SYSTEM_INITIALIZED~;
    if (next_text_system_identity==ulong::max) return FONT_IDENTITY_EXHAUSTED~;
    self.state=mem::new(TextSystemState); self.anchor=self;
    self.identity=next_text_system_identity++; self.epoch=1; self.thread=platform::thread_id();
    default_primary_fallbacks(self);
}
fn void discard_fonts(TextSystem* system) @private
{
    for (uint i=system.state.count;i>0;i--) system.state.fonts[i-1].dispose();
    system.state.count=0;
    system.state.resolution_count=0; system.state.resolution_next=0;
}
fn void? TextSystem.clear(&self)
{
    text_system_ok(self)!;
    if (self.epoch==ulong::max) return FONT_IDENTITY_EXHAUSTED~;
    missing_reporting_reset_preflight(self)!;
    clear_line_wrappers(self); discard_fonts(self); self.epoch++;
    missing_reporting_reset(self);
}
fn void? TextSystem.close(&self)
{
    text_system_ok(self)!;
    if (self.state.window_services) return ownership::OWNERS_REMAIN~;
    missing_reporting_close_preflight(self)!;
    if (self.state.reporting_app) return ownership::OWNERS_REMAIN~;
    self.state.cursors.close()!; self.state.styled_wrapped_lines.close()!; self.state.styled_lines.close()!; self.state.wrapped_lines.close()!; self.state.lines.close()!;
    close_line_wrappers(self)!;
    missing_reporting_close(self);
    discard_fonts(self); self.state.primary.dispose(); self.state.provider.dispose();
    mem::free(self.state); self.state=null; self.closed=true;
}
fn void TextSystem.dispose(&self) { if (self.anchor && !self.closed) self.close()!!; }
fn FontEntry*? font_entry(TextSystem* system,FontId id) @private
{
    text_system_ok(system)!;
    if (id.system!=system.identity || id.epoch!=system.epoch || id.index>=system.state.count) return STALE_FONT_ID~;
    return &system.state.fonts[id.index];
}
fn FontId? TextSystem.font_id(&self,Font font={})
{ return admit_font(self,font); }
fn FontId? admit_font(TextSystem* self,Font font,bool* missing=null) @private
{
    if (missing) *missing=false;
    text_system_ok(self)!; font=canonical_font(font)!; font=provider_font(self,font)!;
    foreach (i,&entry : self.state.fonts[:self.state.count])
    { if (same_font(entry.font,font)) return {self.identity,self.epoch,(uint)i}; }
    if (self.state.count==FONT_SERVICE_LIMIT) return TEXT_FULL~;
    FontEntry* work=mem::new(FontEntry); bool published=false;
    defer { if (!published) work.dispose(); mem::free(work); }
    work.font=font;
    if (sourced(font)) work.file=pin_font_source(font)!;
    if (sourced_fallbacks(font)) work.policy=font.fallbacks.upgrade()!;
    if (!work.face.open(font,missing) || !work.face.metrics(&work.metrics) || !valid_metrics(work.metrics)) return TEXT_FAILED~;
    work.glyph_count=work.face.glyph_count();
    if (!work.glyph_count || work.glyph_count>65535) return TEXT_FAILED~;
    uint index=self.state.count++; self.state.fonts[index]=*work; published=true;
    return {self.identity,self.epoch,index};
}
fn Font? TextSystem.get_font_for_id(&self,FontId id) => font_entry(self,id)!.font;
fn FontMetrics? TextSystem.font_metrics(&self,FontId id) => font_entry(self,id)!.metrics;

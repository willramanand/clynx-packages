// Source producer first-seen dedup and receiver FIFO history remain distinct.
module text;
import text::backend @public, ownership;
struct QueuedMissingGlyph @private { MissingGlyph value; ulong generation; }
alias MissingGlyphNotify @private=fn void(void* state);
struct MissingGlyphReporting @private
{
    QueuedMissingGlyph[MISSING_GLYPH_LIMIT] queue; uint queue_head,queue_count;
    MissingGlyph[MISSING_GLYPH_LIMIT] history; uint history_head,history_count;
    ulong generation,history_generation,receiver_lease;
    bool taken,active,closed,enabled;
    void* notify_state; MissingGlyphNotify notify;
}
fn MissingGlyphReporting* missing_reporting_state(TextSystem* system) @private
{
    if (!system.state.reporting)
    {
        system.state.reporting=mem::new(MissingGlyphReporting);
        system.state.reporting.generation=1; system.state.reporting.history_generation=1;
    }
    return system.state.reporting;
}
fn void? MissingGlyphSink.report(self,MissingGlyph[] reports)
{
    if (!self.system) return ownership::STALE_HANDLE~;
    text_system_ok(self.system)!;
    if (self.identity!=self.system.identity || !self.system.state.reporting) return ownership::STALE_HANDLE~;
    MissingGlyphReporting* state=self.system.state.reporting;
    // Source closed-producer behavior is a no-op after authority checks.
    if (state.closed) return;
    foreach (value : reports) if (!valid_missing_glyph(value)) return INVALID_TEXT~;
    ulong generation=state.generation;
    foreach (i,value : reports)
    {
        bool duplicate=false;
        foreach (previous : reports[:i]) if (same_missing_glyph(previous,value)) { duplicate=true; break; }
        if (duplicate) continue;
        if (state.queue_count==MISSING_GLYPH_LIMIT) break;
        uint slot=(state.queue_head+state.queue_count)%MISSING_GLYPH_LIMIT;
        state.queue[slot]={value,generation}; state.queue_count++;
    }
    if (state.queue_count && state.notify) state.notify(state.notify_state);
}
fn void? missing_reporting_reset_preflight(TextSystem* system) @private
{ if (system.state.reporting && system.state.reporting.generation==ulong::max) return MISSING_GLYPH_GENERATION_EXHAUSTED~; }
fn void missing_reporting_reset(TextSystem* system) @private
{ if (system.state.reporting) system.state.reporting.generation++; }
fn void? missing_reporting_close_preflight(TextSystem* system) @private
{ if (system.state.reporting && system.state.reporting.active) return ownership::OWNERS_REMAIN~; }
fn void missing_reporting_close(TextSystem* system) @private
{
    MissingGlyphReporting* state=system.state.reporting;
    if (!state) return;
    backend::set_missing_glyph_sink(system,{});
    state.closed=true; state.queue_count=0; state.history_count=0;
    mem::free(state); system.state.reporting=null;
}

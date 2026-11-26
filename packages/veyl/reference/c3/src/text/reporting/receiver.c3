module text;
import ownership;
fn MissingGlyphReporting*? missing_receiver_state(MissingGlyphReceiver receiver) @private
{
    if (!receiver.system) return ownership::STALE_HANDLE~;
    text_system_ok(receiver.system)!;
    MissingGlyphReporting* state=receiver.system.state.reporting;
    if (receiver.identity!=receiver.system.identity || !state || !state.active || !receiver.lease || receiver.lease!=state.receiver_lease) return ownership::STALE_HANDLE~;
    return state;
}
fn bool? TextSystem.take_missing_glyph_receiver(&self,MissingGlyphReceiver* output)
{
    text_system_ok(self)!;
    if (!output || output.system || output.identity || output.lease) return INVALID_TEXT~;
    MissingGlyphReporting* state=missing_reporting_state(self);
    if (state.taken) return false;
    state.taken=true; state.active=true; state.receiver_lease=1;
    *output={self,self.identity,state.receiver_lease}; return true;
}
fn MissingGlyphReceiver MissingGlyphReceiver.take(&self)
{ MissingGlyphReceiver result=*self; *self={}; return result; }
fn void? MissingGlyphReceiver.release(&self)
{
    MissingGlyphReporting* state=missing_receiver_state(*self)!;
    state.active=false; state.closed=true; state.queue_head=0; state.queue_count=0;
    state.history_head=0; state.history_count=0; *self={};
}
fn void MissingGlyphReceiver.dispose(&self)
{ if (self.system || self.identity || self.lease) self.release()!!; }
fn MissingGlyphPoll? MissingGlyphReceiver.poll(self,MissingGlyph[] output) @noinline
{
    MissingGlyphReporting* state=missing_receiver_state(self)!;
    if (!output.len) return INVALID_TEXT~;
    if (state.closed) return {MissingGlyphPollState.CLOSED,0};
    uint examined=0; uint count=0;
    while (state.queue_count && examined<MISSING_GLYPH_LIMIT && count<output.len)
    {
        QueuedMissingGlyph queued=state.queue[state.queue_head];
        state.queue_head=(state.queue_head+1)%MISSING_GLYPH_LIMIT; state.queue_count--; examined++;
        if (state.history_generation!=state.generation)
        { state.history_head=0; state.history_count=0; state.history_generation=state.generation; count=0; }
        if (queued.generation!=state.generation) continue;
        bool duplicate=false;
        for (uint i=0;i<state.history_count;i++)
        { if (same_missing_glyph(state.history[(state.history_head+i)%MISSING_GLYPH_LIMIT],queued.value)) { duplicate=true; break; } }
        if (duplicate) continue;
        if (state.history_count==MISSING_GLYPH_LIMIT)
        { state.history_head=(state.history_head+1)%MISSING_GLYPH_LIMIT; state.history_count--; }
        uint slot=(state.history_head+state.history_count)%MISSING_GLYPH_LIMIT;
        state.history[slot]=queued.value; state.history_count++;
        output[count++]=queued.value;
    }
    return {count ? MissingGlyphPollState.READY : MissingGlyphPollState.PENDING,count};
}

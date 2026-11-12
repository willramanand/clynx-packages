// Synthetic service-local backend lifecycle: no Windows detection claim.
module text::backend;
import text @public;
struct MissingSinkProbe { text::TextSystem* system; ulong identity; text::MissingGlyphSink sink; uint installs,detaches; }
MissingSinkProbe[16] missing_sink_probes;
fn MissingSinkProbe* missing_sink_probe(text::TextSystem* system)
{
    foreach (&entry : missing_sink_probes) if (entry.system==system && entry.identity==system.identity) return entry;
    foreach (&entry : missing_sink_probes) if (!entry.system || !entry.sink.system)
    { *entry={.system=system,.identity=system.identity}; return entry; }
    unreachable("Synthetic missing sink probe capacity");
}
fn void set_missing_glyph_sink(text::TextSystem* system,text::MissingGlyphSink sink={})
{
    MissingSinkProbe* entry=missing_sink_probe(system); entry.sink=sink;
    if (sink.system) { entry.installs++; } else { entry.detaches++; }
}
fn void? missing_sink_inject(text::TextSystem* system,text::MissingGlyph[] reports)
{
    MissingSinkProbe* entry=missing_sink_probe(system);
    if (entry.sink.system) entry.sink.report(reports)!;
}

module missing_glyph_probe_checks;
import text @public, text::backend @public, fallback_checks, ownership, std::io;
alias checks=module fallback_checks;
alias backend=module text::backend;
fn void run()
{
    text::TextSystem a,b; a.init()!!; b.init()!!;
    text::MissingGlyphReceiver ar,br; (void)a.take_missing_glyph_receiver(&ar)!!; (void)b.take_missing_glyph_receiver(&br)!!;
    a.enable_missing_glyph_reporting()!!; b.enable_missing_glyph_reporting()!!;
    text::MissingGlyph[1] first={text::missing_glyph("first")!!}; text::MissingGlyph[1] second={text::missing_glyph("second",text::FallbackFontClass.MONOSPACE)!!};
    backend::missing_sink_inject(&a,first[..])!!; backend::missing_sink_inject(&b,second[..])!!;
    text::MissingGlyph[1] output;
    checks::check(ar.poll(output[..])!!.count==1 && output[0].equals(first[0])!! && br.poll(output[..])!!.count==1 && output[0].equals(second[0])!!,"Backend reports stay with the installed per-service sink");
    ulong generation=a.state.reporting.generation; a.enable_missing_glyph_reporting()!!;
    checks::check(a.state.reporting.generation==generation && backend::missing_sink_probe(&a).installs==2,"Repeated enable reinstalls sink without reset");
    a.state.reporting.generation=ulong::max;
    uint detaches=backend::missing_sink_probe(&a).detaches;
    checks::check(checks::@fault_is(a.disable_missing_glyph_reporting(),text::MISSING_GLYPH_GENERATION_EXHAUSTED) && backend::missing_sink_probe(&a).sink.system==&a && backend::missing_sink_probe(&a).detaches==detaches,"Disable overflow leaves backend sink attached");
    a.state.reporting.generation=generation; a.disable_missing_glyph_reporting()!!;
    backend::missing_sink_inject(&a,second[..])!!; backend::missing_sink_inject(&b,first[..])!!;
    checks::check(ar.poll(output[..])!!.state==text::MissingGlyphPollState.PENDING && br.poll(output[..])!!.count==1,"Disabled service detaches without disturbing another service");
    text::MissingGlyphSink foreign={&a,b.identity};
    checks::check(checks::@fault_is(foreign.report(first[..]),ownership::STALE_HANDLE),"Foreign service identity cannot enqueue reports");
    a.enable_missing_glyph_reporting()!!; text::MissingGlyphSink held=backend::missing_sink_probe(&a).sink;
    ar.release()!!; held.report(first[..])!!;
    checks::check(!a.state.reporting.queue_count && a.state.reporting.closed,"Held valid sink becomes a source closed-producer no-op after receiver release");
    br.release()!!; a.close()!!; b.close()!!;
    checks::check(!backend::missing_sink_probe(&a).sink.system && !backend::missing_sink_probe(&b).sink.system,"Parent close detaches both independent backend sinks");
    checks::check(checks::@fault_is(held.report(first[..]),text::TEXT_SYSTEM_CLOSED),"Closed service authority faults before a held sink accesses freed reporting state");
    io::printn("Missing-grapheme V195 synthetic hook passed: real injection, independent services, enable/disable/overflow/close lifecycle and held-sink authority");
}

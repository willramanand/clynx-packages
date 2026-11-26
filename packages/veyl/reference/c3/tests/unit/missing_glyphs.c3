module missing_glyph_checks;
import text @public, fallback_checks, ownership, font_fixture, std::io;
import app_missing_glyph_checks;
alias checks=module fallback_checks;
fn text::MissingGlyph item(uint value)
{
    char[4] bytes={(char)('A'+value%26),(char)('A'+(value/26)%26),(char)('A'+(value/676)%26),(char)('A'+(value/17576)%26)};
    return text::missing_glyph((String)bytes[..])!!;
}
fn text::MissingGlyphSink sink(text::TextSystem* system) => {system,system.identity};
fn void values()
{
    text::MissingGlyph empty=text::missing_glyph("")!!;
    text::MissingGlyph controls=text::missing_glyph("\0\t\r\nÁ👨‍👩‍👧")!!;
    checks::check(empty.grapheme()!!=="" && controls.length>8,"Missing reports preserve empty/control/combining/ZWJ UTF8 strings without single-grapheme restriction");
    char[3] bytes={'a','b','c'}; text::MissingGlyph copied=text::missing_glyph((String)bytes[..])!!; bytes[0]='z';
    checks::check(copied.grapheme()!!=="abc" && !copied.equals(text::missing_glyph("abc",text::FallbackFontClass.MONOSPACE)!!)!!,"Copied bytes and font class participate in exact equality");
    char[2] output={'x','y'};
    checks::check(checks::@fault_is(copied.copy_grapheme(output[..]),text::TEXT_FULL) && output[0]=='x',"Short copied output faults atomically");
    char[257] oversized; char[1] invalid={(char)0xff}; uint bad=99; text::FallbackFontClass bad_class=bitcast(bad,text::FallbackFontClass);
    checks::check(text::missing_glyph((String)oversized[:256])!!.length==256,"Exactly256 UTF8 bytes including NUL are admitted");
    checks::check(checks::@fault_is(text::missing_glyph((String)oversized[..]),text::INVALID_TEXT) && checks::@fault_is(text::missing_glyph((String)invalid[..]),text::INVALID_TEXT) && checks::@fault_is(text::missing_glyph("x",bad_class),text::INVALID_TEXT),"Byte bound, strict UTF8 and class validate before copying");
    text::TextSystem system; text::MissingGlyphReceiver receiver;
    checks::check(checks::@fault_is(system.enable_missing_glyph_reporting(),text::TEXT_SYSTEM_CLOSED) && checks::@fault_is(receiver.poll({}),ownership::STALE_HANDLE),"Uninitialized reporting and unissued receiver fault before state access");
    system.init()!!; checks::check(!system.state.reporting,"TextSystem initialization keeps reporting lazy");
    system.clear()!!; system.set_primary_fallbacks({})!!;
    checks::check(!system.state.reporting,"Ordinary clear/primary changes allocate no reporting state");
    text::MissingGlyphReceiver dirty={.lease=1};
    checks::check(checks::@fault_is(system.take_missing_glyph_receiver(&dirty),text::INVALID_TEXT) && !system.state.reporting && dirty.lease==1,"All receiver-output fields validate atomically before lazy allocation");
    checks::check(system.take_missing_glyph_receiver(&receiver)!! && system.state.reporting.generation==1,"First take creates one lazy generation1 receiver");
    text::MissingGlyphReceiver other;
    checks::check(!system.take_missing_glyph_receiver(&other)!! && !other.system,"Second take preserves empty caller output");
    checks::check(checks::@fault_is(receiver.poll({}),text::INVALID_TEXT),"Empty polling output rejects before channel consumption");
    text::TextSystem copied_system=system;
    checks::check(checks::@fault_is(copied_system.enable_missing_glyph_reporting(),text::TEXT_SYSTEM_MOVED),"Copied service cannot install a reporting sink");
    uint thread=system.thread; system.thread++;
    checks::check(checks::@fault_is(receiver.poll({}),text::WRONG_THREAD) && checks::@fault_is(system.disable_missing_glyph_reporting(),text::WRONG_THREAD),"Optimized receiver and reporting hooks preserve owner-thread checks"); system.thread=thread;
    checks::check(checks::@fault_is(system.close(),ownership::OWNERS_REMAIN) && !system.closed,"Active receiver blocks close before reporting cleanup");
    text::MissingGlyphReceiver borrowed=receiver; receiver.release()!!;
    checks::check(checks::@fault_is(borrowed.release(),ownership::STALE_HANDLE) && !system.take_missing_glyph_receiver(&other)!!,"Release expires aliases and permanently consumes the single receiver");
    text::MissingGlyph bad_value={.length=999}; text::MissingGlyph[1] bad_reports={bad_value};
    sink(&system).report(bad_reports[..])!!;
    checks::check(!system.state.reporting.queue_count && system.state.reporting.closed,"Closed producer is a no-op even for otherwise invalid report contents");
    receiver.dispose(); system.close()!!;
    checks::check(checks::@fault_is(system.disable_missing_glyph_reporting(),text::TEXT_SYSTEM_CLOSED),"Closed service rejects before dereferencing reporting state");
}
fn void queue_and_history() @noinline
{
    text::TextSystem system; system.init()!!; text::MissingGlyphReceiver receiver;
    (void)system.take_missing_glyph_receiver(&receiver)!!;
    text::MissingGlyph[4] input={item(0),item(0),item(1),text::missing_glyph(item(0).grapheme()!!,text::FallbackFontClass.MONOSPACE)!!};
    sink(&system).report(input[..])!!;
    checks::check(system.state.reporting.queue_count==3,"Producer first-seen dedup includes class before queue publication");
    text::MissingGlyph[4] output; output[0]=item(100);
    checks::check(checks::@fault_is(receiver.poll(output[:0]),text::INVALID_TEXT) && system.state.reporting.queue_count==3 && output[0].equals(item(100))!!,"Invalid polling output preserves queued data and caller bytes");
    text::MissingGlyphPoll result=receiver.poll(output[:1])!!;
    checks::check(result.state==text::MissingGlyphPollState.READY && result.count==1 && output[0].equals(item(0))!! && system.state.reporting.queue_count==2,"Small valid polling output preserves excess queued reports");
    result=receiver.poll(output[..])!!;
    checks::check(result.count==2 && output[0].equals(item(1))!! && output[1].font_class==text::FallbackFontClass.MONOSPACE,"Remaining reports retain first-seen order and classification");
    sink(&system).report(input[..])!!; result=receiver.poll(output[..])!!;
    checks::check(result.state==text::MissingGlyphPollState.PENDING && !result.count && !system.state.reporting.queue_count,"Cross-report duplicates consume bounded raw work and never return empty READY");
    text::MissingGlyph invalid=item(2); invalid.length=257; text::MissingGlyph[2] invalid_tail={item(3),invalid};
    checks::check(checks::@fault_is(sink(&system).report(invalid_tail[..]),text::INVALID_TEXT) && !system.state.reporting.queue_count,"Late invalid report leaves the entire producer call unpublished");
    text::MissingGlyph[] full=mem::new_array(text::MissingGlyph,text::MISSING_GLYPH_LIMIT+2); defer mem::free(full); foreach (i,&value : full) *value=item((uint)i);
    sink(&system).report(full[..])!!;
    checks::check(system.state.reporting.queue_count==1024,"Producer stops remaining report tail at first full send");
    ulong generation=system.state.reporting.generation; system.disable_missing_glyph_reporting()!!;
    checks::check(system.state.reporting.generation==generation+1 && system.state.reporting.queue_count==1024 && system.state.reporting.history_count==3,"Reset preserves physically queued stale entries and history until polling");
    text::MissingGlyph[1] tail={item(2000)}; sink(&system).report(tail[..])!!;
    checks::check(system.state.reporting.queue_count==1024,"Stale entries continue occupying queue capacity after reset");
    result=receiver.poll(output[..])!!;
    checks::check(result.state==text::MissingGlyphPollState.PENDING && !result.count && !system.state.reporting.queue_count && !system.state.reporting.history_count,"One poll filters at most1024 stale entries and resets receiver history");
    sink(&system).report(full[:1024])!!;
    text::MissingGlyph[] large=mem::new_array(text::MissingGlyph,1024); defer mem::free(large);
    result=receiver.poll(large)!!;
    checks::check(result.count==1024 && system.state.reporting.history_count==1024,"Receiver retains at most1024 distinct delivered reports");
    text::MissingGlyph[1] oldest={item(0)}; sink(&system).report(oldest[..])!!;
    checks::check(receiver.poll(output[..])!!.state==text::MissingGlyphPollState.PENDING,"Duplicate oldest entry does not refresh FIFO position");
    sink(&system).report(tail[..])!!; (void)receiver.poll(output[..])!!;
    sink(&system).report(oldest[..])!!;
    checks::check(receiver.poll(output[..])!!.count==1 && output[0].equals(item(0))!! && system.state.reporting.history_count==1024,"Distinct delivery evicts oldest FIFO; evicted reports may be delivered again");
    generation=system.state.reporting.generation; system.enable_missing_glyph_reporting()!!;
    checks::check(system.state.reporting.generation==generation,"Enable preserves reporting generation/history");
    system.clear()!!; sink(&system).report(oldest[..])!!;
    checks::check(receiver.poll(output[..])!!.count==1,"Successful clear creates a new reporting generation permitting prior reports");
    receiver.release()!!; system.close()!!;
}
fn void provider_resets() @noinline
{
    text::TextSystem system; system.init()!!; text::MissingGlyphReceiver receiver; (void)system.take_missing_glyph_receiver(&receiver)!!;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::FontFile[1] files={file}; text::FontSet collection=text::font_set(&registry,files[..])!!;
    ulong generation=system.state.reporting.generation; system.set_font_collection(collection)!!;
    checks::check(system.state.reporting.generation==generation+1,"Successful provider publication resets reporting once"); generation++;
    system.set_font_collection(collection)!!; system.add_fonts(&registry,{})!!; system.add_font_files(&registry,{})!!;
    checks::check(system.state.reporting.generation==generation,"Same-provider and empty additions preserve reporting generation");
    char[3] bad={'b','a','d'}; text::FontBytes[2] additions={{font_fixture::NARROW[..]},{bad[..]}};
    checks::check(checks::@fault_is(system.add_fonts(&registry,additions[..]),text::INVALID_FONT_FILE) && system.state.reporting.generation==generation,"Failed late byte addition preserves reporting generation/provider");
    text::Font[1] primary={text::font("GPUI-C3-TestFont")!!}; system.set_primary_fallbacks(primary[..])!!;
    checks::check(system.state.reporting.generation==generation+1,"Successful C3 primary replacement resets reporting once");
    system.state.reporting.generation=ulong::max; ulong epoch=system.epoch; uint primary_count=system.state.primary.count;
    checks::check(checks::@fault_is(system.clear(),text::MISSING_GLYPH_GENERATION_EXHAUSTED) && system.epoch==epoch && checks::@fault_is(system.set_primary_fallbacks({}),text::MISSING_GLYPH_GENERATION_EXHAUSTED) && system.state.primary.count==primary_count,"Generation overflow preflights clear/primary replacement before mutation");
    checks::check(checks::@fault_is(system.set_font_collection(),text::MISSING_GLYPH_GENERATION_EXHAUSTED) && system.has_font_collection()!! && system.epoch==epoch,"Provider overflow preserves configured source and epoch");
    system.set_font_collection(collection)!!; system.add_fonts(&registry,{})!!;
    checks::check(system.state.reporting.generation==ulong::max,"Overflow does not change existing same-provider/empty no-op behavior");
    checks::check(checks::@fault_is(system.disable_missing_glyph_reporting(),text::MISSING_GLYPH_GENERATION_EXHAUSTED),"Disable overflows before detaching its sink");
    system.state.reporting.generation=7;
    system.add_font_files(&registry,files[..])!!;
    checks::check(system.state.reporting.generation==8,"Successful font addition resets exactly once through provider publication");
    receiver.release()!!; system.close()!!; collection.release()!!; file.release()!!; registry.close()!!;
}
fn void run()
{
    app_missing_glyph_checks::run();
    values(); queue_and_history(); provider_resets();
    io::printn("Missing-grapheme V195 values/channel passed: copied UTF8/class, single owner, queue/dedup/FIFO/reset/overflow/atomic output and font-provider generation lifecycle");
}

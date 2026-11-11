// Selected synthetic adapter, never accesses native desktop state.
module platform::displays::adapter;
import platform::displays @public;
Snapshot fixture;
fault failure;
uint captures;
fn void? capture(Snapshot* output)
{
    captures++;
    if (failure) return failure~;
    *output=fixture;
}

module display_probe_checks;
import platform::displays @public, platform::displays::adapter @public, display_checks, std::io;
alias displays=module platform::displays;
alias adapter=module platform::displays::adapter;
alias checks=module display_checks;
fn void run()
{
    adapter::fixture=checks::specimen(); adapter::failure={}; adapter::captures=0;
    Snapshot output;
    displays::capture(&output)!!;
    DisplayId old=output.id(0)!!; Snapshot saved=output;
    adapter::fixture.entries[0].name_storage[0]='X'; adapter::fixture.awareness=DpiAwareness.SYSTEM;
    displays::capture(&output)!!;
    checks::check(output.identity!=saved.identity && output.awareness==DpiAwareness.SYSTEM && saved.info(old)!!.name_storage[0]=='D' &&
        checks::@fault_is(output.info(old),displays::STALE_DISPLAY),"Fresh fake captures copy metadata and never repurpose old ID domains");
    ulong identity=output.identity;
    adapter::failure=displays::PLATFORM_FAILED;
    checks::check(checks::@fault_is(displays::capture(&output),displays::PLATFORM_FAILED) && output.identity==identity,"Backend failure preserves old snapshot publication");
    adapter::failure=displays::UNAVAILABLE;
    checks::check(checks::@fault_is(displays::capture(&output),displays::UNAVAILABLE) && output.identity==identity,"Unavailable backend preserves output");
    adapter::failure={}; adapter::fixture=checks::specimen(); adapter::fixture.entries[1].primary=true;
    checks::check(checks::@fault_is(displays::capture(&output),displays::INVALID_SNAPSHOT) && output.identity==identity,"Malformed late fake data preserves output");
    adapter::fixture=checks::specimen(); adapter::fixture.length=displays::LIMIT+1;
    checks::check(checks::@fault_is(displays::capture(&output),displays::CAPACITY) && output.identity==identity,"Overflow is distinct and atomic");
    adapter::fixture=checks::specimen(0); displays::capture(&output)!!;
    checks::check(!output.count()!! && checks::@fault_is(output.primary(),displays::NO_PRIMARY),"Empty fake enumeration publishes a valid snapshot");
    adapter::fixture=checks::specimen(); ulong before=displays::capture_sequence.load(); displays::capture_sequence.store(ulong::max);
    identity=output.identity;
    checks::check(checks::@fault_is(displays::capture(&output),displays::GENERATION_EXHAUSTED) && output.identity==identity,"Generation exhaustion preserves caller snapshot");
    displays::capture_sequence.store(before);
    uint calls=adapter::captures;
    checks::check(checks::@fault_is(displays::capture(null),displays::INVALID_SNAPSHOT) && adapter::captures==calls,"Null caller output rejects before provider work");
    adapter::fixture={}; adapter::failure={};
    io::printn("Display V174 synthetic capture checks passed: copied snapshots, unique IDs, empty/backend/malformed/capacity/generation atomicity");
}

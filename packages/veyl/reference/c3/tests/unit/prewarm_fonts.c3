module prewarm_font_checks;
import text @public, fallback_checks, std::io;
alias checks=module fallback_checks;
fn void values()
{
    text::TextSystem system;
    checks::check(checks::@fault_is(system.prewarm_fonts({}),text::TEXT_SYSTEM_CLOSED),"Prewarm rejects an uninitialized service even for an empty slice");
    system.init()!!;
    system.prewarm_fonts({})!!;
    ulong epoch=system.epoch;
    checks::check(!system.state.count && epoch==1,"Empty prewarm admits no fonts and preserves the service epoch");
    text::TextSystem copied=system;
    checks::check(checks::@fault_is(copied.prewarm_fonts({}),text::TEXT_SYSTEM_MOVED),"Copied TextSystem cannot bypass prewarm address ownership");
    uint thread=system.thread; system.thread++;
    checks::check(checks::@fault_is(system.prewarm_fonts({}),text::WRONG_THREAD),"Empty prewarm retains the optimized owner-thread guard"); system.thread=thread;
    system.close()!!;
    checks::check(checks::@fault_is(system.prewarm_fonts({}),text::TEXT_SYSTEM_CLOSED),"Closed service rejects prewarm before state access");
    io::printn("Prewarm admission passed: empty/moved/thread/closed service guards");
}

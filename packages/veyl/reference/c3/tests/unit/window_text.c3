module window_text_checks;
import text @public, fractional_text_checks, window_text_transaction_checks, ownership, std::io;
alias checks=module fractional_text_checks;
fn void run()
{
    text::TextSystem system; system.init()!!;
    text::WindowTextSystem service; service.init(&system)!!;
    checks::check(checks::@fault_is(system.close(),ownership::OWNERS_REMAIN),"Even an empty live window text service retains its checked parent attachment");
    checks::check(service.system()!!==&system,"Window text service composes an existing checked parent without a native window");
    text::WindowTextSystem moved=service;
    checks::check(checks::@fault_is(moved.system(),text::LINE_CACHE_MOVED) && checks::@fault_is(service.init(&system),text::LINE_CACHE_INITIALIZED),"Window text copy/reinitialization guards remain checked");
    uint thread=service.cache.thread; service.cache.thread++;
    checks::check(checks::@fault_is(service.system(),text::WRONG_THREAD),"Window text validates main-thread ownership"); service.cache.thread=thread;
    service.close()!!;
    checks::check(checks::@fault_is(service.system(),text::LINE_CACHE_CLOSED),"Closed WindowTextSystem rejects access");
    system.close()!!;
    window_text_transaction_checks::run();
    io::printn("Window text V189 value checks passed: checked parent composition, moved/closed/thread/reinitialization guards");
}

module desktop_services_checks;
import platform::services, std::io, libc;
alias svc=module platform::services;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("DESKTOP SERVICES V200 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn void run()
{
    char[4] input={'t','e','s','t'}; svc::Path copied=svc::path((String)input[..])!!; input[0]='X';
    check(copied.value()!!=="test","Paths copy caller UTF8 bytes");
    char[4097] oversized; char[1] invalid={(char)0xff};
    check(@fault_is(svc::path((String)oversized[..]),svc::CAPACITY) && @fault_is(svc::path((String)invalid[..]),svc::INVALID_OPTIONS) && @fault_is(svc::label("a\0b"),svc::INVALID_OPTIONS),"Native UTF8 length/NUL validity precede dispatch");
    svc::Context context;
    check(@fault_is(context.open_file(copied),svc::CLOSED),"Uninitialized context rejects before native invocation");
    context.init()!!; svc::Context moved=context;
    check(@fault_is(moved.open_url("https://example.invalid"),svc::MOVED),"Copied context fails address authority before shell invocation");
    uint thread=context.thread; context.thread++;
    check(@fault_is(context.open_file(copied),svc::WRONG_THREAD),"Optimized context checks owning thread"); context.thread=thread;
    context.busy=true;
    check(@fault_is(context.close(),svc::BUSY) && @fault_is(context.open_file(copied),svc::BUSY),"Reentrant/close calls reject while native modal operation is active"); context.busy=false;
    svc::Path[1] output; output[0]=copied;
    check(@fault_is(context.choose_paths({},{}),svc::INVALID_OPTIONS) && output[0].value()!!=="test","Empty output admission leaves caller values unchanged");
    svc::PromptOptions prompt={.message=svc::message("Message")!!};
    svc::PromptButton[2] duplicate={svc::button("One",svc::ButtonKind.OK)!!,svc::button("Two",svc::ButtonKind.OK)!!};
    check(@fault_is(context.prompt(prompt,duplicate[..]),svc::INVALID_OPTIONS),"Duplicate reserved prompt button IDs reject before native UI");
    context.open_file({})!!; context.reveal({})!!;
    context.close()!!; context.dispose();
    check(@fault_is(context.open_url("https://example.invalid"),svc::CLOSED),"Closed context retains checked tombstone");
    io::printn("Desktop services V200 values passed: copied bounded UTF8, reserved IDs, empty/cancel-safe output admission and initialized/address/thread/busy/closed guards; no desktop action");
}

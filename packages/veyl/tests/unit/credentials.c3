module credential_checks;
import gpui @public,gpui::credentials,gpui::tasks @public,platform::credentials @public,std::io,libc;
alias values=module platform::credentials;
alias service=module gpui::credentials;
fn void check(bool condition,String message)
{ if(!condition){io::eprintfn("CREDENTIAL CHECK FAILED: %s",message);libc::exit(1);} }
macro bool @fault_is(#expression,fault expected)
{if(catch error=#expression)return error==expected;return false;}
macro void @finish(gpui::App* app,#task)
{
    for(uint i=0;i<8 && !#task.is_finished()!!;i++) {check(app.wait_background(5000)!!,"Credential worker finishes within bound");app.flush()!!;}
    check(#task.is_finished()!!,"Credential result reaches foreground Task");
}
fn void run()
{
    values::Target key=values::target("example.test:url=https://example.invalid")!!;
    check(key.value()!!=="example.test:url=https://example.invalid","Target preserves explicit application namespace");
    check(@fault_is(values::target(""),values::INVALID_VALUE),"Empty credential target rejected");
    check(@fault_is(values::target("a\x00b"),values::INVALID_VALUE),"Embedded target NUL rejected");
    check(@fault_is(values::username("\xFF"),values::INVALID_VALUE),"Username requires valid UTF8");
    char[3] bytes={0,255,128};values::Password secret=values::password(bytes[..])!!;
    check(secret.value()!!.len==3 && secret.bytes[1]==255,"Password preserves arbitrary bytes including NUL and invalid UTF8");
    char[values::PASSWORD_LIMIT+1] large;
    check(@fault_is(values::password(large[..]),values::CAPACITY),"Password limit checked before background admission");
    check(values::password(large[:values::PASSWORD_LIMIT])!!.length==values::PASSWORD_LIMIT,"Exact Windows blob limit admitted");
    key.length=values::TARGET_LIMIT+1;check(@fault_is(key.value(),values::CAPACITY),"Forged copied target length is checked");
    io::printn("Credential copied-value checks passed: explicit target, UTF8 names and arbitrary bounded password bytes");
}
// Called only after installing a fake backend. No real credential store access.
fn void round_trip()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;
    values::Target key=values::target("gpui-c3.fixture:url=https://example.invalid")!!;
    char[3] bytes={0,255,128};
    service::CompletionTask written=service::write(app,key,values::username("alice")!!,values::password(bytes[..])!!)!!;
    @finish(app,written);check(written.take_result()!!.completed,"Write completes through background handoff");written.release()!!;
    service::ReadTask read=service::read(app,key)!!;@finish(app,read);
    values::ReadResult result=read.take_result()!!;read.release()!!;
    check(result.found && result.username.value()!!=="alice" && result.password.length==3 && result.password.bytes[1]==255,"Task result owns copied name and arbitrary password bytes");
    service::CompletionTask deleted=service::delete(app,key)!!;@finish(app,deleted);
    check(deleted.take_result()!!.completed,"Delete completes through background handoff");deleted.release()!!;
    read=service::read(app,key)!!;@finish(app,read);check(!read.take_result()!!.found,"Missing credential remains distinct from an error");read.release()!!;
    app.close()!!;
}

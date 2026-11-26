// Test-only credential backend: only deterministic copied fixtures.
module platform::credentials::backend @private;
import platform::credentials @public;
alias values=module platform::credentials;
values::ReadResult fixture;
bool fail;
uint writes,reads,deletes;
values::Target seen_target;
fn void? write(values::Target target,values::Username username,values::Password password)
{ writes++;seen_target=target;if(fail)return values::NATIVE_FAILED~;fixture={true,username,password}; }
fn values::ReadResult? read(values::Target target)
{ reads++;seen_target=target;if(fail)return values::NATIVE_FAILED~;return fixture; }
fn void? delete(values::Target target)
{ deletes++;seen_target=target;if(fail)return values::NATIVE_FAILED~;fixture={}; }

module credential_backend_probe;
import credential_checks,platform::credentials::backend @public,platform::credentials,gpui,gpui::credentials,gpui::tasks @public,std::io;
alias checks=module credential_checks;alias backend=module platform::credentials::backend;
fn void run()
{
    backend::fixture={};backend::fail=false;checks::round_trip();
    checks::check(backend::writes==1 && backend::reads==2 && backend::deletes==1,"All credential requests use only the injected fixture backend");
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;
    backend::fail=true;
    gpui::credentials::ReadTask task=gpui::credentials::read(app,platform::credentials::target("fixture:error")!!)!!;
    checks::@finish(app,task);
    checks::check(task.status()!!.error==platform::credentials::NATIVE_FAILED,"Worker backend error is preserved in Task status");task.release()!!;
    backend::fail=false;app.close()!!;
    io::printn("Credential Task fixture checks passed: write/read/delete/error and joined app shutdown; no real credential access");
}

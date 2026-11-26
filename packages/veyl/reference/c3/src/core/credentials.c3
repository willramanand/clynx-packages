// Pinned GPUI Windows credential tasks adapted to explicit checked C3 Tasks.
// Worker inputs/results are copied values; no App, Window or native handles.
module gpui::credentials;
import gpui @public, gpui::background, gpui::tasks;
import platform::credentials @public, platform::credentials::backend @public;
alias values=module platform::credentials;
alias backend=module platform::credentials::backend;
alias ReadTask=tasks::Task{values::ReadResult};
alias CompletionTask=tasks::Task{values::Completion};
struct WriteInput @private { values::Target target; values::Username username; values::Password password; }
fn void? run_write(background::Context{WriteInput,values::Completion} context) @private
{ WriteInput input=context.read()!; backend::write(input.target,input.username,input.password)!; context.complete({true})!; }
fn void? run_read(background::Context{values::Target,values::ReadResult} context) @private
{ context.complete(backend::read(context.read()!)!)!; }
fn void? run_delete(background::Context{values::Target,values::Completion} context) @private
{ backend::delete(context.read()!)!; context.complete({true})!; }
fn CompletionTask? write(gpui::App* app,values::Target target,values::Username username,values::Password password)
{
    (void)target.value()!; (void)username.value()!; (void)password.value()!;
    return background::spawn{WriteInput,values::Completion}(app,{target,username,password},&run_write);
}
fn ReadTask? read(gpui::App* app,values::Target target)
{ (void)target.value()!; return background::spawn{values::Target,values::ReadResult}(app,target,&run_read); }
fn CompletionTask? delete(gpui::App* app,values::Target target)
{ (void)target.value()!; return background::spawn{values::Target,values::Completion}(app,target,&run_delete); }

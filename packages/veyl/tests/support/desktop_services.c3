module platform::services::backend @private;
import platform::services @public;
alias svc=module platform::services;
uint calls;
svc::DialogState state=svc::DialogState.ACCEPTED;
bool fail;
svc::OpenOptions seen_open; svc::SaveOptions seen_save; svc::PromptOptions seen_prompt;
fn svc::PathSelection? choose_paths(svc::OpenOptions options,svc::Path[] output)
{
    calls++; seen_open=options; if (fail) return svc::NATIVE_FAILED~;
    if (state==svc::DialogState.CANCELLED) return {state,0};
    if (output.len<2) return svc::CAPACITY~;
    output[0]=svc::path("C:/selected/a.txt")!; output[1]=svc::path("C:/selected/é.txt")!;
    return {state,2};
}
fn svc::DialogState? save_path(svc::SaveOptions options,svc::Path* output)
{ calls++; seen_save=options; if (fail) return svc::NATIVE_FAILED~; if (state==svc::DialogState.ACCEPTED) *output=svc::path("C:/selected/new.txt")!; return state; }
fn svc::PromptSelection? prompt(svc::PromptOptions options,svc::PromptButton[] buttons)
{ calls++; seen_prompt=options; if (fail) return svc::NATIVE_FAILED~; return {state,(uint)buttons.len-1}; }
fn void? open_target(String target) { calls++; if (fail) return svc::NATIVE_FAILED~; }
fn void? reveal(String target) { calls++; if (fail) return svc::NATIVE_FAILED~; }
fn svc::Path? app_path()
{ calls++; if (fail) return svc::NATIVE_FAILED~; return svc::path("C:/gpui-c3/check.exe"); }

module desktop_services_probe_checks;
import platform::services, platform::services::backend @public, desktop_services_checks, std::io;
alias svc=module platform::services;
alias backend=module platform::services::backend;
alias checks=module desktop_services_checks;
fn void run()
{
    svc::Context context; context.init()!!;
    svc::Path[2] paths; paths[0]=svc::path("unchanged")!!;
    svc::OpenOptions options={.kind=svc::OpenKind.FOLDERS,.multiple=true,.prompt=svc::label("Choose")!!};
    svc::PathSelection selected=context.choose_paths(options,paths[..])!!;
    checks::check(selected.state==svc::DialogState.ACCEPTED && selected.count==2 && paths[1].value()!!=="C:/selected/é.txt" && backend::seen_open.kind==svc::OpenKind.FOLDERS && backend::seen_open.multiple,"Portable backend receives copied folder/multiple/label options and returns UTF8 selections");
    backend::state=svc::DialogState.CANCELLED; paths[0]=svc::path("unchanged")!!;
    checks::check(context.choose_paths(options,paths[..])!!.state==svc::DialogState.CANCELLED && paths[0].value()!!=="unchanged","Cancellation remains distinct and preserves caller output");
    checks::check(context.save_path({},&paths[0])!!==svc::DialogState.CANCELLED && paths[0].value()!!=="unchanged","Save cancellation preserves caller output");
    backend::state=svc::DialogState.ACCEPTED; backend::fail=true;
    checks::check(checks::@fault_is(context.save_path({},&paths[0]),svc::NATIVE_FAILED) && !context.busy && paths[0].value()!!=="unchanged","Native failure restores modal guard and preserves output"); backend::fail=false;
    svc::PromptButton[2] buttons={svc::button("Continue",svc::ButtonKind.OK)!!,svc::button("Cancel",svc::ButtonKind.CANCEL)!!};
    svc::PromptOptions prompt={.level=svc::PromptLevel.WARNING,.message=svc::message("Message")!!,.detail=svc::message("Detail")!!};
    checks::check(context.prompt(prompt,buttons[..])!!.index==1 && backend::seen_prompt.level==svc::PromptLevel.WARNING,"Prompt maps copied level/message/detail and button selection");
    context.save_path({svc::path("C:/selected")!!,svc::label("new.txt")!!},&paths[0])!!;
    checks::check(paths[0].value()!!=="C:/selected/new.txt","Accepted save copies path before backend temporary lifetime ends");
    uint count=backend::calls; context.open_url("https://example.invalid")!!; context.open_file(paths[0])!!; context.reveal(paths[0])!!;
    checks::check(backend::calls==count+3,"URL/file/reveal dispatch uses the checked services boundary");
    context.close()!!;
    io::printn("Desktop services V200 synthetic passed: copied open/folder/multiple/save/prompt/shell requests, cancellation/fault atomicity and guarded context; no real desktop invocation");
}

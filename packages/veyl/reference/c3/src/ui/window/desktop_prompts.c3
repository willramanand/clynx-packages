// Prompt-only adaptation of pinned GPUI Windows dialog.rs, f0d896f2c18a543335eb155f729d36b624695591.
// Zed Industries, Apache-2.0. Checked C3 foreground Task ownership is original.
module gpui::desktop;
import gpui @public,gpui::future,gpui::tasks @public,platform::services @public,platform::desktop @public,ui::windows @public;
alias svc=module platform::services;
alias PromptTask=tasks::Task{svc::PromptSelection};
alias prompt_future=module gpui::future;
fn gpui::TaskPoll? poll_prompt(prompt_future::Context{platform::desktop::Prompt,svc::PromptSelection} context) @private
{
    gpui::TaskSlot* slot=gpui::poll_slot(context.token,platform::desktop::Prompt,svc::PromptSelection)!;
    platform::desktop::Prompt* pending=slot.state;svc::PromptSelection result;
    if(!pending.poll(pending.state,&result)!){context.sleep_for(10)!;return gpui::TaskPoll.PENDING;}
    context.complete(result)!;return gpui::TaskPoll.READY;
}
// Options and labels are copied before return. No borrowed slices or Window/App
// pointers enter the STA worker. Cancel/release explicitly retire native work.
fn PromptTask? Host.prompt_async(&self,ui::windows::AnyWindowHandle owner,svc::PromptOptions options,svc::PromptButton[] buttons)
{
    State* state;ui::windows::Record* record=control_target(self,owner,&state)!;
    if(!state.services.prompt)return platform::desktop::UNAVAILABLE~;
    // Reuse the exact synchronous facade's input validation without showing UI.
    if((uint)options.level>2 || !buttons.len || buttons.len>svc::BUTTON_LIMIT)return svc::INVALID_OPTIONS~;
    if(!options.message.value()!.len)return svc::INVALID_OPTIONS~;(void)options.detail.value()!;
    bool ok,cancel;
    foreach(button:buttons){
        if((uint)button.kind>2 || !button.label.value()!.len)return svc::INVALID_OPTIONS~;
        if(button.kind==svc::ButtonKind.OK){if(ok)return svc::INVALID_OPTIONS~;ok=true;}
        if(button.kind==svc::ButtonKind.CANCEL){if(cancel)return svc::INVALID_OPTIONS~;cancel=true;}
    }
    // Refuse task/effect capacity failures before starting any native UI. The
    // guarded backend admission does not dispatch application work.
    (void)gpui::task_room(state.windows.app)!;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    platform::desktop::Prompt pending=state.services.prompt(state.driver.user,record.desktop.target,options,buttons)!;
    defer pending.dispose();
    if(!pending.state || !pending.poll || !pending.release)return svc::NATIVE_FAILED~;
    return prompt_future::adopt{platform::desktop::Prompt,svc::PromptSelection}(state.windows.app,&pending,&poll_prompt);
}

// Pinned GPUI Windows dialog.rs/platform.rs f0d896f2c18a543335eb155f729d36b624695591.
// Zed Industries, Apache-2.0. Checked single-path C3 Task facade is original.
module gpui::desktop;
import gpui @public,gpui::future,gpui::tasks @public,platform::services @public,platform::desktop @public,ui::windows @public;
alias path_svc=module platform::services;
alias PathTask=tasks::Task{path_svc::SinglePathSelection};
alias path_future=module gpui::future;
fn gpui::TaskPoll? poll_path_dialog(path_future::Context{platform::desktop::PathDialog,path_svc::SinglePathSelection} context) @private
{
    gpui::TaskSlot* slot=gpui::poll_slot(context.token,platform::desktop::PathDialog,path_svc::SinglePathSelection)!;
    platform::desktop::PathDialog* pending=slot.state;path_svc::SinglePathSelection result;
    if(!pending.poll(pending.state,&result)!){context.sleep_for(10)!;return gpui::TaskPoll.PENDING;}
    context.complete(result)!;return gpui::TaskPoll.READY;
}
fn PathTask? adopt_path(State* state,platform::desktop::PathDialog* pending) @private
{
    if(!pending.state || !pending.poll || !pending.release)return path_svc::NATIVE_FAILED~;
    return path_future::adopt{platform::desktop::PathDialog,path_svc::SinglePathSelection}(state.windows.app,pending,&poll_path_dialog);
}
// This initial API accepts exactly one file OR one folder. Multiple selections
// are deliberately rejected before backend admission.
fn PathTask? Host.choose_path_async(&self,ui::windows::AnyWindowHandle owner,path_svc::OpenOptions options)
{
    State* state;ui::windows::Record* record=control_target(self,owner,&state)!;
    if(options.multiple || (uint)options.kind>1)return path_svc::INVALID_OPTIONS~;
    (void)options.prompt.value()!;
    if(!state.services.choose_path)return platform::desktop::UNAVAILABLE~;
    (void)gpui::task_room(state.windows.app)!;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    platform::desktop::PathDialog pending=state.services.choose_path(state.driver.user,record.desktop.target,options)!;
    defer pending.dispose();return adopt_path(state,&pending);
}
// The Task returns a copied selected path; showing this dialog writes no file.
fn PathTask? Host.save_path_async(&self,ui::windows::AnyWindowHandle owner,path_svc::SaveOptions options)
{
    State* state;ui::windows::Record* record=control_target(self,owner,&state)!;
    (void)options.directory.value()!;(void)options.suggested_name.value()!;
    if(!state.services.save_path)return platform::desktop::UNAVAILABLE~;
    (void)gpui::task_room(state.windows.app)!;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    platform::desktop::PathDialog pending=state.services.save_path(state.driver.user,record.desktop.target,options)!;
    defer pending.dispose();return adopt_path(state,&pending);
}

// Explicit registry authority remains reserved while native work is pending.
alias PathsTask=tasks::Task{path_svc::PathsSelection};
struct PathsCapture @private {platform::desktop::PathsDialog pending;path_svc::PathResults* registry;}
fn void PathsCapture.dispose(&self)
{self.pending.dispose();if(self.registry)path_svc::unreserve_path_results(self.registry);*self={};}
fn gpui::TaskPoll? poll_paths_dialog(path_future::Context{PathsCapture,path_svc::PathsSelection} context) @private
{
    gpui::TaskSlot* slot=gpui::poll_slot(context.token,PathsCapture,path_svc::PathsSelection)!;
    PathsCapture* capture=slot.state;path_svc::PathsSelection result;defer result.dispose();
    if(!capture.pending.poll(capture.pending.state,capture.registry,&result)!){context.sleep_for(10)!;return gpui::TaskPoll.PENDING;}
    context.complete_adopt(&result)!;return gpui::TaskPoll.READY;
}
fn PathsTask? Host.choose_paths_async(&self,ui::windows::AnyWindowHandle owner,path_svc::OpenOptions options,path_svc::PathResults* registry)
{
    State* state;ui::windows::Record* record=control_target(self,owner,&state)!;
    if((uint)options.kind>1)return path_svc::INVALID_OPTIONS~;(void)options.prompt.value()!;
    if(!state.services.choose_paths)return platform::desktop::UNAVAILABLE~;
    (void)gpui::task_room(state.windows.app)!;
    path_svc::reserve_path_results(registry)!;PathsCapture capture={.registry=registry};defer capture.dispose();
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    capture.pending=state.services.choose_paths(state.driver.user,record.desktop.target,options)!;
    if(!capture.pending.state || !capture.pending.poll || !capture.pending.release)return path_svc::NATIVE_FAILED~;
    return path_future::adopt{PathsCapture,path_svc::PathsSelection}(state.windows.app,&capture,&poll_paths_dialog);
}

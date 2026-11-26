module platform::services;
import platform, platform::services::backend @public;
struct Context { Context* anchor; uint thread; bool closed,busy; }
fn void? Context.init(&self)
{ if (self.anchor) return INITIALIZED~; self.anchor=self; self.thread=platform::thread_id(); }
fn void? context_ok(Context* self) @private
{
    if (!self.anchor || self.closed) return CLOSED~;
    if (self.anchor!=self) return MOVED~;
    if (self.thread!=platform::thread_id()) return WRONG_THREAD~;
    if (self.busy) return BUSY~;
}
fn void? Context.close(&self) { context_ok(self)!; self.closed=true; }
fn void Context.dispose(&self) { if (self.anchor && !self.closed) self.close()!!; }
// Calls are synchronous; Windows borrows an active same-thread owner when one
// exists, otherwise parentless. No public/retained framework window binding.
// Native modal loops may pump messages; reject reentrant context operations.
fn PathSelection? Context.choose_paths(&self,OpenOptions options,Path[] output) @noinline
{
    context_ok(self)!; if ((uint)options.kind>1 || !output.len || output.len>PATH_COUNT_LIMIT) return INVALID_OPTIONS~;
    (void)options.prompt.value()!;
    self.busy=true; defer self.busy=false;
    return backend::choose_paths(options,output);
}
fn DialogState? Context.save_path(&self,SaveOptions options,Path* output) @noinline
{
    context_ok(self)!; if (!output) return INVALID_OPTIONS~;
    (void)options.directory.value()!; (void)options.suggested_name.value()!;
    self.busy=true; defer self.busy=false;
    return backend::save_path(options,output);
}
fn PromptSelection? Context.prompt(&self,PromptOptions options,PromptButton[] buttons) @noinline
{
    context_ok(self)!; if ((uint)options.level>2 || !buttons.len || buttons.len>BUTTON_LIMIT) return INVALID_OPTIONS~;
    if (!options.message.value()!.len) return INVALID_OPTIONS~; (void)options.detail.value()!;
    bool ok,cancel;
    foreach (entry : buttons)
    {
        if ((uint)entry.kind>2 || !entry.label.value()!.len) return INVALID_OPTIONS~;
        if (entry.kind==ButtonKind.OK) { if (ok) return INVALID_OPTIONS~; ok=true; }
        if (entry.kind==ButtonKind.CANCEL) { if (cancel) return INVALID_OPTIONS~; cancel=true; }
    }
    self.busy=true; defer self.busy=false;
    return backend::prompt(options,buttons);
}
fn void? Context.open_url(&self,String url)
{
    context_ok(self)!; if (url.len>PATH_LIMIT) return CAPACITY~; if (!url.len || !valid_text(url)) return INVALID_OPTIONS~;
    self.busy=true; defer self.busy=false; backend::open_target(url)!;
}
fn void? Context.open_file(&self,Path target)
{
    context_ok(self)!; String value=target.value()!; if (!value.len) return;
    self.busy=true; defer self.busy=false; backend::open_target(value)!;
}
fn void? Context.reveal(&self,Path target)
{
    context_ok(self)!; String value=target.value()!; if (!value.len) return;
    self.busy=true; defer self.busy=false; backend::reveal(value)!;
}

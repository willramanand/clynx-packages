# Asynchronous Windows prompts

`Host.prompt_async(owner, options, buttons)` returns
`gpui::desktop::PromptTask`, an alias of
`gpui::tasks::Task{platform::services::PromptSelection}`. The owner is an
existing checked `AnyWindowHandle` belonging to that Host. Options and button
labels are copied before the call returns. The main thread continues ordinary
Host/App work while a dedicated STA thread runs the native prompt.

Use ordinary explicit Task operations: `clone()` creates another checked lease,
`take()` clears the source handle, `cancel()` cancels pending work, and
`release()` consumes a lease. Releasing the final attached lease cancels its
native request. `take_result()` transfers the completed selection once;
`read_result()` reads its copied value. Assignment does not retain ownership.
Owner removal cancels outstanding requests; a surviving Task completes with a
`CANCELLED` selection. Explicit Task cancellation reports `TASK_CANCELLED`.

Requests serialize per native owner. Different owners can show independently.
Cancelling a queued request does not cancel the active request or its owner.
Internal cancellation can close a prompt that offers no Cancel button; ordinary
Esc/X cancellation is still vetoed when no Cancel button was offered.

This prompt-only slice follows pinned GPUI
[`gpui_windows/src/dialog.rs`](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/dialog.rs)
(Zed Industries, Apache-2.0). Its C3 ownership, queue and task adapters are
original. Native ABI, HWNDs, COM pointers and worker pointers remain private.

The current explicit native close/release API is synchronous. It marks the
owner closing, revokes modal repaint callbacks, cancels queued/active prompts,
and waits for native thread completion before `DestroyWindow`. During that
wait it pumps **sent messages only**, allowing native modal owner calls to
finish; it does not dispatch queued user input. Owned descendant windows are
retired before a parent's `DestroyWindow` can destroy them. This preserves the
current close contract and does not implement upstream's asynchronous
`when_idle()` close future.

Foreground completion polls every 10 ms only while a prompt Task is pending.
There are no prompt polling wakes after completion or cancellation. A native
worker uses a cancellation timer while its modal loop runs. Portable/custom
drivers without the optional prompt hook return `platform::desktop::UNAVAILABLE`.
Single-path open/save selection also has [asynchronous Host APIs](async-paths.md)
using this same owner FIFO. Existing synchronous path/shell facades remain;
multiple-path selection and asynchronous shell operations are deferred.

Focused coverage is in `tests/unit/async_prompt.c3` and
`tests/platform/windows/async_prompt_adapter.c`: actual public Host admission
with a fake backend, checked Task ownership and results, copied options,
per-owner queueing, independent owners, queued/active cancellation, internal
no-Cancel cancellation, and joined-before-destroy with a hidden owned HWND
whose fake STA body sends a synchronous owner message during cancellation.
No real user prompt, input injection or OS setting change is required. Broad
platform, performance, IME and accessibility qualification remains deferred.

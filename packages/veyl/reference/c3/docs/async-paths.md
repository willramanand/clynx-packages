# Asynchronous path selection

`Host.choose_path_async(owner, options)` and
`Host.save_path_async(owner, options)` return `gpui::desktop::PathTask`, an
alias of `gpui::tasks::Task{platform::services::SinglePathSelection}`. A result
contains `DialogState state` and a copied `Path path`. Read the path when the
state is `ACCEPTED`; cancellation returns an empty path.

Choose accepts one file or one folder, according to `OpenOptions.kind`.
`multiple=true` returns `INVALID_OPTIONS` before native admission. This initial
single-path API preserves its copied result contract. Save
returns the chosen pathname; the dialog does not write a file.

The owner is an existing checked `AnyWindowHandle` belonging to that Host.
Options and UTF-16 native inputs are copied before return. Prompt, choose and
save requests share the same per-window FIFO, dedicated STA execution,
cancellation timer and joined-close machinery described in
[async-prompts.md](async-prompts.md). Different owners may operate independently.
No borrowed App/Window or option slices enter the worker.

Use explicit Task `clone()`, `take()`, `release()`, `cancel()` and result
operations. Assignment does not retain ownership. Owner removal cancels
surviving requests with a `CANCELLED` result; explicit Task cancellation reports
`TASK_CANCELLED`. Last attached lease release cancels its native request.
Foreground tasks poll every 10 ms only while pending. Portable/custom drivers
without the optional choose/save hooks return `platform::desktop::UNAVAILABLE`.

The implementation adapts pinned GPUI Windows
[`dialog.rs`](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/dialog.rs)
and
[`platform.rs`](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/platform.rs)
(Zed Industries, Apache-2.0), with an original checked C3 task/queue adapter.
Open uses the source's file-exists/folder flags and optional button label.
Save retains its best-effort directory/name hints and All files filter. Native
ABI and identities remain private. The existing synchronous services remain
available; shell operations remain deferred.

Focused checks are `tests/unit/async_paths.c3` and
`tests/platform/windows/async_paths_adapter.c`: public Host/Task ownership,
copied Unicode paths/options, explicit multiple rejection, shared prompt/path
queueing, independent owners, queued/active cancellation, fake-COM success and
failure cleanup, and a hidden owned descendant whose fake STA synchronously
messages its owner during joined close. Checks show no real user dialog, inject
no input, write no user file and change no OS setting. Broad platform,
performance, IME and accessibility qualification remains deferred.


`Host.choose_paths_async(owner, options, &results)` adds an owned collection
result without changing the single-path APIs. Initialize an address-stable
`platform::services::PathResults results` on the main thread first. The returned
`gpui::desktop::PathsTask` is `Task{platform::services::PathsSelection}`.
`OpenOptions.multiple` enables multiple selection; `false` still returns a
collection of the chosen single item. Files and folders use the existing kind
selector. Mixed file/folder selection remains unsupported.

A successful selection contains an explicit typed `Paths` owner. Use
`count()`, `path_at(index)` or `copy_paths(output)` to obtain copied C3 paths.
Each collection has no fixed selection-count bound; the native worker allocates
for `GetResults().GetCount()`, preserves order, and stages every path before
publication. Each individual path retains `PATH_LIMIT` (4096 UTF8 bytes).
Oversize names report `CAPACITY`; native failures and late collection admission
failures publish no partial result. Zero native results and owner removal return
`CANCELLED` with an empty owner. The native selection does not write files.

The result is disposable: use Task `take_result()` to transfer it once or
`clone_result()` to obtain an independent lease. Plain `read_result()` and
`try_read()` are intentionally unavailable for this result type. `Paths` and
`PathsSelection` provide explicit `clone()`, `take()`, `release()` and
`dispose()`; assignment aliases a lease and does not retain it. Release results
before closing their registry. Keep the registry's storage alive and at the same
address through every pending task, task output, and transferred/cloned result.
`PathResults.close()` rejects both pending requests and surviving result owners.
The existing lease machinery permits 64 live collections and 256 owner leases
per registry; exhausted result admission reports `ownership::CAPACITY`.
Task cancellation, final task-lease release, native failure, and owner removal
release the pending registry reservation exactly once. Registry operations and
result access check thread, address, and lease validity in optimized builds.
These conventions do not establish memory safety or OS sandboxing.

Collection checks extend the same focused fixtures with 40 ordered paths,
single-choice collection mode, zero results, late item failure, oversized names,
undersized-output atomicity, explicit cloning/transfer, stale assignment aliases,
registry close rejection while pending/completed, result-capacity failure, and
cancel/failure/drop/owner-removal cleanup. Native cases use fake COM on dedicated
STAs and the existing shared prompt/path FIFO; no real user dialog is shown.

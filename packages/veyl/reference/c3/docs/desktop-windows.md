# Native desktop window ownership

T94 connects [retained window identities](windows.md) to private per-window
renderer ownership through `gpui::desktop::Host`. The real Windows driver is
compiled; current routing/lifetime execution uses fake transports. Live
multi-window/GPU review remains unrun.

Initialize an address-stable Host against an App. `host.open(&any_view,title,
width,height)!` admits a retained root/Tree and then opens a native renderer.
Success clears the supplied root owner; failure keeps it and unwinds partial
CPU/native state. Titles use checked UTF8 without embedded zero bytes, below 255
bytes. Initial dimensions are 1–16384 pixels. Each target owns its renderer
registry explicitly; no OS/wgpu handle enters the public API.

```c3
desktop::Host host;
host.init(&app)!;
defer host.close()!!;
windows::AnyWindowHandle window=host.open(&root,"Example",640,480)!;
```

The App and Host storage must outlive all window-handle access. `host.close()`
removes every owned window and releases renderers, trees and root views. Its
closed registry remains in caller-owned Host storage as a tombstone, so copied
handles reject after close while Host storage still exists. That check does not
permit access after Host storage itself is gone. Ordinary assignment does not
retain Host ownership; copying/moving an initialized Host fails its anchor check.

## Event and frame loop

Allocate `desktop::RoutedBatch` in stable caller storage; it contains the full
bounded input batch. `host.next(&batch,wait,timeout_ms)!` returns:

| Step | Meaning |
|---|---|
| INPUT | Copied input/dirty state and exact nonowning window handle |
| CLOSED | Native close retired that window; returned identity identifies the retired record |
| IDLE | No batch available within the requested work/wait policy |
| EMPTY | No native targets remain |

Polling rotates its starting slot for fairness. It scans without blocking, then
performs at most one App/timer/background-signal-aware wait if idle and requested.
A thread-level wake for another window triggers a rescan. Closing one window
leaves others live. The Windows queue uses HWND filtering and stops when a window
is destroyed, before its null HWND could select other windows' messages. WM_QUIT
is remembered for the other windows on that thread.

Handle events through model/controller updates or `batch.window.dispatch(event)`.
For a present key ticket, call `host.key_decision(window,ticket,consumed)!` exactly
once. Pending translation blocks that target's next poll; other targets continue.
If remaining input is blocked, `next` returns `input::KEY_PENDING`. Foreign or
duplicate tickets reject, and native decision failure preserves the pending
ticket. Removing a target may discard its pending ticket. Text/IME settings use
`host.text_input(window,settings)!`, preserving the typed availability result.
Chord/edit/IME controllers remain explicit caller responsibilities.

After input, flush App effects and call `host.draw()!`. Dirty shared windows build
and commit through CPU Taffy, then their scenes reach the matching renderer.
Presentation has a separate pending flag: false/fault results retry without
rebuilding a clean tree. Zero viewports defer until restored. Native dirty/resize
packets schedule the matching target. Failed root rendering retains the prior
scene/dependencies. Driver calls reject reentrant target lifecycle changes.

The existing counter remains the default. A compiled two-window example is
available for later live review:

```powershell
./tools/run.ps1 -Multi
./tools/run.ps1 -Multi -Smoke
```

Each window has an independent clickable model. Escape closes the current window.
These commands open native windows; neither ran during headless T94 work.
Complete Window/AppContext services, DPI, per-view caches, accessibility, broad
input/IME and GPU qualification remain. See [T94 validation](validation-history.md#validation-t94).

The [scoped key consumer adapter](desktop-key-consumer.md) now connects numeric
and named bindings, raw/default/editor completion and chord expiry to native
Host key decisions, with saved acknowledgement retry. Manual key_decision remains
available for existing applications.

## Application-owned text input

`ui::input_handler::Registry` binds to one App. A `Handler` explicitly owns a
checked lease; clone/take/release and checked weak upgrades follow the same
main-thread rules as other engine resources. `capture::{Target,Payload}` keeps a
weak typed model target and an explicitly owned callback capture. Disposable
captures require adopt/bind_clone; callback views and controls expire on return.

`Element.handle_input(handler)` borrows until frame admission. Current/draft
listener banks retain independent pins, so failed frames preserve the committed
provider and cached views replay its registration. A focused enabled descendant
supplies the active provider; omission/focus loss retires that frame's authority.
The provider may use a multiline model independent of the built-in single-line
Buffer. Its model and editing policy remain application responsibilities.

Requests/replies use UTF8 text with explicitly named `Utf16Range`/selection
values. Queries cover selected/marked text, adjusted text ranges, bounds,
selection rectangles, point indices and input acceptance; mutation requests
cover replacement, marked replacement, unmarking and composition start. Reply
text is copied into the caller's bounded slice (up to 64 KiB); excess capacity,
invalid metadata or callback faults publish no partial output. Provider side
effects are not rolled back. Focus/layout/publication changes during a query
reject stale output. Calls through saved controls during resource teardown are
rejected by the App mutation barrier.

`AnyWindowHandle.input_request` and scoped Context queries use committed state.
The Host derives clipped device-pixel caret settings from provider logical
bounds, including a one-device-pixel minimum insertion width, and clears native
configuration on detach. Raw text, composition and owned chord replay invoke the
provider after the previous model scope ends; existing key decisions acknowledge
the actual handled result exactly once. A built-in Controller may still handle
navigation, selection, deletion, clipboard and undo while the provider handles
text/composition. Prefer-character decisions respect actionless providers too.

The workbench search field demonstrates this adapter over its existing model,
history and preedit session. Its single-line limit and refusal of explicit
replacement ranges during preedit are application policy, not restrictions on
the generic provider. The tests include independent multiline/supplementary
models, genuine cached hits, failed frames, weak target retirement and native
transport decisions. Real Windows IME interoperability remains unqualified.

## Typed close decisions

Create native windows with `Options.close_requests=true`, then register
`ui::window::should_close::{Target,Payload}.on_should_close`, `adopt` or `clone`.
The Window owns the replaceable callback and explicit capture; its target is
weak. `CloseBinding.cancel()` revokes the current registration, and saved capture
views expire when delivery ends. Copying a binding or resource does not retain it.

Host polling delivers the callback on the owning thread after native dispatch
and batch validation, before reflow/input publication. It sees the previously
committed logical Window geometry. A true result accepts close; false refuses.
An expired target accepts close. Fallible callback errors save a conservative
refusal and propagate; native acknowledgement failure preserves the exact request
and decision for retry without calling the callback twice or losing held input.
A manual acknowledgement can consume or replace that request; a later native
request receives its own decision. With no callback, manual decisions retain
their existing behavior.

The workbench registers an accepting callback on each native window and capable
injected drivers. Its checked Debug production checks cover both close orders,
peer survival, failed acknowledgement retry and cleanup. Focused optimized checks
also cover weak targets, root replacement, capture cancellation and failures.
An additional checked O0/O1 probe posts actual `WM_CLOSE` to two owned hidden
inactive HWNDs and verifies normal Host delivery after WndProc returns, both close
orders, refusal/acceptance, duplicate requests and cleanup. Reports explicitly
record its live hashed test fixtures over frozen wave 11 production. Broader
visible qualification remains separate.

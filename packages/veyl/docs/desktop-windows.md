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
input/IME and GPU qualification remain. See [T94 validation](validation-t94.md).

The [scoped key consumer adapter](desktop-key-consumer.md) now connects numeric
and named bindings, raw/default/editor completion and chord expiry to native
Host key decisions, with saved acknowledgement retry. Manual key_decision remains
available for existing applications.

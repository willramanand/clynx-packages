# Private Windows accessibility bridge

This bridge reuses the exact `accesskit 0.24.1`, `accesskit_consumer 0.38.0`
and `accesskit_windows 0.34.0` versions selected by the pinned Zed source.
AccessKit Authors, MIT OR Apache-2.0; the C3 packet, identity and lifetime
adaptations here are original. Registry archives are pinned in `pin.json`.
Compiled dependency notices and exact source/archive provenance are retained in
[third_party/accessibility](../../third_party/accessibility/README.md).

The checked Renderer/Host can install an empty provider before any C3 Snapshot
or Store exists, or publish a fully validated copied C3 Snapshot directly.
Private ABI2 explicitly permits a null Snapshot only on provider creation.
Rust owns its projected tree and receives no Store/App pointer. One provider
binds one tree identity on first full publication; clear before publishing a different tree. Older
revisions reject, identical revisions are idempotent only with equal content.
Removed or reincarnated nodes receive fresh monotonic native IDs. Geometry is
the snapshot's authored device-pixel client geometry; the caller must publish
updated geometry after layout/DPI changes. There is no automatic Tree binding.

The explicit Adapter message hook supports existing visible windows, unlike
SubclassingAdapter's before-first-show precondition. GetObject response conversion
and queued event raising occur outside Adapter borrows and queue locks. Window
close/NCDESTROY retires the provider and revokes its wake target before removing
the generation property. Reentrant calls hold a temporary main-thread Rust
reference; private UIA handlers own only Rust copied data and a bounded queue.
These implementation details do not change C3's explicit ownership conventions.

This pinned provider does not require initializing a COM/OLE apartment on the
owning UI thread. Its own tests deliberately leave the provider thread
uninitialized (accesskit_windows/src/tests/mod.rs204–210,238–250); only their
separate UIA-client thread initializes COM. Its hello_world example uses the
Adapter/message pump directly, and PlatformNode advertises ServerSideProvider
without UseComThreading. The bridge therefore leaves any caller apartment
untouched. A future UIA-client/CoCreateInstance path would need its own scope;
this is not an assertion that all COM APIs work without initialization. SDK
meaning: https://learn.microsoft.com/windows/win32/api/uiautomationcore/ne-uiautomationcore-provideroptions

Actions are copied into a 128-entry FIFO on native/UIA threads. A locked private
target validates its window property then asynchronously posts an identity and
generation token; stale recipients ignore the message. The owning thread drains
a bounded prefix, then the application explicitly calls Store.dispatch. Old
revision/incarnation requests therefore reject against the current Store.
Unsupported/oversize payloads, overflow and failed posts are counted; no C3
callback is invoked on a foreign thread. All currently modeled strings, optional
numbers/indices/states, flags, relations, text units and selections are mapped.

The pinned Adapter's first activation callback may return None. AccessKit then
creates its own Window placeholder and retains it on repeated WM_GETOBJECT;
those repeated requests do not call activation again. Our callback posts one
demand serial even before a portable tree exists. The caller requests Store
collection, builds a complete Snapshot, then publishes it. AccessKit's
update_if_active replaces its placeholder with Tree::new(full_update); no
incremental or partially validated first tree is exposed. Before publication,
status has a valid generation and a zero tree/revision pair, and no portable
actions can be queued. First publication before activation also works.

`ProviderStatus.active` means Adapter/placeholder initialization, not AT-client presence.
The pinned Windows adapter has no detach callback. Activation changes a demand
serial and wakes the ordinary poll; clear/destruction explicitly retires demand.
Serials continue across window-owned provider replacements. Call Store's
request_active only for a newly observed demand serial, not every status poll.
Unexpected provider faults require clear/republication; no rollback is claimed
after an unexpected UIA/event-raising panic. Counters belong to that provider
generation and reset on replacement.

Headless evidence covers Consumer projection, queue/normalization, ABI/SDK facts,
fake native window hooks and checked C3 Renderer/Host ownership. It does not
instantiate UIA providers or qualify real assistive technologies.

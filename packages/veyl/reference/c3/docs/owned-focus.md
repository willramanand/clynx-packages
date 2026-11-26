# Explicit owned focus identity

`App.focus_handle()` creates an unbound `gpui::FocusHandle`. The App lazily owns
64 focus objects and 256 independent leases. Assignment aliases one lease;
`clone` creates another, `take` clears its source, and `release` retires that
lease. `downgrade` produces a checked `WeakFocusHandle`; `upgrade` succeeds only
while an independent owner or binding pin remains. Owners prevent App closure.
These operations retain runtime lifetime/thread checks in optimized builds.

`Element.track_focus(handle)` borrows a handle until frame admission clones a
staging pin. A successful commit publishes new bindings before releasing old
ones; abort releases staging only. A durable erased description holds its own
explicit snapshot pin. One handle can be tracked once in each same-App Tree;
duplicate bindings within one Tree and foreign-App bindings reject atomically.

Owned operations take an explicit Tree: `focus`, `is_focused`, `contains`,
`contains_focused`, `within_focused`, and `element`. `element` yields the existing
non-owning ElementFocusHandle view. `Tree.focused_handle_clone()` returns an
independent lease of the logical focus, when one exists.

Logical weak focus is independent of an ElementId. It can be set before mounting
and follows its owner across unmount/remount under different keys. A disabled,
clipped or currently absent binding has no active element focus outside a trap,
while the independently owned logical identity remains focused. Active traps
require an eligible in-scope binding, so such requests reject with FOCUS_TRAPPED.
Expired logical identities are reconciled before queries, input and publication;
focus boundaries cancel held activation and pending chords.

`FocusInfo` defaults to tab index zero and `tab_stop=false`, matching the pinned
owned-handle defaults. `set_tab_index` and `set_tab_stop` change the shared object
and invalidate the App. The last successfully painted frame stores index/stop
values; a later mutation takes effect on the next successful paint/commit.
Pointer/programmatic focus is independent of tab-stop eligibility. Legacy
focusable targets retain their default index zero and enabled tab stop.

`Element.tab_group(index=0)` adds a signed group component to descendant tab
paths, including the container's own explicitly tracked handle. `no_tab_group`
clears that marker. Paths compare lexicographically, then by actual paint
insertion order; equal group indices do not gain synthetic identities. A
non-stop focused container remains a positional anchor. Forward/reverse movement
wraps and preserves focus when no eligible stop exists. Groups do not implicitly
create FocusHandle owners or override an explicitly tracked handle's leaf index.
The separate committed/candidate banks live on the heap; aborted frames preserve
the old bank. Cached layout/pixel hits rebuild current tab metadata.

This bounded Tree has at most 64 nodes, depth16 and signed32-bit tab indices.
Its existing disabled/clipped eligibility and focus traps still filter keyboard
destinations. The one retained offscreen virtual focused row keeps its existing
keyboard metadata without visible hit/paint output. Deferred descendants use
admitted structural group ancestors and actual deferred paint insertion order;
this is not the upstream arbitrary dynamic `Window.with_tab_group` scope. A
handle can still bind only once in a given Tree, unlike upstream latest-duplicate
insertion lookup.

`FocusHandle.@dispatch_action(tree, action; entry, propagation)` immediately
visits the handle's last committed binding, independently of current focus,
focus-enabled state, tab-stop eligibility or traps. An unbound handle returns
false without a root fallback. A bound but unhandled action returns true without
visiting a handler. Capture runs root-to-origin; bubble runs origin-to-root and
stops by default. Call `propagation.propagate()` to continue or `stop()` to stop.
Existing disabled-node action listener filtering remains in force. The scoped
visitor temporarily clones the owner and guards Tree replacement/close and
same-Tree dispatch reentry. Callback faults propagate after scope cleanup; already
performed callback effects are not rolled back. Changing the Tree layout during
a visitor invalidates continued route inspection under the existing route checks.

`Context.@dispatch_action_from` and `AnyWindowHandle.@dispatch_action_from` supply
the current checked Window context around the same immediate visitor. Use that
context for requested Window removal; retirement happens after route and context
cleanup, including on callback faults. These are explicit C3 scoped adapters,
not upstream `Window.dispatch_action`, which captures focus and defers a request
with a root fallback. Global action listeners and that deferred request remain
outside this facade.

Typed nonretaining `gpui::focus_observation` subscriptions provide `on_focus`,
`on_blur`, `on_focus_in`, `on_focus_out` and `on_focus_lost`. Registration activates
with the App effect boundary. Checked weak target/capture scopes and explicit
adopt/clone-owned operations preserve callback payload ownership. Delivery follows
a successful visual and semantic frame swap. Exact-leaf and subtree paths are
gated by Window activation, while lost detects raw focus disappearance; blurred
identities are weak. Lost-only restoration chooses a surviving registered ancestor
and schedules the next frame. Trap repair and callback changes are pending focus;
immutable current observer/semantic snapshots describe the painted candidate.
Postcommit callback faults keep that committed frame and clean delivery scopes.

Selected contracts follow GPUI `window.rs`, `tab_stop.rs` and `elements/div.rs`,
Zed Industries (Apache-2.0), commit
`f0d896f2c18a543335eb155f729d36b624695591`. The bounded FocusHandle/scope/trap criterion is implemented; full Window/global
action APIs and broad native-focus/accessibility qualification remain open. No implicit retention,
Arc, compiler-enforced moves or memory-safety claim is implied.

T206 makes containment reflexive for a checked live handle even before mounting. A logically focused unmounted handle contains itself and is within itself; different identities still use committed ancestry. WeakFocusHandle.id/equals compare checked copied identity without upgrading or acquiring a lease, including retired generations while the address-stable App/registry headers live. Closed/moved/wrong-thread parents reject before registry access; different live Apps compare false. Copied identity grants no resource access.

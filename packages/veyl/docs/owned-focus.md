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
and invalidate the App. Tab traversal uses stable signed index order and skips
non-stops; pointer/programmatic focus is independent of tab-stop eligibility.
Legacy targets retain their existing traversal defaults. Nested trap tokens and
saved weak logical focus retain the committed-frame rollback rules.

Tab-group path ordering, typed focus listeners, native OS focus and accessibility
remain separate work. No implicit retention, Arc, compiler-enforced moves or
memory-safety claim is implied.

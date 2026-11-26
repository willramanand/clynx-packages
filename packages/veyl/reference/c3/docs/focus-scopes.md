# Committed focus scopes and traps

`Element.focus_scope()` marks a committed subtree as a possible trap root.
Actionless `.focusable()` nodes now enter the ordinary ordered focus/hit lists.
They can receive focus without inventing an activation action. Scope markers alone
do not create focus targets. Enter/Space activation remains action-gated.

`Tree.focus_handle(id)` returns a checked, non-owning ElementFocusHandle view.
It supplies `focus`, `is_focused`, `contains`, `contains_focused` and
`within_focused`. Views validate the tree, current element identity, committed
layout and owner thread. They retain nothing and expire on removal, namespace
replacement or tree closure. [Owned FocusHandle and WeakFocusHandle](owned-focus.md)
provide separate logical identities and explicit leases.

`push_focus_trap(scope)` returns a tree-scoped LIFO token. Nested traps must be
strict descendants. Push saves current focus and selects the first eligible
descendant when necessary; an empty trap keeps no focus and consumes Tab.
Tab/Shift+Tab wrap inside the active trap. Programmatic focus outside returns
FOCUS_TRAPPED unchanged. Outside pointer actions remain separate while trapped
focus is preserved. Pointer focus always follows the actual topmost ordered hit.

`pop_focus_trap(token)` requires the newest live token. It restores eligible saved
focus, or repairs it within the enclosing trap. Successful frame commit prunes
removed/disabled/clipped scopes and repairs focus. Failed frames publish no focus/
trap changes. Trap boundaries cancel held activation and pending chords even when
the focused element does not change.

See [T138 evidence](validation-history.md#validation-t138). Tab-group ordering, listeners and
accessibility integration keep INPUT-08 partial.

# Pending shortcut inspection

`input::bindings::Resolver.pending_input(now, output)` copies the currently
buffered logical keystrokes and their received text preview into caller-owned
`PendingInputSnapshot` storage. `ui::elements::Tree.pending_input` and
`ui::windows::{AnyWindowHandle,Context}.pending_input` expose the same value.
`ui::windows::PendingInputSnapshot` aliases the shared input value.

The bounded value contains at most four keystrokes, the configured timeout,
remaining milliseconds, and explicit timeout/paused flags. Empty state has count
and timeout fields zero. A pending sequence without a timeout has remaining time
`uint::max`. A due sequence has remaining time zero and stays pending until the
normal expiry/dispatch operation runs. Reading does not resolve or replay it.

The caller supplies monotonic milliseconds from the same time base as dispatch
and the App clock. Tree inspection reconciles a released pause owner from its
recorded disposal time, preserving the remaining interval. The owner watch and
resolver change only after snapshot construction succeeds.

Names come from actual received keys and the captured keyboard layout, rather
than the matched binding's display label or a later replacement keymap. Missing
layout evidence for a layout-sensitive physical key returns
`input::keyboard::UNAVAILABLE`. Output remains unchanged on faults. Copies have
no borrowed text or layout handles and need no release operation. Use explicitly
allocated storage where convenient; internal resolver staging uses the heap.

Inspection uses the existing checked Tree/Window lifetime and frame guards. It
does not establish a subscription or report key handling. T211 still requires
reserved pending-change delivery, App-global resolved-key observation, and the
scoped consumer that drives real binding/action/raw/editor routing.

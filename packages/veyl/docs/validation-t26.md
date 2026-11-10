# T26 committed action routing

Windows host, 2026-11-09. Elements now declare bounded value action listeners for
capture/bubble phases. Listener records publish with keyed identities, hit data
and painted output at frame commit. `action_route` captures the focused or explicit
origin, then `next_action` delivers root-to-origin capture followed by
origin-to-root bubble. Capture continues by default; bubble requires explicit
`propagate`. `stop` cannot be reversed by `propagate`.

Routes carry the tree, committed epoch and live origin/handler generations.
Committed rebuilds reject old routes even if keys survive; aborted frames leave
routes/listeners valid. A focus change alone does not redirect an in-flight route;
a newly created route uses the new origin. Every step checks the tree/thread,
phase/epoch, bounds, ancestry and registered action before returning copied values.
The application handles delivery through its own typed state/context operations;
the router retains no raw callback state. Route copies have independent cursors
and do not enforce exactly-once invocation. Earlier application writes remain if
a later step fails. Disabled listener nodes are skipped; this does not introduce
an inherited subtree-disable policy.

Focused checks cover six-phase ancestor order, default and explicit propagation,
root/programmatic dispatch, unhandled/zero actions, focus snapshot behavior,
reordering, aborted/failed listener publication, committed stale routes, disabled
nodes, forged sibling/count/cursor values, active-frame rejection, duplicate and
over-capacity listeners, foreign/closed trees, retired generations and the full
16-level/32-delivery path.

`tools/check.ps1` passed safe/unchecked focused checks, generators/architecture,
native input and three presented GPU frames with zero reported GPU errors.
Portable safe/unchecked checks passed without native linkage. Final executables
were rebuilt safe. Live demo review observed click increment, Enter increment,
keyed button swapping and increment at the moved button, with retained activation
counts and observer updates. The review window was closed afterward.

This adapts capture/bubble/default-stop semantics from pinned GPUI `window.rs`
without copying Rust source. Global callback erasure, typed action payloads,
contextual key bindings/chords and full upstream dispatch compatibility remain
follow-up work. See [port references](port-map.md#t26-action-reference).

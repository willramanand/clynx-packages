# Portable UI test context

This checks-only module adapts the pinned GPUI `TestAppContext` and its CPU
`VisualTestContext` (`app/test_context.rs`, Zed Industries, Apache-2.0). It
does not implement the separate real macOS `VisualTestAppContext`, create a
native window, inject OS input, access the clipboard, or capture screenshots.

`testing::Context` exclusively owns a heap App and retained Window/View
registries. Initialize it at its final address and close explicitly; its
dispose marker prevents accidental generic copied ownership. Assignment does
not clone or retain it. `Visual` is a checked non-retaining window identity;
Context storage must outlive it. Typed models/stores remain caller-owned.
Use `testing::view::open_clone{Model}` to explicitly clone a typed View into a
retained test window, or `Context.open(AnyView*)` to consume an erased owner.
Clean up in this order: clear_windows, release external View/Entity owners,
close their Stores, then Context.close. Close preflights external owners and
App state before retiring its two registries or clock slot.

Eight independent contexts can coexist on the owning thread. Each App receives
one reserved fixed clock thunk at init; advancing a context changes only its
slot. No App.clock swapping or ambient current-context selector is used.
Stepping rejects an externally replaced clock with CLOCK_REPLACED; scoped App
access remains available to restore the caller's saved clock and clean up.
`advance_to`/`advance_ms` admit monotonic bounded integer time and process due
foreground work. They do not advance real background-thread timers. Arbitrary
callback/model effects and an already advanced clock are not rolled back on a
later fault; scope/busy admission recovers.

`run_until_parked(max_passes)` repeatedly flushes the real App and draws dirty
retained windows until immediate main-thread work parks. Future timers remain
pending. A self-invalidating view returns STEP_LIMIT instead of hanging.
This does not promise deterministic OS worker scheduling or background
quiescence. Use bounded `wait_background` explicitly, then inspect the typed
Task/result. `present` is an explicit CPU presentation boundary: it draws
successfully first, then delivers ready frame callbacks once. It is not a GPU
or compositor presentation. It leaves callback invalidation for the next step.

`Visual.dispatch` feeds copied logical-coordinate Events through the actual
Tree. `testing::view::dispatch` additionally enters a checked typed root/model
and window scope and calls an application-specific handler with its Tree.
This lets existing editor Controller/history/composition code handle input;
the harness does not invent a second editor. `simulate`, `click`, and
`type_text` additionally park ready work. UTF8 text is admitted before any
prefix event; the current single-line text path uses scalar TEXT events.
Clipboard services are never installed implicitly.

Inspection copies committed element geometry immediately after each successful
harness render, keyed by WindowId and committed epoch. Failed rendering keeps
the previous copy and actual Scene. An uncaptured external render produces
STALE_INSPECTION; explicitly refresh/render through the harness to recapture.
Hit/focus/caret/text/Scene reads borrow the actual checked Window/Tree scope.
Geometry/input are logical units; Scene quads/masks use the renderer's existing
device units. Caller-provided output capacity is checked before copying.
Assertions return ASSERTION_FAILED and preserve a copied Failure with message,
expected/actual values, full focus identities, bounds, and UTF8 text prefixes.
No inspection pointer is exposed as a retained owner, and no memory-safety or
thread-sharing guarantee is implied by these C3 conventions.

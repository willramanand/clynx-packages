# Initial window placement

`platform::windowing::Options.initial_state` selects `OpenState.WINDOWED`,
`MAXIMIZED` or `FULLSCREEN`. The default remains windowed. `WindowBounds` pairs
that state with the normal restore rectangle; `window_bounds(state, restore)`
and `Options.with_window_bounds(value)` validate and copy it. Supplying bounds
also sets explicit positioning. `WindowBounds.get_bounds()` returns the restore
rectangle for every state.

Shown creation applies the requested state before returning its final client
snapshot. Hidden creation keeps normal geometry and applies the pending state
once on first `SHOW` or `ACTIVATE`. Before that first show, maximize, fullscreen
and restore commands update the pending choice. Minimize uses ordinary native
minimization and cancels pending startup placement. Later commands retain the
existing explicit C3 control behavior.

Fullscreen preserves the original client restore position and size. A failed
deferred transition remains available for retry. Native updates are not an OS
transaction; existing recovery attempts restore style/placement on failure.
Client extent is sampled after showing even if no size message arrives. Native
maximize and activation still follow Windows show/foreground policy.

`State.window_bounds()` and the Window/renderer/Host `window_bounds` query report
actual current state with restore geometry. A hidden fullscreen request therefore
still queries as windowed until it is shown. Requested and actual state are
separate. C3 bounds retain the explicit caller client/screen coordinate policy;
this does not silently convert GPUI logical bounds or change DPI awareness.

The private option bits and ABI facts stay behind the platform boundary.
Other OS adapters, automatic App/display centering, visible startup/snap and
live monitor/DPI qualification remain open. References are pinned GPUI
`WindowBounds`, `WindowOptions::window_bounds` and Windows initial placement at
`f0d896f2c18a543335eb155f729d36b624695591` (Zed Industries, Apache-2.0).

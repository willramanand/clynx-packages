# Window property observations

These services adapt pinned GPUI `app/context.rs`, `window.rs`, `platform.rs`
and `gpui_windows/{window,events,display}.rs` at Zed commit
`f0d896f2c18a543335eb155f729d36b624695591` (Apache-2.0).

`AnyWindowHandle` and scoped `Context` provide `window_properties`,
`window_visibility`, `window_appearance` and `window_display`. The returned
descriptors contain copied values. Native-bound getters explicitly read current
source values, without registering interest, queuing callbacks or replacing
observer history. Detached portable Windows expose unknown flags until supplied
through `visibility_changed`, `appearance_changed`, `display_changed` or the
payload-free `button_layout_changed` notifier. A specific unknown property gives
`PROPERTY_UNAVAILABLE`.

`gpui::window_property_observation<Target,Payload>` provides `adopt_*`, `clone_*`
and nonowning `observe_*` registration for all four categories. Registration is
immediately active; the first source subscription samples a baseline without an
initial callback. Captures use checked weak typed updates and expiring
`lifecycle_values::View` payload scopes. Explicit subscription cancel/take/detach
and capture adoption/cloning retain their existing ownership rules. Assignment
does not retain. Parent headers must remain at their documented addresses.

Validated retained values publish before notices. Copied notices run in order
at `App.flush`, an explicit C3 timing adaptation. Registration cutoffs exclude
later registrations. Pending visibility updates coalesce to the final state;
returning to the original baseline removes that notice. Coalescing preserves its
original serial/cutoff. Appearance/display duplicates do not notify. Button
layout explicitly notifies each call. A callback's immutable `change.state` may
be older than a fresh current getter; querying does not erase the older notice.
Callback faults preserve committed state, continue eligible callbacks and clean
up the whole packet batch. Self cancellation/retirement expires delivery scopes;
retirement drops queued property packets and skips remaining fixed-window
listeners. Payload storage is heap-backed; ordinary Records gain one pointer.

Host polling/drawing automatically refreshes only categories with live
observers. Unsubscribing stops those additional reads. Existing DPI queries feed
native samples; held raw batches have a separate sample so queries or retries
cannot replace their geometry/visibility/display identity or consume a key ticket
twice. `Host.refresh_window_properties` explicitly publishes a fresh complete
sample and may queue notices. Appearance-only interest does not create an App
preference consumer or change MANUAL native frame/motion policy.

Windows visibility is exactly `visible && !minimized`; this does not detect
occlusion or display sleep. Appearance reports LIGHT/DARK from the existing
readonly preference classifier; vibrant source enum values remain available to
portable explicit transports. Display descriptors include copied monitor bounds,
work area, device name, preferred resource scale and optional current-mode
refresh interval. Screen rectangles retain their capture's DPI-awareness units;
they are not automatically logical Tree bounds. Optional refresh uses the pinned
`EnumDisplaySettingsW(ENUM_CURRENT_SETTINGS)` policy: failed query and0/1Hz are
unknown; other rates use the binary `Duration::from_secs_f64(1.0/hz)` rounding,
including a possible known zero interval at extreme SDK rates. With variable
refresh, the reported current-mode rate is the maximum, not measured pacing.

Pinned Windows has no button-layout notification override; no native signal is
invented here. Pending-input and App-global resolved-keystroke observation require
their own real routing completion seam and are outside this slice. These focused
headless checks make no broad platform, IME, accessibility or performance
qualification claim, and no memory-safety, implicit destructor or Arc claim.

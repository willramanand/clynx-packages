# Retained framework services

These GPUI core adapters use explicit C3 ownership. Assignment aliases checked
handles; it does not retain them. Keep App, Store and Registry headers alive
until their handles and callbacks have been released. Raw native interfaces
remain private. GPUI Kit is outside this batch.

## Cached views

`ui::views::CacheRegistry` owns bounded opt-in `CachedView` entries. Initialize
at its final address and close explicitly. Clone, take and release are explicit.
A cached mount keeps its source View, copied descriptions and painted pixels.
Matching Tree/path, bounds, density, style and recorded entity/global reads can
reuse layout and paint. The frame still publishes current hit/focus/caret data.
Only successful frame commit replaces an existing cache candidate.

Custom callbacks must be pure except drawing and owned phase state. External
mutable data requires notification or `CacheOptions.volatile_view`. Unsupported
list content, external wrapper scopes and opaque callback state fall back to an
ordinary render with a copied `CacheSkip` reason. Current bounds are64nodes,
512quads and1MiB copied pixel patches per entry. This is not complete upstream
Window arena/cache parity or a measured performance result.

## Observation and lifecycle

Entity/event/global subscriptions activate through ordered internal effects.
Creation and release subscriptions keep immediate registration semantics.
Internal activation does not add to `App.flush` callback counts. Cancellation
and slot reuse cannot reactivate an old subscription.

Typed Window observers use weak targets and scoped capture views. Entity/event
routes resolve the target's current Window; globals capture a fixed checked
visual origin. A temporarily busy or unavailable route skips delivery without
silently cancelling the registration. No callback retains a raw Window pointer.

Release observers reserve a dying-state box and effect capacity before taking
a capture. Final entity retirement transfers the actual state into that box;
queued listeners read it before exactly-once disposal. Bounds/activation notices
are copied and delivered after the mutation scope. New subscriptions do not
receive earlier queued notices. Host retries a consumed batch after notice
capacity failure before polling native input again.

## Windows accessibility and chrome

Renderer and Host expose explicit install/publish/clear/status/drain services
for the pinned AccessKit Windows bridge. Rust owns copied semantic trees and a
bounded128-entry request queue; foreign UIA threads never call C3 App code.
Installing before the first Snapshot supports AccessKit's placeholder demand.
The application collects and publishes a complete tree, then dispatches drained
actions against the current checked semantic Store. Publication does not bind
a Tree automatically. Status active means provider initialization, not proven
assistive-technology attachment. Native service availability, installed status
and live qualification are separate facts. See
[bridge ownership and demand details](../native/accessibility/README.md).

`Options.ChromeMode.CLIENT` opts into copied client caption regions; SYSTEM
remains the default. Caller Win32 coordinates and explicit scale helpers govern
hit testing. Size/DPI/fullscreen changes invalidate old region geometry. Identical
current layouts preserve pressed/hover state and do not request idle presents.
Frame appearance reports requested values and individual DWM acceptance; it does
not assert the compositor visibly applied every attribute. Actual screen-reader,
Snap Layout and DWM visual qualification remain pending.

## Paths, layout and testing

`Scene.path_aa` adds opt-in retained antialiased mesh-union masks; existing binary
`Scene.path` is preserved. Exact density and fractional origin phase enter cache
keys. Atlas placements are reset-aware and copied scenes survive Path release.
Actual offscreen GPU evidence covers rectangles, holes, cubic curves and dashed
arcs at1x,1.5x and2x; this is not universal GPU/path qualification.

Copied grid values support explicit/implicit tracks, bounded repeat expansion,
flow and placement. Rich private layout ABI2 checks version before pointers.
Richer minmax/fit/fraction tracks are explicit Taffy C3 extensions. Named lines,
subgrid, auto-fit and complete CSS/writing-direction semantics are outside this
adapter's current scope.

`gpui::testing::Context` provides isolated CPU UI stepping, bounded independent
foreground clocks, typed input routing and copied committed inspection. Its
module is checks-only and is not linked into production membership. Background
workers remain real; no native window, clipboard or GPU is implied. See
[test context contract](../src/testing/README.md).

T208 adds typed Window visibility/appearance/display/button-layout properties, with live-subscriber-only demand and readonly explicit queries. T209 replays cached deferred pieces in fresh overlay queues. T210 adds typed SPI-aware Windows wheel metadata and an explicit source-default event factory; legacy authored raw turns remain supported. See validation-properties-deferred-wheel.md for scoped evidence and remaining gaps.

# Lists, committed accessibility and external file drops

T191, T193 and T194 pass all four complete native/portable O1 runtime modes,
with compiler safety enabled and disabled, from the930-input
`list-semantics-drops-20261112a` wave. Manifest SHA256:
`9a1014b66c4f2f311ab91b0dcaff6e9a870920d35a528870bf2f4de47c6ddfde`.
Membership includes461production C3 files,239native test files and615portable
inputs. All91compiler-rejection fixtures and67tooling tests pass.

T191 distinguishes proportional remeasurement from absolute-item intent and
adds explicit per-viewport follow-tail/pause/resume and top/bottom alignment.
Bottom alignment retains row order. An optional weak focused-row binding
materializes one extra clipped row after visible rows; real keyboard/editor
focus survives scrolling without adding offscreen hits or painted quads.
Tests exercise appends, growing/unknown/provisional/zero-height rows, pause and
user scrolling,25%anchor preservation, zero/restored viewport, exact sampled
budgets, splice/reset/source expiry and failed-render rollback. Existing list,
measurement/discovery/readiness/pending/scroll tests also pass. Callbacks,
scrollbar drag freezing, full list facade and performance qualification remain.

T193 adds explicit role/label/property descriptions, committed semantic tree
projection, weak typed actions and real editor value/selection/history routing.
The ordinary Element grows by64bytes; rich optional tables remain in a borrowed
caller specification and are deep-copied at frame/dynamic admission. Handler
pins and UTF8 data survive source mutation with explicit checked cleanup.
Generic containers remain unexposed unless source semantics require exposure;
button roles are explicit. Full logical bounds are scaled once into device
bounds. Stable keyed identities/reincarnations reject old requests.

Semantic validation prepares before the visual swap; failures retain both old
Scene and Snapshot. Focus uses the eligible painted/registered candidate,
including the retained offscreen row. Trap repair remains pending for the next
frame: current removed target reports ROOT, next frame reports the repaired
owner. The public pending focus can therefore differ from that immutable painted
snapshot without silently changing existing trap timing.

Custom actions precede source Click/Focus/Blur fallback. Click uses the actual
listener/default-token input route. Editor actions execute real Buffer/History
operations and actual Unicode text-run/selection projection. Host installation
can precede any Snapshot; a new demand serial requests one fresh retained render
and full publication. Repeated demand settles. Provider publication faults hold
raw input/tickets without repolling or rebuilding. Title changes synchronize the
root label; successful explicit clear immediately revokes automatic delivery.
The native fixture projects a real retained Snapshot through C3 encoding and
actual Rust ABI guards. No real HWND/UIA client is created in this batch.

T194 adds opt-in inbound external files/directories with copied ordered
entered/pending/submit/exit events. Default is disabled. Paths use a32-span,
64KiB Batch sidecar, at most4096UTF8 bytes per path; malformed/overbound input
rejects atomically without truncation. Held batches keep payload/session/tickets
across retry, and geometry is normalized once. Scoped can-drop/path reads expire;
source topmost/clipped/bubbling acceptance reuses the checked listener bank.
There are no automatic filesystem actions, outbound/internal arbitrary drags or
drag-image claims.

Seven strict SDK/fake executables cover the new COM helper/actual window
adapter, modal helper/adapter, controls, chrome and pointer behavior. OLE setup
is scoped to an explicitly enabled owning-thread target and respects apartment
mismatch. Method pins/busy checks and authority reacquisition protect reentry
from Query/GetData/medium cleanup. Owned OLE initialization remains held until
in-flight COM cleanup finishes. Red regressions expose missing method pin
(SDK34), missing post-release authority check(SDK6) and premature uninitialize
(SDK44); corrected final probes pass. Detached late COM references cannot enqueue
to a retired target. Revoke failure returns DROP_FAILED and copied
REVOKE_FAILED while local delivery is disabled; no OS rollback is claimed.

Native C3 tests also execute full128-event enlarged packets, all payload bounds,
144DPI normalization, no-listener Trees and actual Host replay. Focused final
native/portable binaries retain the normal1MiB stack. Source/capture lifetimes
remain explicit C3 conventions; assignment does not retain and there is no Arc,
implicit destructor/move enforcement, memory-safety or OS-sandbox claim.

Full native provider/AT, live drag/input/display/IME, broader performance/release
and other-platform qualification remain separate. No unchanged fixed milestone
is awarded for a partial facade: progress stays57%overall/63%Windows, Kit
excluded; global API/hours coverage remains unset.

Contracts: [committed accessibility](../src/ui/accessibility/README.md),
[generic listeners](../src/input/listeners/README.md).

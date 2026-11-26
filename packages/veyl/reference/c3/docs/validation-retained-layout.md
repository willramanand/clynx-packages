# Retained native layout

T274 keeps a private Taffy tree in each checked layout Engine. The existing
Element Tree owns that engine across Frames. Public clear still retires LayoutId
epochs; the next compute reconciles copied descriptors with retained native
storage. Raw nodes and callback pointers do not enter the public C3 API.

Unchanged topology and styles reuse native nodes without style/child writes.
Changed topology detaches old relations before reparenting, reuses existing
positions, creates additional nodes and removes excess ones. Style changes dirty
the affected Taffy nodes. Intrinsic-size and device scale/snap changes invalidate
measurement caches. Measured leaves are conservatively dirtied every invocation
because their callbacks may depend on external state. Callback/context pointers
are borrowed for that invocation only.

The native bridge stages output and resets cached solve state on errors or
panics. C3 also resets it if later coordinate admission fails. Previously
published geometry remains unchanged. Final explicit Engine-owner retirement
closes the native tree; assignment does not retain an owner. Existing thread,
lease, epoch and busy checks remain active in optimized builds.

Focused checks cover static cache reuse, intrinsic/DPI invalidation, clear/new
epochs, changing callback state, callback failure/recovery, explicit clones and
real repeated Element Frames. Native tests compare retained output with a fresh
tree through 150 flex/grid topology/style/intrinsic changes, plus node reuse,
growth/removal, private version-first admission and failure-output atomicity.
The stateless v2/v3 kernel remains available as an oracle.

Full optimized checked Windows and unchecked portable suites pass. Six native
unit tests pass in release mode against captured sources. The optimized checked
production app passes 100 headless frames and the hidden two-window lifecycle
check, with the normal 1 MiB stack. [Machine evidence](retained-layout-results.json)
records the frozen 1,269-input snapshot and completed verification gates.
Descriptor packing/validation and
temporary C3 scratch allocation still run each compute in this snapshot. Its
topology changes rewire the selected graph, and one last-solved graph is retained
per Engine.
This is not a component-template patch runtime or complete layout-facade parity.
No frame-time, memory-budget, visible DPI, IME, accessibility or other-platform
qualification is implied. Planning estimates remain 62% overall and 69% Windows.

The later sparse-topology follow-up changes only affected ordered child lists,
detaching changed old parents before reparenting and preserving unchanged nodes.
Eight native release tests pass, including the existing 150 fresh-tree
comparisons and new sparse-operation/identity plus failure/recovery checks.
The new regression fails against the original implementation (9 writes versus
3 expected). A synthetic 1,025-node / 1,000-reparent probe measures 130,000 versus
4,000 child writes and median 661.0475 versus 317.3485 ms across five alternating
process samples per case; measurement callbacks remain 30,060 in both cases.
This is native synthetic evidence, not production frame-time qualification.
Sources and reports are in `.local/retained-layout-topology-draft/summary.json`
and `probe-results.json`. Combined frozen verification of this follow-up and
separate C3 staging changes is pending.

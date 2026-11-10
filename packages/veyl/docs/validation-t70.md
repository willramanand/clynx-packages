# T70: owned scroll handles and queued reveal

Executed headlessly on Windows x64, 2026-11-10. Applications can create a scroll
handle before layout, track a container, queue offsets/item reveals and retain
state across bindings. Nested keyed reveal processes inner containers before
outer ones. Requests and geometry publish together on successful frame commit.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with test platform
adapters, without project window, DirectWrite or wgpu backends. They do not
establish native macOS/Linux support. `tools/check.ps1 -Headless` passes generated-
source/data/ABI checks, five tooling tests, private fake native-adapter checks,
optimized checked/unchecked C3 suites and 32 intended compile-time rejections.
The new scroll_resource_copy fixture rejects copying the owned adapter payload
through generic lease read. Final native application/check binaries are rebuilt
with compiler checks enabled.

`tests/unit/scroll_handles.c3` executes:

- Prebind item requests, explicit owner clone/take/release, checked weak upgrade,
  assignment alias retirement and independent tree binding pins. App/registry
  close prechecks ownership. Tree close releases the final pin; external owners
  can retain copied state after unbinding.
- Set-offset/top/bottom requests, disabled-axis clamps and signed reversed
  ranges. Pending requests do not change committed offsets/geometry before a
  successful frame. Abort and a fault after prepaint preserve the request and
  prior snapshot while releasing staging reservations/pins.
- Index requests intentionally follow current declaration order and remain
  pending if the index is not yet present. Keyed requests follow identity through
  reorder; omission reports STALE_ELEMENT and consumes that request at commit.
  A later generation cannot inherit stale reveal authority.
- Nearest/start/center/end alignment on both axes. Oversized nearest targets
  align physical start and remain stable on repeated requests, matching the
  reviewed pinned GPUI policy.
- Nested keyed reveal queues all tracked ancestors. Inner candidate offsets
  settle before outer target projection, revealing the same descendant through
  independent x/y viewports. Exhausted ancestor revision rejects before any
  selected handle is queued. Outside-subtree targets reject.
- Rebinding retains handle-owned offset, clamped to the new container's range.
  This regression failed before seeding a new binding from retained handle state.
  Detaching after wheel input retains the latest logical offset but rejects stale
  geometry until republished.
- Active frame reservations reject request mutation, including a frame whose
  candidate omits the previously bound tracker. The latter regression failed
  before checking bound-tree active state as well as capture reservations.
  Duplicate trackers, foreign apps, foreign wrapper/token pairing, moved
  registries, wrong thread, invalid offset/alignment, object/lease capacity and
  stale weak reuse reject without publishing a new binding/request. Combined
  tracker/image admission preserves image capacity when tracker capture fails;
  an image failure releases an already reserved scroll capture.
- Aborted queued scrolling preserves held activation on committed geometry;
  committed scrolling cancels it even when keyed focus stays visible. Ordinary
  wheel offsets remain queryable while geometry methods reject stale layout.

`tests/platform/windows/text_field.c3` uses actual DirectWrite CPU shaping to
verify queued handle offsets move the focused caret and copied IME target
together. An aborted request preserves the old caret and pending offset. These
checks invoke no native input/IME mutation or window creation.

Existing scroll/layout/input, image/resource and task suites continue to run.
No live window/input/GPU review, real wheel/gesture/touch, accessibility, real IME,
broad stress/performance or other-platform qualification is claimed.

## Ownership, requests and publication

ScrollRegistry attaches to an App and owns an address-stable lease registry:
64 handle objects, 256 leases. Each handle's private state is heap allocated.
Handle assignment aliases a lease; clone creates a separate owner; take clears
its source; release and checked weak upgrade are explicit. Registry/app storage
must outlive handles and be closed explicitly. Runtime app/thread/identity checks
remain ordinary branches. These conventions supply no implicit destructor,
compiler-enforced move, Arc, memory-safety or general thread-safety guarantee.

track_scroll captures an independent frame pin. A resource reserves one active
candidate, and one committed tree binding owns a separate pin. Successful commit
transfers the candidate pin into the new binding; omission/tree close releases
old pins. Request mutation is blocked during relevant active frames, while
ownership clone/release and copied committed-state reads remain available.

One latest queued request is retained per handle. Prepaint first seeds new
bindings from handle-owned position and clamps ranges, then applies requests
from inner to outer containers using fresh layout and candidate offsets. Index
requests address direct declaration children; keyed requests may address deeper
descendants. Tree.reveal queues each tracked ancestor atomically. Only commit
updates snapshots and consumes applicable requests; failures/abort retain them.
Missing indices wait for later content; stale keys report an error rather than
waiting to redirect to a new generation.

Logical offset/range metadata is separate from world geometry. info/offset reflect
current keyed positions, including wheel movement before rebuild. bounds and
child_bounds return copied committed geometry and reject stale layout. Detached
stale geometry remains unavailable until another successful binding publishes
it. No raw pointers into handle payloads are exported by these public methods.
Requests clamp to supported ranges and do not promise visibility through
unscrollable clips or undersized viewports. Logical/visible item-index helpers,
virtualized lists, scrollbars, gesture policy and full upstream facade parity
remain open.

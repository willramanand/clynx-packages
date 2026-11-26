# Project architecture

The port is organized around ownership and responsibility. Common modules do not
import an OS ABI. Windows is the only implemented application target; macOS and
Linux have defined extension points and explicit unsupported-target diagnostics.

```text
config/targets.json         target/source/toolchain selection
native/layout/             pinned private Rust/Taffy kernel and package identity
experiments/taffy-bridge/   retained test frontends, excluded from production
src/
  core/                     leases, app state, entities, globals/services, events/effects
  runtime/                  desktop app/renderer polling integration
  assets/                   typed immutable RGBA resources and copied frame atlas
  input/                    portable normalized input values
  ui/
    scene.c3                clipped scene construction
    layout/                 checked engines/IDs, styles, measurement/device rules
    custom/                 typed adopted custom subtree/phase-state callbacks
    dynamic/                prepared heterogeneous elements and checked payload scopes
    component/              consumed stateless subtree builders
    view/                   typed and erased view rendering, separate strong/weak controls
    window/                 retained window/root identity, typed scopes and redraw dependencies
    path/                   copied path builder, immutable checked mesh owners and scene painting
    elements/               tree/lifecycle, layout, pointer, focus, scrolling
    list/                   owned variable-height cache/index and private frame capture
  kit/                      reusable control descriptions and copied theme values
  text/                     Unicode validation, frame atlas, backend contract
  layout/taffy/             target-selected private C3 packet/ABI adapter
  render/
    primitives.c3           C3 quad values and scene validation
    wgpu/                   renderer, shader, private generated wgpu ABI
  platform/
    contracts.c3            OS/capability values and runtime contract
    window.c3               private opaque window contract
    wake.c3                 private manual-reset worker completion signal
    windows/                runtime, window, surface and text adapters
      dwrite.c3             private DirectWrite ABI/COM implementation
      generated/            pinned SDK method slots
      native/               Win32 C window/input/completion-signal adapter
    macos/                  adapter implementation notes, no support claim
    linux/                  adapter implementation notes, no support claim
examples/counter/           application entrypoint and demo state
tests/
  unit/                     shared ownership/entity/element/layout/input checks
  platform/windows/         Windows normalization and DirectWrite checks
  abi/                      independent wgpu/Windows SDK verification
  compile_fail/             intended ownership/typed-handle diagnostics
  support/                  deterministic test-only runtime/text adapter
  tools/                    binding-generator and architecture regressions
tools/
  build.ps1                 stable build entrypoint
  build-project.ps1         target selection and C3 compilation
  build/windows.ps1         Windows toolchain/native compilation/link settings
  bindings/                 source-pinned binding generators/capabilities
  lib/                      source selection and Python discovery
```

## Dependency direction

T84/T85 prove the pinned Taffy dependency and typed measurement route; T86/T87
provide the checked engine and layout/device-pixel conversion. T88 makes that
engine the default for element frames. An address-stable Tree State owns its
App-bound layout registry and explicit engine lease, releasing both during close.
Failed initialization unwinds admission before publishing Tree state.

`src/ui/elements/taffy_layout.c3` copies descriptors into checked layout requests.
Text/image sizes are prepared in staging before the scoped measurement callback;
no native measurement pointer escapes. Mixed own text/image and child flow use
private overlaid grid/flex nodes. Absolute children retain the outer containing
block. Lists are leaf viewports in the parent solve; their logical model supplies
scroll extent and rebased row allocations, and each materialized row/decorative
subtree is solved through the same engine. Natural-width samples use max-content
space, preserving the explicit zero-percent policy. Solved rectangles enter the
existing prepaint/paint/commit pipeline; they do not publish scene/input state.

The private adapter at `src/layout/taffy` translates packets for `native/layout`;
ABI pointers/NodeIds never become public handles. Native trees are call-owned.
Windows and portable CPU checks both link this kernel. The former fake portable
layout provider and custom flex/wrap solver are removed. Portable checks still
select fake window/text services and do not link the project graphics backend.
`tools/bootstrap-layout.ps1` performs explicit locked local setup. Normal builds,
including portable checks, build offline and copy the DLL beside the executable.
The experimental frontends stay excluded from production and use the same kernel
through `tools/check-taffy.ps1`.

Common `ui::layout` stores authored styles logically, resolves rem/pixel metrics,
delivers logical known/available constraints and ceils measured sizes in device
space. Raw origins accumulate before absolute-edge snapping. The frame bridge
currently uses default 1x options; the standalone engine also has executed
fractional-scale checks. Real window DPI/text raster/GPU qualification remains.
See [layout styles](layout-style.md), [T88 validation](validation-history.md#validation-t88) and the
[contract audit](api-audit.md). No macOS/Linux application support is inferred.

T89 adds `src/ui/custom/lifecycle.c3` for typed payload/layout/prepaint-state
admission and private erased callbacks in `src/ui/elements/custom.c3`. Element
nodes own their admitted payload until commit/abort; callback output states are
tracked independently for reverse disposal. Context tokens check frame epoch,
callback serial/phase and App/thread before access. Reentrant frame mutation is
blocked, and custom callback faults poison the frame. Native measurement reuses
the T88 path. Custom prepaint waits for declared decorations' final geometry;
scoped paint uses the inherited staging clip. Cleanup selects DROP phase before
calling disposers so old copied contexts cannot revive. See [custom leaf API](custom-elements.md).

T90 adds eager scoped subtree composition in `ui::component` and `ui::view`.
Common element state tracks a bounded builder stack and staged identity namespace
ledger. Component types and full entity identities map to monotonic tokens;
key paths carry those token segments for matching and ancestor routing. Public
find resolves the current live key path. Namespace descriptions publish alongside
slots/scene/input on commit. Builder callbacks cannot escape their subtree or
advance frame phases; returned/inner scopes expire before consumed cleanup.
Entity-backed View handles use explicit existing leases and exclusive checked
model Contexts, without retaining native/window pointers or dependency caches.
See [composition contract](composition.md).

T91 extends the view directory with the nongeneric `ui::views` registry and a
generic private erasure bridge. Strong and weak control tables share private
metadata while only strong controls retain typed model leases. A weak upgrade
can recreate a strong control from its typed weak payload. Control retirement
clears strong authority before model disposal and keeps metadata referenced until
reentrant cleanup completes. Mount holds an explicit temporary control lease;
checked type tags precede typed downcasts. No raw ABI enters public view values.
See [dynamic views](any-views.md).

T92 uses the same builder stack for scoped custom request children. Custom
authority suspends throughout child construction, including nested disposers.
Native child flow and optional own intrinsic size share Taffy composite layout;
there is no second solver. The App-bound dynamic element registry owns copied
descriptions and explicit resource clones, with private typed attach/drop/value
operations. One-shot attachment consumes a prepared owner; phase payloads move
into frame ownership while components render and dispose before layout. Checked
mutation scopes validate exact type and serial before payload access. See
[dynamic elements](dynamic-elements.md).

T93 adds `ui::windows` retained window records with independent Tree/root owners
and copied nonowning typed/erased handles. Registry removal retires identities
before disposal. Core App keeps private invalidation sinks and a scoped read
capture; typed entity/global entry records full identities/types. Render commits
captured dependencies with the scene and preserves old dependencies on failure.
Notify/retirement/global changes dirty matching windows without observer quota.
T94 connects these shared CPU windows to per-window renderers through desktop Host.
See [window lifecycle](windows.md).

The private `platform::desktop::Driver` selects real renderer ownership in
`src/runtime/window_backend.c3`; portable checks select an absent system driver
and inject fake operations. Host scratch input lives on the heap while its closed
registry tombstone remains in caller-owned Host storage. Native attachments belong
to shared records, so direct shared removal also retires the renderer. Host input
copies exact identities, rotates polling and preserves per-target key gates.
See [desktop windows](desktop-windows.md).

T95 adds the private `native/path` Lyon kernel, exact package lock/checksums and
C3 bridge under `src/render/path`. The public builder/mesh APIs use C3 values and
explicit leases; native mesh pointers are scoped to build and freed before return.
Scene painting emits clipped triangle-mode instances in existing paint order.
Their shader points remain client-pixel values while instance rectangles convert
to clip space. A separate headless device check validates the actual pipeline
without creating a window/surface/presentation. See [paths](paths.md).

Applications use core state, Kit controls and UI descriptions. Kit creates checked
built-in element values and carries no native ABI or disposable resources. UI creates C3 render primitives
and text-atlas values. The renderer consumes those values through private wgpu
bindings. Common code uses portable runtime/window/text contracts; selected
platform implementations satisfy those contracts. The Windows surface adapter
alone translates its private window into a Win32 wgpu surface descriptor.

`src/core`, `src/assets`, `src/input`, `src/ui`, `src/kit`, `src/text` and `src/render/primitives.c3` must not
import Windows/macOS/Linux ABIs, raw wgpu types or the private Taffy ABI. Architecture regressions enforce
this rule. Raw declarations stay inside private modules. Module names intentionally
remain stable while their files are grouped by responsibility.

Named key contexts are copied into a separate tree staging table during BUILD and
published with actions/geometry. Large parsed condition maps stay in caller-owned
storage; dispatch resolves them to the existing compact numeric-depth keymap.
Pending chords keep copied full-map/context snapshots on the heap. This avoids
adding large conditions to every Element/KeyMatch value or retaining caller
strings. Native previews/tickets and editor replay continue through the same
portable transport. See [named condition API](api-design.md#committed-named-conditions).

## Platform contracts

App globals use private erased payload storage behind `gpui::globals{Type}`.
Ordinary values are copied; services declaring `dispose` use explicit ownership
transfer and checked service scopes. Global observers share the app's bounded
subscription table with entity observers and retain only weak target identity.
Scope generations, app/thread identity and reader/writer exclusion are runtime
checks in both optimized build modes. No native service is installed implicitly.
See [global API](api-design.md#app-globals-and-owned-services) and
[T51 validation](validation-history.md#validation-t51).

Entity/global changes and typed events share a bounded FIFO effect journal.
Coalesced changes retain their first-enqueue position; each event owns a separate
payload. Flush snapshots queues and registrations, so callback work enters the
next flush. Typed event views check the active app/event generation, then expire
before disposal. Subscriptions store weak endpoints and registration order;
slot reuse cannot reorder or redirect delivery. Explicit discard removes event
effects while retaining other effect order. See [T52 validation](validation-history.md#validation-t52).

Resource-bearing entity state uses explicit adopt/clone/take operations behind
the same checked scopes. Generic copying APIs reject declared disposable types.
Final entity/scope-pin release invokes typed cleanup once; replacement first
admits notification and installs the new state, then disposes the old one. Values
holding self-anchored registries must instead reference stable external storage.
The counter's image-owning entity demonstrates explicit state adoption and a
scoped independent resource clone. See [T53 validation](validation-history.md#validation-t53).

Reserved entity cells distinguish pending construction, installed state and
cancelled future identity. Construction holds a normal checked scope/pin, exposes
typed identity methods, and publishes caller-owned state only after its body
succeeds. Normal state access requires installation; cancellation does not invoke
an uninstalled payload's disposer. The original reservation lease becomes the
inserted entity lease, and consumed reservation copies lose cancellation authority.
See [T54 validation](validation-history.md#validation-t54).

Deferred app/entity callbacks own typed copied/adopted captures in a separate
64-slot generation registry and share the FIFO journal, now 256 references.
Weak target delivery uses checked entity scopes; capture views expire before
disposal. Cancellation leaves a queued marker until drain, preserving journal
identity while allowing immediate pending capture cleanup. App shutdown cancels
deferred work before events/globals after external-lifetime checks. This is
main-thread callback scheduling, with executors/futures still separate.

Waiting foreground timers share the deferred registry without entering the ready
effect journal. Flush checks the monotonic app clock and atomically promotes due
entries by deadline/registration order. Timer wait queries compose with other
native/chord waits and preserve the native indefinite sentinel. The demo uses the
same platform millisecond clock for timers and chords. Waiting cancellation frees
its slot immediately; already queued cancellation retains the journal marker.
See [T56 validation](validation-history.md#validation-t56).

Foreground tasks use a lazy heap registry attached to the app: 64 task records,
256 explicit leases and 64 weak dependency registrations. This keeps large
erased task storage out of each stack App value. A fifth FIFO effect kind queues
polls, extending the journal to 320 entries. Poll contexts validate task/type/poll
generation; result contexts share the checked entity scope table and hold their
own task lease pin. Cancellation drops state/staged results only after an active
poll returns. Typed result ownership remains until take or final release.
See [T57 validation](validation-history.md#validation-t57).

| Seam | Values and responsibility |
|---|---|
| `platform` | `OperatingSystem`, implemented `Capabilities`, thread identity and monotonic milliseconds |
| `platform::window` | Private opaque `Window`; open/close, checked finite/indefinite input poll, typed key-translation decisions, invalidation and text-input target/caret settings |
| `text::backend` | Private `Layout`; open UTF8/font size, copied metrics/overhangs, raster into caller-owned grayscale slice, explicit close |
| `gpu::surface` | Private renderer seam: selected window + wgpu instance → owned wgpu surface |
| `platform::clipboard` | Typed thread-bound read/write service with caller-owned UTF8 output; private native locks/ownership |
| `image::backend` | Private selected decoder: bounded bytes/format → owned C3 RGBA buffer; scoped native objects never escape |

Windows reports native window, GPU surface, shaped text, scalar text input and
the IMM composition/candidate adapter, plus selected native PNG/JPEG decoding.
Native key previews are reported separately and require the nonmutating Windows
10 1607+ translation contract on the executing host. The backend retains the raw
message until its C3 window/sequence ticket is decided. Public events contain
copied UTF8 preview bytes; no native message, keyboard state or OS handle escapes.
The tree uses these values for printable chord admission and copied literal replay.
Large transport output is caller-owned, with heap staging for transactional
resolution. This does not qualify keyboard layouts or languages. Accessibility remains false. The IME flag
means that the backend adapter is implemented; it does not guarantee that an
input method is installed or qualify any language. Per-window text-input settings
return candidate availability separately. Basic text-field interaction has been
reviewed live; real IME/language/TSF qualification remains pending. Capabilities
describe implemented behavior, not portable-renderer aspirations or broad
qualification.

Image resources accept already-decoded straight-alpha sRGB RGBA8 bytes through
typed thread/lease-checked owners. UI frame admission copies pixels into its
staging color atlas; scene publication carries pixels and quads together. The
renderer consumes those values through a private sRGB texture. A bounded QOI
byte decoder reuses the pinned compiler codec behind strict preflight. PNG/JPEG
use private Windows WIC interfaces after bounded admission. The portable test
backend rejects those formats explicitly; native codec capability is separate
from shared QOI decoding. SVG, other-OS codecs, file/asset providers and
longer-lived GPU caches remain separate work.

## Background execution boundary

The lazy app engine owns a bounded two-worker standard-library pool. Typed
background adapters explicitly transfer CPU input and completed results. Workers
touch their job payload and synchronized completion metadata; they do not mutate
app/task/entity registries. The app pumps completed jobs into foreground tasks
and disposes retained input/unclaimed output on its own thread. Independent
worker and foreground result allocations keep cancellation from freeing storage
still in use. Context tokens validate against the current worker callback in TLS
before accessing a job, so saved contexts cannot dereference a retired engine.

`platform::wake` is a private manual-reset signal contract. Windows uses an
unnamed event; portable checks use a standard-library mutex/condition variable.
Signal reset and worker publication share the engine lock. `gpui::desktop.poll`
in `src/runtime` composes this signal with the renderer's native input wait,
without introducing a renderer dependency into core or leaking raw wait handles.
Applications using another loop can wait through `App.wait_background`, then
flush on the app thread. A running job alone does not keep `needs_work` true.

Explicit background shutdown requests cancellation, joins the workers, then
frees payloads and the signal. Queued callbacks skip cancelled work; running CPU
callbacks must return or cooperatively observe cancellation. Caller-supplied
data must obey its own thread rules. This convention supplies no C3 Send proof,
implicit retain, general thread safety or panic-unwinding guarantee. Background
timers, priorities and dedicated sessions remain open. See
[T58 validation](validation-history.md#validation-t58).

T59 adds resumable future polling within the same job engine. Queued/running/
wake-requested metadata is synchronized; Pending releases its worker, and a wake
during a poll records one later poll. Worker contexts add a poll generation to
the TLS check. Explicit state cloning and old-state disposal reject reentrant
state/result mutations, with fault-exit guard cleanup.

`BackgroundWaker` contains only directory/job indices and generations. One
process-lifetime directory mutex and 64 entries provide stable lookup storage
after engines/apps are freed. Wakers own nothing. Wake locks directory then
engine before inspecting/enqueuing a job; shutdown retires the directory entry
under the same lock order before joining workers or freeing the engine. Job
removal is protected by the engine mutex. There is no pointer dereference through
an expired weak value, and no reference-counted App/Arc convention is introduced.
See [T59 validation](validation-history.md#validation-t59) for executed retirement/race checks and
the explicit transferred-data/worker-cleanup requirements.

T60 adds one replaceable timer per future and a lazy independent timer thread.
The dispatcher waits on an engine condition variable until the nearest deadline;
registration/cancellation/completion notify it under the engine lock. Due wakes
enter the existing coalesced pool state machine, so waiting consumes no worker
and needs no app flush. The clock uses standard-library monotonic milliseconds,
separate from App.clock. Clock/queue failures retain running/queued job data
until its worker entry can retire it. Shutdown joins the dispatcher before the
pool and destroys neither synchronization object while it can still be used.

Empty engines still allocate no threads. First job admission prewarms both
configured workers before transferring payload ownership, avoiding the observed
stdlib lazy-submit case where several consecutive jobs signal just one idle
worker. See [T60 validation](validation-history.md#validation-t60) for real/injected timer, free
worker, error and shutdown evidence. T61 below adds priority scheduling;
dedicated sessions remain open.

T61 adds private ready queues per HIGH/MEDIUM/LOW lane. Two long-lived drain
callbacks on the stdlib pool wait for engine readiness and select entries using
a shared deterministic 6:3:1 cursor. Empty lanes are skipped; each lane keeps
FIFO order. This changes which callback is selected next and does not interrupt
running callbacks or change native thread priorities. Entry slot/generation is
checked before claim; the claimed marker keeps its payload alive until worker
entry even if cancellation or timer failure occurs in that handoff interval.

All initial/self/external/timer queue admission goes through the same checked
path and retains the job's immutable priority. Existing calls default to MEDIUM.
Shutdown broadcasts ready/timer conditions and drains cancelled markers before
joining/freeing the pool and engine synchronization. See
[T61 validation](validation-history.md#validation-t61). T62 below adds dedicated sessions;
realtime policy and broader scheduler/context facades remain incomplete.

T62 adds up to eight native dedicated session threads per engine, with 64
explicit main-thread owner leases. Typed background spawn_on/adopt_on and future
variants attach jobs to an immutable session route. Each session has a checked
FIFO queue and a condition-variable worker loop, independent of the shared pool.
The existing Context/timer/weak-wake paths send later polls back to that thread.
Shared-pool claims reject dedicated markers rather than violating affinity.

Last owner release or explicit session cancel marks its jobs/timers cancelled,
wakes and joins the native thread. Owner leases and uncollected job references
pin session storage, including when an input disposer releases the final owner
reentrantly during app-thread collection. Ready task outputs stay independent of
session lifetime. App/background shutdown prechecks live session owners before
unlinking engine state. Standard-library temporary allocation is initialized/
destroyed on the worker, but arbitrary thread-bound user resources still need
explicit worker operations. T63 below adds managed session-local resource APIs.
See [T62 validation](validation-history.md#validation-t62).

T63 adds private typed seed/local capture storage and worker startup/teardown
hooks. Managed open waits for initializer completion before publishing an owner.
Failure stops/joins before freeing capture storage and retains caller seed
ownership; any installed local value drops on the worker. A generation is
reserved at native startup even if initialization fails, preventing escaped
initializer tokens from matching a retried session. Unmanaged open keeps its
existing asynchronous startup behavior.

Initializer scopes validate worker TLS/type/session identity. Job local scopes
reuse the background job/poll token and check managed local type before access.
Explicit local clone/replacement uses one worker-local busy guard shared with
input/result/timer mutation checks. Retained local cleanup precedes temporary
allocator teardown/native thread exit; accepted CPU seed cleanup happens during
joined app-thread reclamation. Capture storage is private and cannot be freed
until owner/job pins and native join permit normal session reclamation. User
resource contents still require explicit ownership/thread contracts; no Send,
Arc or panic-unwind proof is supplied. See [T63 validation](validation-history.md#validation-t63).

T64 adds private bounded rendezvous cells and sender leases to the background
engine. Producer methods validate pointer-free directory/lease generations under
directory-then-engine locking; they transfer opaque Task tokens without reading
the app registry. Active sender leases prevent engine teardown. Receiver Task
polls validate result types/leases, register dependency wakes and take completed
outputs on the app thread. A bounded relay-chain check rejects rendezvous cycles.

A last-owner receiver hook records cancellation/detach before releasing its
capture; transport persists while producers or an undrained child retain it.
Late deliveries are released/detached outside the engine mutex on the app thread
under its mutation guard. Shutdown cancels receivers and drains children before
freeing transport. Shared completion notification/reset uses the same mutex as
publication. No new platform ABI is exposed. See [T64 validation](validation-history.md#validation-t64).

T65 keeps reversed flex direction as a copied container flag. Existing source-
order sizing/line planning runs first; placement then proceeds from the main
end without reordering child links. Relative offsets follow placement, absolute
insets remain physical, and paint/hit/focus declaration order is preserved.
Reversed columns measure leading overflow into a finite signed scroll minimum.
Candidate slots retain/clamp both bounds before translated paint/hit generation;
only commit publishes direction-dependent range/offset changes. No platform ABI
changes are needed. See [T65 validation](validation-history.md#validation-t65).

T66 adds a separate wrap-reverse flag over unchanged source-order line/flex
planning. Cross placement subtracts each line extent from the content end.
Physical cross alignment remains explicit; flex-relative alignment and constrained
stretch fallback map through wrap direction. Intrinsic reconciliation is reused.
Reversed-row-wrap leading overflow uses the same signed scroll minimum as
reversed-column main flow, with candidate-only range/offset clamps and common
paint/hit translation. no_wrap clears wrap state explicitly. No native backend
or ABI changes are needed. See [T66 validation](validation-history.md#validation-t66).

T67 separates natural line extents from allocated cross space. The planner
resolves natural line/flex sizes first, optionally expands line boxes for
align-content stretch, then performs constrained content-only item stretch.
Placement consumes a copied offset/additional-gap value for edge, center and
spacing distributions. Intrinsic cross measurement has no allocated free space;
responsive content propagation remains independent. Default flex-start and
nowrap preserve prior placement. Candidate scroll bounds and final paint/hit
geometry use the same resulting positions. See [T67 validation](validation-history.md#validation-t67).

T68 keeps public margin values separate from size lengths. margins.c3 owns
physical edge validation/resolution, auto distribution, constrained margin-aware
stretch and outer scroll envelopes. Node staging stores private resolved double
edges, refreshed before each sizing pass. Intrinsic measurement treats percent/
auto margins as zero; actual percentages use parent content width. Flex/wrap
planning uses outer sizes while shrink bases/min/max stay border-sized. Main
auto runs after flex sizing, cross auto after final line allocation. Placement
keeps physical edges across reversals and applies relative offsets afterward;
absolute opposing anchors exclude margins from stretched border size. Border
geometry still drives paint/hits, and candidate scroll state publishes only on
commit. No native ABI changes are needed. See [T68 validation](validation-history.md#validation-t68).

T69 extends keyed slots and staging nodes with independent horizontal range/
offset values. Diagonal requests stage componentwise clamped offsets along a
checked visible ancestor chain before mutating committed slots. Disabled axes
pass residuals. Prepaint accumulates both offsets into one descendant translation
before clip, text/image, focus and hit preparation. Candidate shrink/axis-disable
clamps still publish only on commit. Existing vertical APIs remain wrappers over
the common vector path.

Windows appends a horizontal-wheel kind without changing native packet size or
prior IDs. The real window procedure and headless fake checks share a private
signed-coordinate/client-conversion helper; normalization copies validated
packets into public values. Modifier/chord lifecycle recognizes either wheel
kind. No raw native types cross the public boundary. DirectWrite CPU checks also
verify translated text hit/caret/copied IME target geometry without native input
side effects. See [T69 validation](validation-history.md#validation-t69).

T70 places scroll handle adapters in scroll_handles.c3. An App-attached,
address-stable registry reuses explicit core leases over private heap state.
Frame admission acquires a staging pin and exclusive capture reservation;
commit transfers it into a tree binding. Abort/omission/tree close release the
appropriate pins. Registry/app teardown remains prechecked.

Queued requests use fresh layout and candidate offsets, processing descendants
before ancestors. New bindings seed position from independently retained handle
state. Snapshots and request consumption publish with frame output, never from
aborted prepaint. Key generations prevent stale reveal redirection; missing index
requests remain pending. Logical offset metadata is separate from checked copied
world geometry. This adds no native ABI or worker access path. See
[T70 validation](validation-history.md#validation-t70).

T71 separates committed scroll geometry queries into scroll_queries.c3. Bounded
interval scans handle arbitrary child order; local visibility preflights caller
capacity before writes. Geometry freshness stays centralized. Logical anchors
are copied index/edge displacements; restore requests reuse inner-to-outer
prepaint projection, modifying only the selected axis. Snapshot publication and
request consumption retain existing abort/commit rules. See
[T71 validation](validation-history.md#validation-t71).

T72 adds uniform_list.c3 for fixed-height viewport-driven row construction.
Frame.uniform_list admits a tracked container during BUILD. Initial layout assigns
its actual viewport and full logical scroll extent without constructing rows.
The scoped @uniform_rows operation resolves pending offset/index/anchor requests,
selects the physical visible range plus overscan, and briefly reopens BUILD only
for the current row subtree. Absolute clipped wrappers carry index-derived keys.
Nested lists may be admitted inside rows and materialized after their parent scope.
Incomplete scopes cannot pass prepaint; successful scopes reconcile layout and
check that the viewport stayed stable. The existing frame abort releases captures.

Row layout rebases against the first materialized physical index. Prepaint subtracts
offset minus that double-precision base before float translation; nested keyed reveal
uses the same projection. The scroll handle publishes logical model metadata only
with the scene, and analytical queries avoid a scan over omitted rows. Runtime
precision and capacity guards reject unsupported geometry without publishing.
No platform ABI or worker path changes. See [T72 validation](validation-history.md#validation-t72).

T73 separates representative layout into uniform_measurement.c3. Measured lists
initially contribute zero intrinsic content height until their selected sample
is laid out at the assigned content width. A temporary App-attached Tree owns
separate State/scenes/atlases. Its row callback is restricted to the sample subtree,
and its frame cannot enter prepaint. Sample tracker descriptions validate lease
and App identity without capturing/binding handles; only actual rows acquire pins.
Normal/fault scope cleanup aborts the temporary frame and detaches its Tree.

The sampled positive height passes the same finite extent/precision guards as an
explicit height. Source relayout incorporates that height, checks width stability,
and only then selects the actual row range. Separate measurement and row scopes
allow coupled lists to resolve intrinsic sizes before virtualization. Prepaint
also checks all materialized viewport dimensions for later changes. Copied
measurement metadata publishes with the scroll snapshot at commit. Temporary
allocation/shaping costs are not performance-qualified, and user callback side
effects have no purity or automatic rollback guarantee. See
[T73 validation](validation-history.md#validation-t73).

T74 places uniform width options/helpers in uniform_width.c3. Default fit-list
keeps the existing assigned-width measurement and disables horizontal scrolling.
Unconstrained mode performs an isolated intrinsic width pass before definite
sample layout. Nonzero percentage widths contribute their intrinsic widths in
that pass; zero percent retains definite zero resolution and its min/max constraints.
The flag is confined to the temporary measurement State and ordinary layout keeps
its existing percentage rules. The sample then resolves height at the maximum of
viewport width, natural width and an optional explicit content minimum.

Natural width participates in the container's intrinsic width; uniform row layout
assigns a shared content width and horizontal extent. Existing candidate offsets,
inner-to-outer reveal, clipping/input and commit-only snapshots extend to that
axis. Analytical row queries include horizontal translation and full content
width. Options, natural measurement and resolved width publish together, with
runtime numeric/enum/precision guards. This is an original behavioral adaptation,
not a full CSS/Taffy MaxContent or list sizing implementation. See
[T74 validation](validation-history.md#validation-t74).

T75 separates uniform preferred sizing and measurement reconciliation into
uniform_sizing.c3. UniformSizing.AUTO is the upstream default and contributes no
model-derived intrinsic box. INFER contributes the full model height and the
representative's natural width. Flow placement caps a content height to available
border space after margins; absolute placement also accounts for unpaired insets.
Explicit lengths, constraints, flex distribution, cross stretch and paired
anchors retain the common layout engine's precedence. Wrapped intrinsic cross
measurement marks height unavailable, so it does not apply a zero-height cap.

Infer measurement obtains natural width before source relayout, including fit-list
mode. A bounded controller reuses the sample graph while source width and measured
row height reconcile. It never re-invokes the sample builder. Stable final row
width admits actual rows; failure retains the ordinary frame abort contract.
Natural width is copied with measurement metadata at commit. Existing content-sized
fixtures now opt into Infer; fixed/percentage viewport styles continue in Auto.
This implements selected Auto/Infer behavior over the bounded engine, not full
Taffy available-space/flexbox semantics. See [T75 validation](validation-history.md#validation-t75).

T76 adds uniform_decoration.c3 and extracts candidate allocation into candidates.c3.
Decoration roots are declared before list materialization under a reserved group
path. They are absolute viewport-sized elements, excluded from model measurement
and extent. After model prepaint, their scoped builder receives resolved scroll
and visible-range values; row_bounds subtracts the full model offset in double
before producing nearby float coordinates. The group follows ancestor translation
while excluding its own list's model translation, and paints/hits after rows.

Builders return to layout; the next prepaint appends IDs while preserving already
issued ones. Old descendants under pending declared roots reserve candidate slots
until reconstructed or omitted. Nested pending roots keep their own reservations
after an outer root completes. Key reveal waits for pending targets and excludes
the owner's model offset when projecting the decoration branch. Paint requires
every declared root to have completed once; failed/early scopes cannot reopen.
Normal frame abort releases captures and leaves the committed scene untouched.
No retained callback object or native ABI is added. See
[T76 validation](validation-history.md#validation-t76).

T77 places uniform strategy policy in uniform_scroll.c3. Existing owned handles
queue a distinct request kind with typed strategy, row offset and strict flag.
Uniform planning evaluates it after representative measurement, before row range
selection. Double arithmetic and existing clamping produce a vertical candidate;
x is not requested to change. Generic reveal retains its separate two-axis rules.

The same request revision/capture/commit path handles prebind and missing future
indices. Bound nonuniform handles reject before queue mutation; an unknown prebind
target that commits to a regular scroller records an explicit mismatch diagnostic.
Incremental decoration prepaint reuses the planned result rather than applying a
relative policy twice. No new public owner or native ABI is added. See
[T77 validation](validation-history.md#validation-t77).

T78 places flipped viewport seeding in uniform_flip.c3. ScrollData retains separate
committed uniform history: direction, exact double content height and content
viewport height. Current geometry can switch to a regular binding without erasing
that history. Planning reads the current logical offset, seeds an initial flipped
maximum or reflects from previous dimensions, then applies queued requests.

History publishes alongside the scene only for committed uniform nodes; abort,
omission and tree close cannot replace it with candidate state. uniform_flipped
queries that logical history without requiring fresh world geometry. Exact stored
dimensions avoid using a downward-rounded maximum as a reflection axis. Existing
row rebasing, copied context and incremental prepaint reuse the result once per
frame. Public float offsets still limit precision. See
[T78 validation](validation-history.md#validation-t78).

T79 adds the portable variable-height measurement index under src/ui/list/.
index.c3 holds copied public dimensions/items/summaries and the private segment
tree; cache.c3 handles candidate edits and publication; ownership.c3 owns the
App-thread registry, leases and weak upgrades. The target manifest already scans
src/ui recursively, so platform implementations do not need a list-specific ABI.

Each model is capped at 4096 rows. Queries are logarithmic over a fixed tree;
mutations copy/rebuild bounded value storage before swapping the owned allocation.
No performance qualification follows from this implementation. IDs are local to a
model and identify surviving rows through splices; they are not access authority.
Double totals retain exact cached-height sums under a checked binary-quantum
bound. Float render/scroll precision will require separate admission when the
model is connected to frames. No model pointer or borrowed row slice escapes.
Variable-row rendering and ListState scroll/focus/follow behavior remain. See
[T79 validation](validation-history.md#validation-t79).

T80 connects ui::list through the private frame.c3 bridge. A capture clones an
explicit model lease, copies value storage and blocks public mutations/duplicate
captures until commit or abort. Queries continue reading the old model. Measured
rows update only the candidate; revision admission and index precision checks
remain active. A separate value snapshot belongs to the scroll handle after
commit, so querying committed geometry does not borrow a mutable model or retain
its registry. Abort frees both candidate and staged geometry.

variable_list.c3 handles layout/range selection, logical anchor seeding and cached
row construction. variable_measurement.c3 provides isolated sample/visible builder
reconciliation; variable_queries.c3 reads the copied full model. A model namespace
separates equal local row IDs from different models. Rows use double prefix
subtraction before float placement; full-range float precision is checked before
publication. Shared ListSizing/ListWidth values retain UniformSizing/UniformWidth
aliases for existing callers. The frame still has 64 nodes and measurement work
is bounded; the model remains capped at 4096 rows. Known heights or hints form the
cached-only path; T81 extends the measured path to unknown rows. The complete
scroll/focus/follow facade remains. See [T80 validation](validation-history.md#validation-t80).

T81 puts unknown-height selection in variable_discovery.c3 and shares the isolated
sample operation with existing measurement. A frame-local logical goal survives
new prefix measurements, preserving a distant target without measuring every
preceding row. End traversal backfills; nearest eligibility requires known
intervening heights and a fresh target size. Positive frontier discovery supplies
real known scroll extent without assigning invented offscreen heights. Explicit
ListMeasuring.ALL uses the same candidate to measure the bounded full model.

Scroll snapshots now expose estimated extent status; VariableListInfo includes
unknown count and known-height sum. Snapshot bounds reject unknown rows and
distances through unknown gaps, while contiguous viewport-relative geometry stays
available. Cached-only builders require known sizes. Partial pixel scrolling is
still limited by known extent, so richer undiscovered-frontier input/endpoint
policy remains alongside follow-tail/readiness/full facade work. No new native
ABI or platform adapter is added. See [T81 validation](validation-history.md#validation-t81).

T82 adds variable_readiness.c3 for the scoped variable_row_ready declaration. Sample
and actual wrappers carry checked row-scope markers; cached builders cannot
declare fresh readiness. Samples retain not-ready sizes as known hints rather than
completed measurements, and actual declarations must agree before the frame can
publish. No raw callback state or native ABI is retained.

ALL scheduling now skips completed offscreen items at compatible width, retries
unmeasured items and shares logical viewport sampling with VISIBLE mode. Zero-size
unfinished hints remain eligible for retry. The capture records latest provisional
results per row, clears superseded width-pass status, and publishes copied pass
metadata alongside existing snapshots. Unchanged provisional data does not force
another App invalidation. Anchor/end deferral is still separate work; this slice
does not establish upstream provisional scrolling behavior. See
[T82 validation](validation-history.md#validation-t82).

T83 places pending intent/range policy in variable_pending.c3. VariablePending is
a copied value, separate from the physical slot offset and copied model snapshot.
Stable model-local identity maps it through compatible frames/rebinds, including
zero-height hints. Required viewport readiness controls backfill/end settling;
unrelated ALL samples do not defer a ready viewport. Temporary range extension is
bounded by known content. Input validates affected tracked leases before retiring
old intent and preserves newer request revisions. Cached-only frames can retain
or settle intent from caller-supplied measurements. Exact keyed alignment expands
coverage by neighboring height rather than one potentially short row. See
[T83 validation](validation-history.md#validation-t83).

## Build and verification

`config/targets.json` selects common source groups and exactly one platform backend.
Unimplemented targets fail before compiler discovery or native compilation.
Backend-specific compiler/link/runtime settings live in the selected build adapter.
The application does not compile the test runner, ABI-verification sources or
compile-fail fixtures. Focused checks have their own executable.

```powershell
./tools/build.ps1                         # counter application
./tools/build.ps1 -Checks                 # application + focused checks
./tools/check.ps1 -Headless               # no windows/input injection/GPU smoke
./tools/check-portable.ps1                # core/UI, no project window/graphics backend
./tools/check-portable.ps1 -Unchecked
./tools/check.ps1                         # includes native window/input + GPU smoke
./tools/run.ps1                           # interactive demo
```

Windows application output is under `build/windows-x64/`. The test-only portable
executable is under `build/portable-checks/`. It runs on this host with a deterministic
runtime and an unsupported text-raster adapter; it is not a macOS/Linux backend.
Real worker tests use standard-library OS threads and synchronization. Their
test signal backend uses a mutex/condition variable instead of project Win32 APIs.
It exercises ownership, entities, tree phases, layout, clipping, scrolling,
keyboard focus and Unicode validation without linking the Windows adapter,
DirectWrite or wgpu DLL. Compiler safety enabled/disabled runs use ordinary
runtime checks in both cases.

## Adding an application platform

1. Add the platform's runtime, window/input, completion-signal, surface, text and clipboard implementations under
   `src/platform/<name>/`, satisfying the existing value/slice contracts.
2. Add local pinned compiler/wgpu dependencies and a native build adapter. Select
   its source groups, link options, runtime files and platform tests in the target
   manifest. Keep the target unimplemented until it builds and executes.
3. Extend private wgpu bindings with the needed surface descriptor and independent
   ABI/default verification. Preserve source attribution and pinned identities.
4. Normalize native events into `input::Event/Batch`, preserving ordering,
   positions, cancellation and overflow behavior. Implement scoped text-resource
   cleanup and copy raster results into the common transactional atlas.
   Clipboard platforms with asynchronous offers need typed completion support,
   rather than a claimed synchronous implementation over an untested protocol.
5. Run the shared regressions, platform-specific checks and real native GPU smoke.
   Report each executed platform explicitly. IME/accessibility/performance/DPI
   qualification requires its own evidence.

Ownership remains explicit C3 clone/take/release with checked weak upgrades and
normal/fault scoped cleanup. Assignment aliases leases; there are no implicit
destructors, compiler-enforced moves, memory-safety or OS-sandboxing claims.

## Font selection

Portable copied `text::Font` values enter elements, atlas keys and committed field
snapshots. Measurement, rasterization and editor geometry share the selector. The
backend owns scoped native collection/format/layout objects and rejects missing
primary families before publication. Raw DirectWrite objects stay private; bundled font
providers use explicit FontFile owners, checked weak selector identities and
scoped native layout pins. Registry epochs separate cached sources. Font bytes
copy into a private collection; normal assignment does not retain. See [font API](fonts.md).

## Gradient primitives

Copied two-stop values enter scene/Element/custom painting through shared admission.
The current renderer packet has eight float4 attributes (128 bytes): rect, color0,
atlas/payload, original shape, radius/stroke/modes, color1, direction/stops and corners. Gradient endpoints
are prepared once as encoded sRGB or Oklab; the fragment returns linear RGB to the
existing output target. Clipping preserves original bounds. Compared with the initial
80-byte packet this adds 48 bytes per instance; no performance improvement is claimed. See [gradient API](gradients.md).

## Shadow values and frame capture

Element descriptions borrow shadow slices until admission, which copies bounded
values into the shared 1024-entry frame arena. Nodes retain frame-owned slices;
committed output contains packed values. Outer shadows use inherited clipping
before background, then inset shadows precede content. Existing seven-attribute
packets carry source/element geometry using distinct checked modes, without
additional native dependencies. See [shadow API](shadows.md).

## Independent corner and edge values

T101 adds one common corner attribute: packets are now eight float4s/128 bytes.
Border mode 5 reuses the atlas payload for top/right/bottom/left widths; inset
shadows use it for original element corners, separate from hole corners. Image
masks keep UV mapping separate from the rounded original mask rectangle. Explicit
mode admission preserves old primitive contracts. The extra 16 bytes per instance
are unbenchmarked. See [corner/mask API](corners.md).

## Dash phase

T102 shares the original rectangle/radii/widths across CPU and GPU dash phase.
Style is a checked scalar in existing border-mode payload; stride stays 128 bytes.
Shared reciprocal/perimeter bounds reject nonrepresentable f32 work before paint
publication. Rounded cumulative side/arc phase and straight endpoint fitting
follow pinned GPUI with explicit zero-side/corner guards. See [dash API](dashed-borders.md).

## Offscreen pixel diagnostic

Surface and diagnostic rendering share upload, instance conversion, pass encoding
and submission. Private Offscreen owns an address-stable device state and stable
atomic map mailboxes through native retirement; no surface or native window is
created. Bounded RGBA8 sRGB textures copy to padded map-read buffers, then publish
tightly packed caller bytes only after successful completion. Explicit opt-in
GPU tools stay separate from ordinary no-GPU headless checks. See
[T103 evidence](validation-history.md#validation-t103) for precision bounds and qualification limits.

## SVG kernel and assets

`src/assets/svg` owns typed parsed document leases; `src/render/svg` contains the
private C3 backend and raw versioned ABI; `native/svg` owns pinned resvg/usvg trees
and scoped CPU pixmaps. Parsed geometry does not borrow caller XML. Raster output
converts explicitly into immutable straight-alpha RGBA image resources, which use
the existing shared atlas/renderer. COLOR and white-ALPHA modes keep design colors
and tinted icons explicit. A custom sprite call borrows an image only through its
checked PAINT scope; staged pixel copies survive source retirement. Platform font
discovery/external image resolution are disabled in this static vector layer.
See [SVG assets](svg-assets.md) for bounds and remaining provider/cache work.

## Named sources and immutable bytes

`src/assets/source` owns copied Name values, immutable Blob leases and typed Source
leases. Custom provider models are adopted only after admission and erased through
private adapters. Callback output lives in a scoped staging sink; registry identity,
serial, thread and kind validate before access. List bytes publish atomically, and
load sinks release partial owners on faults. A temporary independent source lease
pins callbacks through external owner retirement; scope expiry precedes disposal.
Embedded sources copy bytes once. This layer has no platform ABI and is explicitly
synchronous/main-thread. See [asset sources](asset-sources.md).

## Named SVG cache

`src/assets/svg/cache.c3` owns an independent source lease, temporary blob registry
and bounded parsed/raster entries in caller-owned registries. Exact raster hits
clone a lease without source work; parsed hits share geometry across variants.
Acquisition admits every new owner before replacing entries, and document eviction
drops paired raster variants. Output images retain their own leases. Cache storage
is address-stable; busy guards block provider reentry and closure precedes user
disposal. This is a synchronous service, separate from future async Asset tasks
and Window dependency/invalidation integration. See [cache API](svg-cache.md).

## Copied font features

Font values include a bounded ordered feature list, canonicalized before source
lookup/cache/native work. That identity follows existing text atlas, element
measurement/paint and editor geometry paths. Windows translates tag bytes only
inside the private DirectWrite layer and holds typography references through
layout teardown. Other platform text engines can consume the same C3 value list
without native ABI in public text modules. See [feature API](font-features.md).

## Mixed-font line ranges

`text::FontRuns` copies bounded UTF8 font spans. Frame/erased descriptions capture
borrowed inputs, while native layouts temporarily pin each font source. Windows
uses one DirectWrite layout with ranged collection/family/face/typography settings,
then refreshes shared metrics/overhang. Atlas identity includes the complete copied
span sequence. Source guards precede cache reuse. Other text backends can implement
the same value/range seam; none is inferred complete. See [run API](font-runs.md).

## Layered styled text

Copied TextRuns separate paint styles from native font ranges. Background-only
changes keep a shared glyph group. Private native effect markers select grayscale
layers from one shaped layout; actual line metrics anchor solid decorations.
All glyph masks and bounded paint rectangles stage before atlas publication.
Scene composition orders backgrounds, glyphs and decorations with count rollback.
Frame and erased descriptions capture borrowed style inputs, retaining no implicit
font owners. Rich caches and layers are bounded; their memory/performance targets
are unmeasured. See [styled-text API](styled-text.md).

## Line options and committed geometry

Copied pixel height/tracking follows each text request, cache key and committed
editor snapshot. Windows applies optional character spacing and uniform native
line spacing only within the private backend. Natural ascent/descent remain
separate from the requested line box for decoration placement. The backend
normalizes native glyph-hit vertical metrics to an explicit line box. Font pixels
keep their original size, including overhang beyond short boxes; existing clipping
decides visibility. Other adapters receive the same C3 values. See
[line options](line-options.md); tracking is an original product extension.

## Procedural underlines

The UI layer canonicalizes copied decoration values into source-snapped 1x bands.
Explicit exclusion spans split only visible rectangles; original band geometry
stays in the private procedural payload so shader phase remains stable. Rich text
joins matching resolved styles across fonts/backgrounds and connected native
regions before paint. A private mode reuses the existing Quad attributes and
samples no atlas. Source geometry/CPU coverage, Scene, PAINT CustomContext and
rich decoration painting share the same boundary; no new native ABI escapes.
See [underlines](underlines.md) for limits and unqualified areas.

## Shaped cluster snapshots and wrap planning

Text geometry can now cross the backend boundary as copied UTF8, logical clusters
and a checked deterministic visual permutation, without font pointers/leases. The
Windows adapter derives that geometry from native cluster/hit queries; shared C3
code filters pinned ICU opportunities and plans greedy rows before any painting.
The small private ICU service uses exact upstream versions/configuration and
retained dependency notices. Normal builds remain offline. Responsive layout,
paragraph painting and truncation are subsequent integration work; see
[wrap planning](wrap-planning.md).

## Wrapped glyph raster

The private Windows callback can select full glyph clusters from one unwrapped
layout, preserve native advance-prefix/RTL origins and offsets, measure their row
ink, then rasterize translated rows. Shared C3 atlas code stages those rows into
one bounded bitmap before publishing any pixels/cache/strings. Geometry and cache
keys remain copied C3 values. The existing Scene glyph quad needs no shader change.
See [wrapped text](wrapped-text.md); responsive/rich paragraph integration follows.

## Responsive shaped label measurement

Copied opt-in text wrapping routes native width/row measurements through the
existing scoped Taffy callback, using known or definite available content width.
Probes leave atlas storage unchanged. Final bounds trigger original-shape raster
preparation before Frame commit; measurement-only list trees compute dimensions
without pixels. The same final geometry feeds paint/hit/scroll. Rich paragraphs
and truncation remain; see [responsive text](responsive-text.md).

## Aligned rich rows

The shared wrapped atlas now stages styled glyph layers and row-aware paint
geometry. Native filtering intersects each drawing effect with its original
cluster row, and shared alignment moves ink/backgrounds/decorations together.
Decoration selection follows leading shaped source indices, including ordinary
unwrapped rich paint. Wavy unions stay within each row. All masks and geometry
finish before publication; responsive rich measurement remains pixel-free.
See [rich wrapping](rich-wrapping.md).

## LF paragraph staging

Paragraphs split original UTF8 into LF physical lines and clip copied font/style
spans without shaping separator bytes. Scoped per-line layouts feed independent
staged mask pieces; global row plans retain source offsets and fractional native
Y phase. A final bounded composition publishes flattened masks and rich paint
geometry atomically. No native layout survives a line call. Internal validation
avoids redundant large shaped stack copies, and nonrecursive text preparation
keeps large results out of each tree traversal frame. See [paragraphs](paragraphs.md).

## Copied truncation decisions

The text/truncation module separates checked scalar-width/source-byte plans,
copied text/span remapping and scoped native measurement. Native calls first
shape actual full runs to preserve honest fits, then measure isolated scalars
with one wrapper font. No atlas storage changes during truncation. Result bytes
and canonical font/style values feed ordinary preparation; weak font selectors
still require live sources. Multiline/Element integration follows. See
[truncation](truncation.md).

Wrapped truncation reuses that copied representation with explicit LF admission,
ICU opportunities and a source last-line budget. Shared scoped scalar collection
skips LF native layouts, supplies the original indentation advance and releases
temporary width storage. It preserves the source flat START/MIDDLE fallbacks and
does not insert the ordinary shaped-fit bypass. Output generation does not itself
clamp visible painting or publish any atlas state.

The responsive bridge now captures copied overflow values/row limits, measures
from original source without probe pixels, then repeats native decisions at final
content width. Limited static paint uses paragraph masks/styles and a content
clip. The paragraph engine can store a visible physical prefix while retaining
the original total count, omit hidden groups/paint, and stop global hard/soft rows
transactionally. This global row count is original C3 policy; retained last-row
soft overflow follows the selected source wrap plan. Scoped heap work and
nonrecursive preparation preserve normal-stack execution. See
[responsive overflow](responsive-overflow.md).

Selected native COLR text expands original filtered glyph runs into ordered
coverage planes. Private scoped DirectWrite enumerators supply palette/current
foreground metadata; all planes, paint and row geometry stage before publication.
Small checked ColorRun handles identify address-anchored atlas entries; explicit
snapshots copy values, reset expires epochs, and no native owner survives a call.
The existing grayscale GPU texture composites linear layer colors. Pixel-free
measurement shares the color row planner directly; separate nonrecursive request
helpers avoid retaining unrelated large results on the native measurement stack.
Native Draw completion also checks a callback error latch independently of its
outer HRESULT. See [color text](color-glyphs.md).

FontRegistry now lazily owns separate fallback leases. Immutable copied family
lists hold explicit target-file pins; Font stores only a checked weak policy
identity. Native layouts pin the policy until native format/layout references
close. Actual Unicode coverage mappings retain caller order and append the
system tail. Per-file loader registrations use the same shared DirectWrite
factory context as fallback/text layout; individual registrations and collections
still close with their explicit resource lifetime. This fixes native in-memory
fallback without installing fonts. See [fallback ownership](font-fallbacks.md).

The retained TextSystem keeps private primary-face resources and explicit file/
policy pins behind checked FontId/GlyphId service epochs. Its heap state stores
copied design metrics and bounded scalar/glyph/isolated-width query caches;
replacement does not retire a face or invalidate an issued glyph index. Clear
retires the epoch and closes faces before their pins. Native primary queries
share the existing metric conversion helpers; shaping remains a separate scoped
layout query. `get_font_for_id` bridges copied selectors to existing Atlas/Frame
APIs. See [retained metric queries](text-system.md).

Primary resolution has a separate bounded direct/missing/fallback cache and an
ordered copied stack with explicit source/policy pins. Native family lookup
classifies confirmed absence separately from an operational failure. Stack
replacement stages pins before publication and clears resolution mappings;
face IDs remain valid. Service clear expires face IDs but retains configuration.
Close releases both. These mutable bounded configuration rules are C3 policy.

Logical font aliases remain portable copied selector strings. A single private
Windows family conversion expands them before collection membership, primary
face selection, whole/range layout and fallback mapping. The UI family is a
copied first-use process snapshot from the read-only icon-title LOGFONT query;
no native pointer or setting mutation escapes. Live preference updates are not
claimed. Alias and concrete selectors may retain separate cache identities.

Retained line ownership lives in `src/text/line`, separate from primary font
resolution and metrics in `src/text/system`. A private heap resource stores one
original native layout, copied source/fonts/options/cluster geometry and explicit
source/policy pins. Checked typed lease owners live in the service registry;
clearing FontIds does not retire an owned line. Closing the service preflights
outstanding lines before mutation. Frame caches and painting follow separately.

The explicit LineCache owner in `src/text/line/cache_*` keeps current/previous
unwrapped line pins separately from the TextSystem font/line registry. Returned
clones have independent leases. Typed cache/font/frame indices track bounded
usage logs; reuse preflights all moves before publication. Lazy parent font-epoch
refresh drops cache pins while external old lines stay alive. The caller closes
cache pins before closing the parent service. No Window/paint hook is implied.

WrappedLine resources own an original TextLine lease and copied row plan/options
in `src/text/line/wrapped_*`. Their independent checked registry shares the parent
service lifetime without tying lines to font-ID epochs. Plans stage before child
and wrapper publication; final release retires the child. Native shaping is not
reopened for widths/clamps. Source intrinsic width can clip an overflowing row.
Wrapped frame-cache integration and per-row paint/geometry remain separate.

LineCache now carries independent unwrapped/wrapped maps and usage positions in
each frame. PendingLine stages a current clone, previous promotion or new native
original without mutating cache state. Wrapped admission completes its plan and
both wrapper leases before committing either layer. Range operations preflight
both kinds; frame/epoch cleanup releases wrapper pins before original pins.
Clamp values are included in C3 wrapped keys to prevent cross-clamp row reuse.

Font files and immutable sets share the private SourcePin adapter in
`src/text/font_source.c3`; public Font keeps mutually exclusive checked weak file
or set identity. FontSet owns a private collection plus explicit constituent file
pins. Native and retained text/fallback/stack paths borrow only typed source data,
with native resources closed before source pins. The Windows adapter aggregates
font sets and supports a read-only installed collection; no global installation
or mutable provider is implied. Registry collection tables are lazy heap storage.

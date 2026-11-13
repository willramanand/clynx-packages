# Ptah

## Current product direction — 2026-11-12

**Update 2026-11-13 (user): Ptah = engine + framework, one repo, two layers.** Renamed from gpui-c3.
Engine (`src/`, `native/`) forks Zed GPUI at pin f0d896f2 to build a full GPU-driven native UI foundation; upstream
parity is not a goal and features that don't serve the engine are not ported. Framework (`framework/`, planned;
phases FW-A..FW-I) sits on the engine's public API only. Two tracks: **Engine** (current: W1.5 → Windows gate) then
**Framework**. Engine gate = what the framework vertical slice and proof apps need, qualified on Windows. Plan:
`docs/windows-gate-waves.md` §Direction. Parity percentages below are historical. Name-change follow-up: rename
code identifiers (`gpui_c3_*` crates, binaries, temp paths) as its own step after in-flight branches merge.
**Single DLL (user approved 2026-11-13), Engine track after the rename:** today 7 DLLs (`wgpu_native` + 6 Rust
cdylibs). D1 merge the 6 Rust crates into one → D2 build wgpu from source into it → D3 static-link Rust + C3 engine
into one `ptah.dll` (+ C header; also static-exe option). Measure size/startup/build time per step. Design doc
`docs/architecture/single-dll.md` (pending). Long-term backlog only: port Taffy/text/path to C3 (not scheduled).

Priority: complete the Windows core feature prototype and measured performance
gate, then build the native framework vertical slice. Other OS parity follows;
platform interfaces remain separate now. Current fixed planning estimates are
62% overall and69% Windows. The framework authoring/runtime layers have their
own exit criteria and are not represented by those percentages. See
[Windows and framework gates](docs/windows-framework-gate.md).
T266–T271 now pass the combined optimized Windows/portable runtime gate,
100-frame production workbench checks, hidden two-window lifecycle checks and
Vulkan/D3D12 sprite pixels. This adds native style authoring, image pages,
container/grid geometry and per-window callbacks; visible Windows and memory
qualification remain open. See [feature evidence](docs/validation-windows-feature-wave.md).
T272 shares compatible GPU devices while keeping window resources separate.
Three fresh-process pairs reduce median sampled idle private memory37.63% and
working set26.50%; optimized runtime, hidden ownership and production workbench
checks pass. Memory budgets and device-loss recovery remain open; see
[shared-device evidence](docs/validation-shared-devices.md).
The continuation checkpoint adds bounded GIF/WebP playback, word and shaped
visual caret movement, application-owned UTF-16 input handlers and shared-device
recovery. Its optimized checked Windows/unchecked portable suites and production
workbench checks pass. The next wave adds LF editing, paragraph navigation and an
application-owned notes field; combined verification remains separate. See the
[combined continuation record](docs/validation-windows-continuation.md).
The [framework contract draft](docs/framework-contract-draft.md) now defines
provisional ABI/store/bundle/VM/reload boundaries and a script-free first slice;
it is a reviewable design, not an implemented runtime or frozen API.
2026-11-13 (user): framework authoring revised — no JavaScript, Razor-flavored
markup + native expression language, host code-behind over the C ABI, C++ and C3
hosts first, CSS subset + utility classes. Phases FW-A..FW-I in
[framework-direction.md](docs/architecture/framework-direction.md).

Current execution target:48hours to the same Windows gate (2026-11-14 23:22UTC),
not a promise or permission to mark missing behavior complete. Finish cohesive
implementation packages and batch verification; keep documentation/API bookkeeping
off the critical path.

Latest verified milestones: T151–T154 close the common-context milestone with
construction/background adapters, queued creation observers and associated-window
fallback, and add forced glyph lines. T155–T159 add fractional retained/Atlas text,
retained styled single/multiline services, pooled fragment wrapping/truncation and
prewarm dispatch. T160–T162 add stored-glyph queries, reporting transport and
fractional Element/editor sizing, closing the font-metrics/cache/fallback facade
milestone. T163 connects retained styled/forced glyph rendering with native color
layers. T164-T177 deliver a runnable core-only Windows prototype, PMv2 text density,
native services/lifecycle, styles, motion/springs, paths, overlays and portable
semantic/manual element services. T178-T187 add antialiased paths, retained view
caching, native accessibility services, grid, lifecycle/chrome and reusable UI
testing. T188-T190/T192 deliver retained monitor scaling, typed event listeners, scoped
modal redraw and multiplicative paint opacity. T191/T193/T194 deliver list follow/proportional/focus behavior, committed Element
semantics and copied external file drops. Subsequent verified work adds focus
subscriptions, read-only preferences, hidden-provider checks, cached list/decorations,
typed internal drag, copied pending-key inspection and fixed-Window observation.
T211 now has a scoped numeric/named binding/action/raw/editor consumer and
App-global resolved-key delivery with protected reservations, standalone App
captures and registered synchronous interceptors. Captured binding/raw routes
now survive interceptor and replay focus changes, with current text preference.
Typed modifier-change listeners now bubble on that captured path, with owned
captures and cached-view replay. T218 restores pinned stopped-interceptor raw capture, including propagation
restoration and untouched pending chords. Broader API/native integration stays open.
Detailed remaining API audits and
polish follow functional breadth; full GPUI core/parity remains the goal. See
[remaining text work](docs/text-service-next.md) and the fixed
[progress ledger](docs/port-progress.md): 62% overall / 69% Windows.
The implementation notes below retain their historical milestone sequence.

T228-T232 add automatic Tree/Frame text-cache transactions and retained built-in
paragraph/color preparation, ordered cache usage replay, publication-safe final
capture retirement, and Windows per-glyph emoji classification. Complete optimized
Windows/portable checks pass; see [validation](docs/validation-automatic-window-text.md).
Broader painting formats and native/platform qualification remain open.

T233/T234 add retained styled-wrapped paint-width overrides and fix row-origin
float cancellation across shared wrapped bounds/raster paths. Complete optimized
native/portable suites and36-frame independent SDK/GPU comparisons pass; see
[validation](docs/validation-wrapped-paint-width.md). Windows ClearType coverage
remains; embedded SVG/bitmap glyphs exceed the pinned Windows raster path.

T219 connects scoped Window key consumption to Host native decisions, with saved
acknowledgement retry and acknowledgement-before-retirement ordering. Existing
standalone/prototype dispatch remains explicit; broader T211 closure stays open.

T215 adds the Windows custom-chrome movable option with independent control and
resize behavior. Visible Windows composition remains unqualified;
live qualification remains separate.

T216 connects all five native background requests through Window/Renderer/Host,
with explicit API/surface support, source build gates, premultiplied surface
selection and source-correct white/transparent clears. Fake native and actual
offscreen GPU checks run headlessly. Visible compositor qualification remains
open; initial placement follows in T217.

T217 adds typed startup WindowBounds, maximized/fullscreen creation, hidden
first-show deferral and actual restore-bound queries. Native API implementation
and live platform qualification are tracked separately; see the fixed progress
ledger and [placement evidence](docs/validation-window-placement.md).

Continue the full GPUI core port toward the native C3 framework in
[product direction](docs/product-direction.md). Only the core engine is in scope.
VeryaOS/Lumen and the Vortex launcher/Ember & Ash are distinct design acceptance
targets, with custom typography, vector assets, materials, states and motion.
Helios is read-only reference; no launcher migration is authorized here.

T95 adds filled/stroked paths. T96 adds copied installed font family/face selectors
and matching atlas/editor geometry ([evidence](docs/validation-history.md#validation-t96)).
[Progress](docs/port-progress.md) uses a fixed core checklist.
T97 adds bundled font files and family enumeration with checked source ownership
([evidence](docs/validation-history.md#validation-t97)). T98 adds font/glyph measurements and baseline
helpers ([evidence](docs/validation-history.md#validation-t98)); the text system remains partial.
T99 adds two-stop sRGB/Oklab gradients for scenes/elements/custom paint
([evidence](docs/validation-history.md#validation-t99)); gradient paths/patterns and richer primitives
remain. T100 adds outer/inset shadows with copied frame lists and ancestor-aware
clipping ([evidence](docs/validation-history.md#validation-t100)). T101 adds per-corner fills/gradients/
shadows, asymmetric solid borders and rounded image masks
([evidence](docs/validation-history.md#validation-t101)). T102 adds fitted straight/rounded dashed
borders ([evidence](docs/validation-history.md#validation-t102)). T103 adds actual offscreen GPU
pixel comparisons through the production upload/draw path, including DirectWrite
masks and Lyon holes ([evidence](docs/validation-history.md#validation-t103)). T104 adds explicitly
owned parsed static SVG color/alpha assets and scoped custom sprites, with real
CPU/GPU evidence ([SVG API](docs/svg-assets.md)). T105 adds copied named embedded
sources and typed custom providers with checked load/list scopes
([source API](docs/asset-sources.md)). T106 connects named sources to bounded
parsed/raster SVG caches with independent output leases, invalidation and paired
LRU ([cache API](docs/svg-cache.md)). T107 adds copied OpenType features across
font/atlas/field geometry, with actual original-font GSUB and GPU mask evidence
([feature API](docs/font-features.md)). T112 adds pinned ICU/copied shaped-cluster wrap planning
([evidence](docs/validation-history.md#validation-t112)). T113 adds original-shape mono/font-run wrapped raster
([evidence](docs/validation-history.md#validation-t113)). T114 connects responsive mono/font-run labels
([evidence](docs/validation-history.md#validation-t114)). T115 adds rich wrapping and per-row alignment
([evidence](docs/validation-history.md#validation-t115)). T116 adds LF paragraph geometry and staging
([evidence](docs/validation-history.md#validation-t116)). Next add start/end/middle truncation, then remaining typography/assets,
full Style facade, arbitrary masks and
ordered backdrop blur with solid/reduced-transparency fallbacks. Preserve seams
for the versioned C API, bundle/style tables, typed reactive store, native
expression VM, retained keyed patches and optional QuickJS. Build those as
separate layers over the core engine, without a browser runtime. Performance targets require measured
startup/idle/memory/interaction/frame evidence, including all native dependencies.
The existing Taffy integration and checked ownership remain until evidence
justifies a different backend or simpler public facade. Accessibility/RTL and
other-platform coverage remain in the full core backlog; broad qualification
stays explicit. The current Windows-first sequence supersedes older execution
priorities.

First make a small native app work. The initial vertical slice contains a retained
counter entity, transient layout/paint descriptions, pointer interaction, visible
bitmap labels and a real wgpu-native render pass. This is the starting point for
a GPUI port, not a compatible replacement.

Design ownership before expanding surface area. Typed handles carry checked lease
identity rather than an owning raw pointer. Explicit cloning creates a new lease;
copying a handle aliases its lease. Weak references observe object identity without
keeping it alive. Scoped macros and defer provide deterministic normal-exit cleanup.

T4 replaces the GPU bootstrap bridge with generated raw C3 bindings and a C3
renderer. Forty functions, 99 transitive types and 30 default constructors cover
the current renderer. C/C3 layout/enum and default comparisons protect the ABI;
the pinned backend's known aborting stubs are excluded. Only window/input code
remains in the native C adapter. This completes the renderer-sized migration,
not the full WebGPU API or platform matrix.

GPUI and Kit source reference identities are already recorded in
`docs/port-map.md`. T7 implements the first T5 behavior slice: typed entity stores,
checked read/update contexts, deferred notifications, weak observers and demand
invalidation. The counter updates through a context; a second entity displays
notifications delivered through a weak subscription. This adapts selected GPUI
behavior with explicit C3 cleanup, not a Rust API translation.

T8 adds the explicit built-in element lifecycle: build, layout, prepaint/hit
testing, paint and commit. Exact keyed paths retain identity and local pointer
state across rebuilds/reordering. Failed frames leave previous output intact.
The counter demonstrates swapping buttons while their counts follow their keys.
Layout remains fixed-height columns with bitmap labels.

T9 adds shared paint/hit clipping, keyed vertical scroll state and nested wheel
routing. CPU cropping handles the current solid/bitmap quads without expanding
the GPU interface. The demo contains an inner row list inside an outer scroll
panel; partial rows are both visually clipped and excluded from hidden hits.

T10 replaces poll snapshots with a bounded ordered event batch and typed C3 input
values. The demo rebuilds CPU geometry between events and presents once per poll.
Keyed visible/enabled controls support pointer focus, Tab/Shift+Tab traversal and
Enter/Space release activation with clipped focus outlines. Four keys are mapped;
this is not a text-input or general key-binding implementation.

T11 adds measured rows and columns, pixel/percentage/content dimensions, min/max
constraints, weighted positive free-space growth and alignment/justification.
The demo's keyed add/reset controls share a flexible row. This is a bounded layout
engine for the built-in tree, not Taffy/CSS layout parity.

T12 adds Windows DirectWrite single-line shaping, fallback, measured overhangs and
glyph rasterization through a transactional grayscale atlas. C3 manages the COM
scopes and wgpu texture upload. Native mixed-script/cleanup/atlas checks and GPU
smoke have run; visual review waits for computer availability. Bitmap labels
remain available explicitly. Editing, wrapping and IME remain open.

T13 groups library sources by responsibility and separates example/test entrypoints.
Runtime/window/text/surface contracts isolate Windows implementations; explicit
target selection and capability values prepare macOS/Linux extensions. A test-only
backend runs shared core/UI regressions without native platform/GPU linkage.

T14 adds the portable UTF8 editing model: copied text, checked directional
selection, atomic replacement, logical scalar navigation/deletion and bounded
explicit undo/redo. It is not a text-field widget or grapheme/bidi editor yet.

T15 adds Unicode scalar packets, Win32 UTF16/UTF32 decoding, editing/navigation
keys and focused-model shortcut dispatch. Headless decoder/normalization/model
checks pass; live message-pump/typing review remains pending computer availability.

T16 adds shaping-backed caret positions and text/selection hit testing, with copied
C3 results and checked UTF8/UTF16 offset conversion. This supplies geometry for the
text-field element; native text resources do not escape query scopes.

T17 adds an editable element/controller with clipped caret/selection, committed
shape hit testing, horizontal reveal and visible atlas tiles. The demo retains its
buffer in a typed entity and stages history with entity publication. Headless
component/long-line checks run; live typing/visual review remains pending.

T18 adds an injected typed clipboard service and Windows Unicode adapter, with
Ctrl+C/X/V in the field/controller. Fake-service and fake-OS cleanup checks run
without touching the user's clipboard; real interoperability review is pending.

T19 adds pinned Unicode 17 extended grapheme editing, passing all 766 official
boundary cases. Combining sequences, emoji ZWJ/flag sequences and Indic conjuncts
remain whole during logical movement/deletion. Candidate edits snap merged-cluster
carets before publication. Visual bidi/word navigation and IME remain open.

T20 adds the portable composition value model: isolated preedit, a copied preview,
captured replacement selection/revision, cancellation and one final history edit.
Focused headless checks cover divergence and failure rollback. Native IME events,
field presentation and candidate positioning remain open.

T21 adds owned composition packets and a private scoped Windows IMM query/UTF16
adapter. Fake-IMM cleanup/size/order checks and transactional native normalization
checks run headless. Field presentation/candidate integration follows; live IME
review remains pending.

T22 connects composition transport to keyed focused fields, provisional
text/underline/scalar-caret presentation and one-step final history edits. Focus,
Tab/Escape/resize/click cancellation gate late results. Focused paint/lifecycle
checks and native message/GPU smoke pass. Live basic text-field review ran;
real IME candidate behavior remains pending.

T23 connects committed caret/target settings to scoped Windows cancellation,
context association and first-candidate positioning. Fake-IMM failure/cleanup and
caret/identity/abort checks pass. Basic live editing and focus transitions remain
usable with this adapter active; actual language/IME review is still unverified.

T24 fixes packed sRGB interpretation and makes linear color/sRGB output explicit.
Focused transfer/format checks and GPU smoke pass. Live palette, mixed-script text,
outer/nested scrolling and clipping review ran with the corrected colors.

T25 expands named keyboard packets to 80 keys plus Super, separate from text,
with centralized validation and Windows system-key delivery. Focused raw/typed
mapping, modifier, native Alt+Q and default Alt+F4 regression checks pass.

T26 adds committed keyed action listeners and checked capture/bubble routes,
with explicit propagation and default bubble stop. Safe/unchecked route/identity/
transaction checks pass, and the demo's button actions work through the router
in live click/keyboard/reorder review.

T27 adds copied versioned command maps, committed context tags, nearest-scope
matching, repeat policy and checked match-to-action handoff. Conservative text/
composition gates preserve typing. Scoped Ctrl+I/F5 behavior and normal text undo
were reviewed live; focused safe/unchecked context/capacity/staleness checks pass.

T28 adds opt-in scaled main-axis shrinking with min/zero freezing and explicit
overflow. Focused safe/unchecked row/column/percent/content/scroll checks pass.
The demo's bounded flexible controls also worked in a narrowed live window.

T29 records the pinned module/behavior inventory and explicit remaining scope.
T30 adds row/column wrapping, independent line flex/justify/cross alignment and
content cross measurement. Focused safe/unchecked/native/GPU checks pass; live
resize, wrapped clicks, reorder and restoration to a wide row were reviewed.
T31 propagates responsive wrapping measurements through intervening content
ancestors, with bounded reconciliation. Nested/transposed/deep resize geometry,
final hit/paint/scroll and grow/percentage isolation checks pass in both modes.
T32 adds analytically covered rounded fills, inward borders and curved focus
outlines through portable quad values. Focused shape/clip/rollback and native/GPU
checks pass; live mouse/keyboard/scroll review ran with the styled controls.
T33 adds relative offsets and absolute edge anchors, with out-of-flow flex/content
exclusion and constrained opposing-edge sizing. Focused safe/unchecked/native/GPU
checks pass; the demo's counter badge stayed anchored during live resize.
T34 adds copied decoded RGBA image resources with explicit checked ownership,
frame atlas admission, contain/cover/stretch and a private sRGB GPU texture.
Focused ownership/crop/transaction and native/GPU checks pass; live color/alpha,
update retention and partial scroll clipping were reviewed. File decode/SVG and
longer-lived asset caching remain open.
T35 adds bounded QOI byte decoding through the pinned standard-library codec,
with independent packet fixtures and an initial-repeat palette compatibility
step. Portable/native safe/unchecked and decoded-image GPU smoke checks pass.
T36 adds selected Windows WIC PNG/JPEG decoding behind C3 values, with 66 SDK facts,
35 original fixtures and scoped failure/apartment checks. Safe/unchecked/native/
GPU and live embedded-PNG review pass; broader profiles, animation, providers and
other OS codecs remain.
T37 adds per-item cross alignment, including content-size stretch constraints and
natural wrapped-line extents. Portable/native safe/unchecked geometry and frame
rollback checks pass, along with native input and three-frame GPU smoke.
T38 begins Kit with copied light/dark/custom theme values and a scoped label
Button: five variants, four sizes, controlled selected/disabled styles and
centered static text. Safe/unchecked/native/GPU checks pass; live Add, Tab/Enter
Reset and keyed reorder review ran. The Button module and broader Kit remain
incomplete, including icons, loading, tooltips and accessibility integration.
T39 adds copied key sequences and a portable resolver with scope-pinned prefixes,
ambiguous exact fallbacks, explicit deadlines and ordered unmatched-key replay.
Focused checked/unchecked tests run without native event integration; Windows
deadline wakeup, tree lifecycle and key/text correlation are the next work.
T40 adds finite/indefinite native poll intervals and a resolver deadline-to-wait
query. Private fake-wait checks, real idle/queued/new message wakeups and GPU smoke
run; tree chord lifecycle/replay and native key/text correlation still follow.
T41 connects nontext chord sequences to committed focus/context and action routes.
Full down/up/repeat packets replay in order before the current event is retried;
ordinary frame commits retain a matching prefix, while lifecycle changes retire
it. Checked/unchecked/native/GPU checks pass. Live combined Ctrl+K/R reset,
idle timeout swap, focused-editor commands and ordinary typing/undo ran.
Printable native key/text correlation and broader keymap compatibility remain.
T42 adds a nonmutating copied key-text preview and typed native decision ticket.
Native polling pauses before translating a known key; C3 explicitly consumes or
passes it, so unrelated text never needs heuristic suppression. Focused safe/
unchecked, native queue, GPU and live typing/undo/chord regressions pass. The
printable tree consumer/replay path still needs to carry the copied preview.

T43 connects per-stroke native previews to printable chord admission, ordered copied
literal replay and default editor/history dispatch. Caller-owned result storage
and heap staging avoid large value-return stack amplification. Portable/native
checked/unchecked headless regressions pass, including text/composition-start
ordering and character-preferred default dispatch. Live integration and GPU review
of this increment remain pending; T42's earlier evidence does not cover it.
T44 adds copied named key contexts and a predicate parser/evaluator with all seven
predicate forms, Unicode17 identifier/whitespace properties and memoized scoped
ancestor/negation semantics. Portable/native headless checked/unchecked tests pass.
T45 connects them to copied BUILD-phase context admission, atomic frame publication,
compact condition-map resolution and checked named command routes. Full map/scope
snapshots retire pending shortcuts on relevant changes; numeric scopes and literal
replay remain supported. Portable/native headless checked/unchecked checks pass,
including maximum context/packet capacity. Live/GPU review remains pending.

T46 adds opt-in layered runtime registrations: deepest unconditional depth,
ordered exact candidates, source-sensitive no-action, targeted unbind and separate
pending registration precedence. Ordered chords can continue across contexts;
legacy scope pinning remains available. Checked candidate iteration and owned
unhandled command input prevent swallowing text when no action handles a binding.
Portable/native headless checked/unchecked suites pass; live/GPU review remains.

T47 adds copied binding inspection: structural context coverage, stored/current
shortcut visibility, highest display binding and possible next sequences. Focused
tree queries use committed context and agree with executed action routing without
advancing pending input. Portable/native headless checked/unchecked checks pass.
This does not complete keymap parsing, keyboard layout equivalence or timing parity.

T48 adds copied logical keystroke parsing/formatting, OS-sensitive aliases,
explicit named conversion and text registration. The typed set grows to 116 names,
with private Windows OEM/numpad mapping, distinct Numpad Enter and Function default
command guards. The named modifier matrix has 3,668 successful round trips and 44
explicitly rejected ambiguous forms. Portable/native headless checked/unchecked
checks pass. Logical character/layout equivalence and standalone modifiers remain.

T49 adds copied layout snapshots, private read-only Windows capture and explicit
current/US-equivalent logical binding registration. Original per-stroke evidence
flows through pending/fallback commands and both checked route paths. Full map
snapshots reject stale layout authority; failed capture can suspend/re-enable
logical registrations. Normalized controls, inspection/display metadata, owned
replay and explicit layout notification/controller cancellation have focused
headless checks. A read-only host capture and 1,344 synthetic mapper cases run.
Live layout/IME/GPU integration review, friendly names and TSF profiles remain.

T50 adds copied modifier/Caps changes, baseline sync, clean-release recognition,
contextual commands, interception and copied retries. Needed/always timeout policy
and copied status distinguish untimed/running/paused input. Checked typed entities
own pauses; final-release watches record app-clock time without retaining the
entity or storing tree callbacks. Staged resume preserves timing and watcher
capacity on failure; map/focus/cancel/close retire ownership. Portable/native
headless checked/unchecked tests pass. Live modifier/system/IME/GPU review remains.

T51 adds typed per-app globals, checked value scopes and explicit owned-service
adopt/clone/take/erase. Coalesced notifications target weak entities; clear and
shutdown dispose services in reverse publication order. Capacity/borrow rollback,
stale scope, observer generation and app-dependent service checks pass in portable
and Windows headless checked/unchecked builds. The counter reads its theme from
the app global. Concrete native services and live/GPU review remain separate.

T52 adds typed distinct emitted events with copied values or explicitly adopted
owned payloads. Weak subscriptions deliver checked target scopes in registration
order; payload views expire before disposal. A shared FIFO journal now interleaves
entity/global notifications and events, preserving first-enqueue positions for
coalesced changes. Portable/Windows headless checked/unchecked and seven intended
compile-time rejections pass. The counter compiles with an event metrics consumer;
new live/GPU review and window-bound callback/executor parity remain unverified.

T53 adds explicitly owned resource-bearing entity state. Store/context adoption
clears the source after admission; scoped clone/take_state and typed adapters
replace generic copying for disposable types. Final lease/scope-pin release
disposes state once. Storage/lease/notification exhaustion, replacement failure,
fault exits and cleanup guards pass portable/Windows headless checked/unchecked
checks, alongside nine intended compile-time rejections. The demo image is now
owned by an entity; new live/GPU review remains pending.

T54 adds typed entity reservations and checked construction identity scopes.
Identity exists before state; explicit value/owned insertion consumes the
reservation without another object/lease allocation. Failed builders retain
caller ownership; cancelled future handles reject state access. Weak self
construction, lifetime watches and full storage/lease/scope admission pass
portable/Windows headless checked/unchecked checks with ten compile-time
rejections. The counter builds through this API; new live/GPU review remains.

T55 adds one-shot typed deferred app/entity callbacks with copied or explicitly
adopted captures, weak target contexts, checked capture views, cancellation and
copied status. They share FIFO effect order; callback faults clean up and permit
the remaining batch. Cancelled future targets and stale scoped cancellation have
focused regressions. Portable/Windows headless checked/unchecked and twelve
compile-time rejections pass. The demo's metrics initialization is deferred;
full executors/futures/timers and live/GPU review remain separate.

T56 adds typed foreground deadlines/delays and waiting timer status/reset/cancel
through the deferred registry. Waiting timers do not manufacture ready work;
flush appends due callbacks by deadline/registration order. App wait calculation
combines timers with chord/native limits and preserves finite sentinel bounds.
Injected-clock no-early/ordering/ownership/failure checks pass portable/Windows
headless checked/unchecked with thirteen compile-time rejections. The demo builds
with timed weak-target metrics initialization and wait composition; live native
wakeup/GPU review and full task/future executors remain open.

T57 adds cooperative foreground tasks with typed poll state/results, explicit
task leases/cancellation/detach, checked poll and result scopes, coalesced wakes,
timer suspension and bounded task dependencies. Result scopes pin ownership;
ready output is copied/cloned/taken explicitly. Fault/cancellation dispose state
and staged output while retaining observable terminal status. Portable/Windows
headless checked/unchecked and eighteen compile-time rejections pass. The demo
builds with task-based metrics initialization. Background execution, cross-thread
handoff, full scheduling/context parity and new live/GPU review remain open.

T58 adds real bounded background CPU jobs, explicit owned input/results and
checked delivery into foreground tasks. Worker completion sets a private signal;
the app pumps it on its owning thread and desktop polling includes it beside
native input. Cancellation preserves running job storage, and shutdown joins
workers before cleanup. Portable/Windows headless checked/unchecked and 21
compile-time rejections pass. The demo builds with a worker-backed metrics task;
background futures/priorities, full scheduler contexts and live/GPU review remain.

T59 adds resumable background futures with per-poll checked contexts and weak
cross-thread wakes. Pending releases the worker; repeated wakes coalesce and
polls never overlap. A bounded process-lifetime directory retires weak authority
before engine shutdown, permitting late wake rejection after app memory is freed.
Owned state clone/replacement has checked reentrancy guards. Portable/Windows
headless checked/unchecked and 23 compile-time rejections pass. The demo builds
with a background future; background timers/priorities/dedicated sessions, broader
scheduler contexts and live/GPU review remain.

T60 adds checked background deadline/delay wakes, copied sleep status and timer
cancellation through an independent lazy dispatcher. Sleeping futures occupy no
pool worker; the nearest-deadline condition wait is interrupted by replacement,
cancellation and shutdown. Clock/queue faults preserve live payloads and become
retained task errors. First work admission starts the configured worker width to
avoid the observed lazy-pool startup stall. Portable/Windows headless checked/
unchecked and 23 compile-time rejections pass; the timer-backed demo builds.
Priorities, dedicated sessions, broader scheduling/context APIs and live/GPU
review remain open.

T61 adds typed HIGH/MEDIUM/LOW priorities, MEDIUM default, engine-owned bounded
FIFO ready lanes and deterministic 6:3:1 weighted dispatch. Two pool drainers
select checked slot/generation entries; queued/claimed cancellation retains
payloads until worker retirement. Priorities persist across self/external/timer
wakes. Portable/Windows headless checked/unchecked live gated selection,
low-priority progress, rollback/lifetime and 23 compile-time rejections pass.
The low-priority metrics demo builds; dedicated/realtime sessions, broader
scheduler/context facades and live/GPU review remain open.

T62 adds explicit dedicated-session owner leases and real persistent native
threads. Typed CPU/future jobs use checked FIFO session queues; self/external/
timer polls retain affinity and normal task results. Last release/cancel joins
after cancelling pending work; job references pin session storage during input
cleanup, and ready results survive closure. Portable/Windows headless checked/
unchecked affinity/TLS/FIFO/ownership and 25 compile-time rejections pass.
Managed session-local resources, realtime/audio and broader scheduler/context
facades remain open; no live/GPU review is added.

T63 adds typed managed session initialization and local state, with retained
resources created/disposed on the dedicated thread. Synchronous startup publishes
an owner only after initialization; failure joins partial-local cleanup and
preserves caller seed ownership. Per-poll local contexts check TLS/type/generation
and support explicit clone/take/adopt with reentrancy guards. Native startup now
reserves scope generation even on initializer failure. Portable/Windows headless
checked/unchecked and 31 compile-time rejections pass. Realtime/device policy,
broader task/context facades and live/GPU review remain open.

T64 adds typed delayed task rendezvous with a checked one-shot producer Sender.
A real producer thread can transfer an opaque Task handle without reading the
app task registry; the app pump validates its type/lease and forwards its result
or failure. Receiver cancel/detach disposition survives late delivery; explicit
sender ownership blocks transport teardown. Portable/Windows headless checked/
unchecked delivery, ownership, cycle/capacity/reuse and shutdown checks pass;
the existing 31 compile-time rejections remain. Broader scheduler/context APIs
and live/GPU review remain open.

T65 adds reversed row/column placement while retaining declaration-order sizing,
wrap membership, painting and focus. Flow-relative justification works with
resolved flex sizes; relative/absolute positioning keeps its physical semantics.
Reversed-column leading overflow now has a signed scroll minimum and shares
transactional keyed offset retention, clamping and nested residual routing.
Portable/Windows headless checked/unchecked geometry/input/scroll checks and the
existing 31 compile-time rejections pass. RTL, wrap-reverse, margins/grid and
broader flexbox behavior remain; live/GPU review is not added.

T66 adds wrap-reverse line placement independent of main reversal. Physical
cross start/end and flex-relative start/end are distinct; constrained stretch
uses flex-start fallback. Explicit no_wrap clears line state. Source-order line
sizing, intrinsic propagation, absolute positioning, paint/focus order and keyed
identity remain intact. Reversed row wrapping now exposes signed leading scroll
range through the existing transactional/nested model. Portable/Windows headless
checked/unchecked geometry/input/scroll and 31 compile-time rejections pass.
RTL, align-content, margins/grid and full flex sizing remain; no live/GPU review
is added.

T67 adds opt-in wrapped-line distribution through align_content. Physical/flex
edges, center, stretch and between/around/evenly spacing use remaining cross
space after natural extents and explicit gaps. Line stretch precedes constrained
content-only item stretch; allocated free space stays out of intrinsic sizes.
Default placement, independent reverse axes and source-order paint/focus remain.
Portable/Windows headless checked/unchecked both-axis/fractional/edge/rollback/
scroll checks and 31 compile-time rejections pass. Margins/grid, RTL, broader
flex sizing and live/GPU review remain open.

T68 adds typed physical margin edges with signed pixel/percentage and auto
values. Outer sizes participate in intrinsic/flex/wrap/line planning; auto edges
resolve after flex sizing and before alignment. Constrained cross stretch,
reverse/relative/absolute placement and signed scroll envelopes retain explicit
border versus margin geometry. Margin space is neither painted nor interactive.
Portable/Windows headless checked/unchecked geometry/input/rollback and 31
compile-time rejections pass. Grid, writing modes/RTL, broader flex/containing-
block behavior and live/GPU review remain open.

T69 adds independent horizontal/vertical scroll modes, signed x ranges and
componentwise diagonal requests. Nested routing stages both axes before
publication, passes disabled/saturated residuals independently and retains keyed
clamp/rollback behavior. Cumulative x/y translation drives common clips, images,
text/caret/IME target values, focus and hits. A new appended horizontal-wheel
kind preserves packet layout and prior IDs; the private Windows conversion
helper runs with fake APIs. Portable/Windows headless checked/unchecked routing,
visual data, native shaping/normalization and 31 compile-time rejections pass.
Real wheel/gesture/touch, scroll handles, live/GPU and broad qualification remain.

T70 adds App-bound scroll registries and explicit owner/weak handles. Frame and
binding pins preserve lifetime across external release, abort, omission and tree
close. Prebind offset/top/bottom/index requests and keyed nested reveal apply
inner-to-outer during prepaint; snapshots/request consumption publish only on
commit. Handle-owned position survives rebinding. Copied geometry rejects stale
layout; logical offsets remain queryable. Portable/Windows headless checked/
unchecked ownership/capacity/geometry/DirectWrite tests and 32 compile-time
rejections pass. Visible/logical index helpers, virtualized lists, scrollbars,
gesture policy and live/GPU review remain open.

T71 adds physical edge-item queries, strict local visible indices and signed
logical anchors on both axes. Bounded scans support reverse/unsorted/overlapping
children with deterministic gap/tie rules. Caller-slice capacity failure is
atomic. Queued anchor restoration preserves index-relative edge positions across
fresh layout changes, with commit-only consumption, missing-index retention and
range clamps. Portable/Windows headless checked/unchecked geometry/runtime guards
and 32 compile-time rejections pass. Virtualized lists, scrollbars, gesture policy
and live/GPU qualification remain open.

T72 adds fixed-height uniform lists with actual viewport-driven row construction,
flipped physical order and overscan. Existing owned handles provide full logical
count/index/anchor operations, while row wrappers retain keyed index identity.
Double subtraction and local row placement preserve fractional viewport geometry
far down large lists. Nested lists, queued reveal, resize, failed callbacks and
aborted frames have focused headless evidence. Prototype node/text/depth limits
still apply to materialized content. Representative measurement, variable heights,
decorations, richer sizing/width modes, scrollbars and broad/live qualification remain.

T73 adds representative row measurement at the assigned content width. A shared
builder first lays out one clamped sample index in an isolated temporary frame,
then constructs actual visible rows with the measured height. Empty lists skip
the builder. Samples use separate node/text/image capacity and validate nested
scroll handles without acquiring binding pins or consuming requests. Explicit
measure-before-materialize scopes support coupled intrinsic/flex viewports;
stale dimensions reject before publication. Responsive wrap, natural image sizing,
native DirectWrite text, capacity boundaries and failed/aborted measurement have
headless checked/unchecked evidence. Richer list sizing/width modes, decorations,
variable heights and live/broad qualification remain.

T74 adds typed fit-list/unconstrained width options. The isolated representative
pass can measure natural width, including intrinsic percentage-row content, then
lay out at max(viewport, natural, explicit minimum). All rows share that width;
the uniform container exposes horizontal range, translated full-model geometry,
item/key reveal and edge anchors. Intrinsic image sizing can determine list width;
actual DirectWrite width also has native CPU evidence. Nested keyed reveal,
diagonal residual routing, horizontal wheel events and aborted mode/width changes
have headless checked/unchecked checks. Full MaxContent/Infer/Auto sizing parity,
decorations, variable heights and live/broad qualification remain.

T75 adds uniform Auto/Infer sizing. Auto is now the pinned upstream default and
uses styles/parent allocation without item-derived intrinsic box dimensions.
Infer supplies model height and representative natural width, caps content height
to assigned available space, and preserves explicit lengths/min-max/flex/stretch/
anchor precedence. Intrinsic cross measurement stays unbounded until placement.
One sample graph can be laid out repeatedly in a bounded width/height reconciliation
loop; its callback still runs once. Existing content-sized fixtures now request
Infer explicitly. Geometry, responsive wrapping, ownership and aborted sizing
changes have portable/Windows headless checked/unchecked evidence. Full Taffy
sizing parity, decorations, variable heights and live/broad qualification remain.

T76 adds declared keyed uniform-list decoration roots. After model prepaint, a
scoped builder receives the resolved logical visible range and viewport-local
row geometry; empty models skip it. Ordinary elements, including nested scrollers
and virtual lists, clip to the content viewport and paint/hit after rows without
changing model extent/count. Incremental prepaint preserves issued IDs and reserves
pending old decoration subtrees; omitted keys retire and failed scopes cannot
publish. Deferred keyed reveal handles decorations without moving their owner's
model offset. Pointer/paint, image/text atlas, nested ownership, capacity and
rollback checks pass headlessly in both optimized modes. Retained trait/entity
facades, variable-height lists and live/broad qualification remain.

T77 adds vertical-only uniform scroll requests with nearest/top/center/bottom,
strict/non-strict behavior and offsets measured in rows. Evaluation uses current
keyed position, fresh measured height and flipped logical-to-physical mapping.
The pinned leading-margin eligibility and bottom-placement rules remain explicit.
Prebind/future targets, latest-request replacement and checked nonuniform mismatch
handling reuse owned handles; requests publish only on commit. Callback/capacity
failure, measured-height change, input between queue/render and incremental
decoration prepaint have headless checked/unchecked evidence. Flipped viewport
transition policy, variable heights and full facade/live qualification remain.

T78 adds flipped uniform viewport lifecycle. Without prior uniform history, a
flipped list seeds the physical maximum so the logical beginning is visible.
Direction changes reflect current live y using the previous committed content/
viewport sizes, then clamp to fresh layout; queued requests evaluate afterward.
Logical span, retained IDs/focus and partial edges have focused checks. History
publishes only at commit and survives omission/tree close/regular binding; empty
commits count as history, and unchanged direction does not invent tail following.
Measured/fixed/capacity/decoration failure, rebinding and large-offset rounding
pass portable/Windows headless checked/unchecked checks. Variable-height lists,
retained facades and live/broad qualification remain.

T79 starts the variable-height list foundation with an App-bound owned measurement
index. It stores copied dimensions and distinguishes unknown, hinted and measured
rows; splice retains surviving identities and reset allocates fresh identities.
Range remeasurement preserves size hints. Bounded sum-index queries provide
summaries, prefixes and half-open double pixel lookup, including zero-height rows.
Edits publish atomically and invalidate the App; invalid dimensions, capacity,
identity/revision exhaustion and unrepresentable height sums preserve old state.
Portable/Windows headless checked/unchecked checks include an independent edit
reference, fractional/subnormal geometry and the generic resource-copy rejection.
Variable-row frame integration, measurement scheduling, logical scroll anchors,
follow-tail and focus retention remain; this is an index, not a complete list.

T80 connects known/hinted variable-height models to frames. Cached or shared
sample/visible builders materialize the viewport plus pixel overdraw. Fresh
measurements reconcile coverage and natural width; width/mode changes retain
offscreen hints while invalidating measurement flags. Model-local row IDs sit
under a model namespace, so insertion/removal preserves surviving visible
identity/focus without allowing another model's IDs to acquire old authority.
Logical anchor seeding follows surviving rows and starts at replacement rows
when the anchor is removed; reset returns to the start. Full-model queries and
queued offsets/index/anchors/keyed reveal use prefix geometry and shared nested
scrolling. Private frame pins/candidates publish cache, copied geometry, requests
and scene together; abort/callback/capacity/precision failures preserve prior
state. Portable/Windows headless checked/unchecked checks pass. Unknown-height
discovery, proportional remeasurement anchors, bottom alignment/follow-tail,
offscreen focused-row retention, callbacks/scrollbars and full facade remain.

T81 adds unknown-height discovery to the measured variable-row builder. Logical
viewport/target/end walks measure actual rows, backfill near the end and discover
an adjacent positive row at each frontier. No uniform hints are fabricated.
Explicit ALL mode measures the entire bounded model; default VISIBLE leaves
unvisited rows unknown. Physical targets discover their required prefix, while
logical jumps sample distant rows directly. Unknown counts and estimated extent
are public metadata; bounds across unknown gaps reject. Nearest requests use
fresh target sizes/known intervening heights and preserve keyed neighbors for
exact descendant alignment. Zero/Infer viewport, real zero-height discovery,
sample budgets and failed/aborted frames have portable/Windows headless checked/
unchecked evidence. Partial models still scroll within currently known pixel
extent; exact motion/endpoint routing through undiscovered frontiers, follow-tail,
readiness/measurement scheduling refinements and full facade behavior remain.

T82 adds scoped variable-row measurement readiness and ALL cache scheduling.
Builders can declare ready once per row; false keeps a known size hint with
measured=false, including zero-height placeholders. Selected unfinished rows retry
on later frames, and contradictory actual declarations reject transactionally.
ALL mode reuses completed offscreen dimensions at the same width, samples visible
rows afresh, and retries invalidated/unfinished rows. Width/mode, splice/reset and
explicit remeasurement invalidate the appropriate cache. Provisional pass metadata
tracks latest fresh readiness at the current width, separately from whole-model
estimated extent. Scope/thread guards, no repeated invalidation for an unchanged
provisional frame, cache callback counts and fault/abort/mismatch rollback pass
portable/Windows headless checked/unchecked checks. Provisional anchor/end-request
settling, retained readiness callback facade, undiscovered-frontier input policy,
follow-tail/offscreen focus and full facade behavior remain.

T83 retains provisional logical anchor identity/within offset separately from
temporary pixel geometry. Unfinished viewports skip premature backfill; zero-size
hints preserve intent and later ready measurements settle it. End requests fill
with hints and stay pending until their required viewport is ready. Compatible
rebind/cached frames preserve intent; reset/removal retire it. Actual vertical
motion cancels matching old pending requests, while horizontal motion and newer
explicit requests survive. Exact keyed alignment covers enough neighboring height
after a tall row settles. Range/metadata/model/request/scene rollback passes
portable/Windows headless checked/unchecked checks. Follow-tail, proportional
anchors and full facade/input/platform qualification remain.

## Accepted faster-completion approach

Finish Windows GPUI core coverage first while keeping portable contracts. Kit
expansion is outside current scope except justified reuse for the supplied product
targets. New macOS/Linux implementation follows shared-core usefulness and remains
part of the full GPUI core objective. After T83, prioritize a pinned public
API/behavior audit and evaluate reusing Taffy through a private C ABI before
expanding the custom layout engine. Then cover custom elements/views, rich text/
drawing, multi-window lifecycle, native services and accessibility. Do not keep
deepening lists while these larger systems remain missing. Preserve required
ownership/runtime checks, use focused checks while building a slice, and run the
full headless checks at completed milestones. Broad qualification still follows
useful functional coverage. The earlier percentage is a rough planning estimate,
not audited API coverage; use the audit for subsequent completion reporting.

T84 now records the first pinned root/Element/View/layout contract audit in
[API audit](docs/api-audit.md), with unenumerated transitive exports explicit.
The isolated C3/private-Rust bridge executes exact Taffy 0.15.0 flex/grid/intrinsic
layout and rejected-packet checks. Proceed with its private production adapter:
typed layout ownership/IDs, full existing-style mapping, dynamic measurement and
device-pixel behavior, then frame/list reconciliation and rollback integration.
Production still uses the existing layout path until those checks support a
switch. Custom elements/views and window dependency tracking follow this boundary;
rich text/drawing, multi-window services and accessibility remain breadth priorities.
T85 adds shared typed measurement/space values and executes dynamic C3 callback
routing through Taffy, including known/definite/min/max-content constraints,
wrapped geometry, original faults and invalid-result rollback. This establishes
the measurement boundary; full style/DPI conversion, layout ownership and
production frame/text/list integration remain next.
T86 now adds the production `ui::layout` engine with App-bound explicit leases,
owner/epoch checked LayoutIds, atomic forest/style admission, root auto fill,
busy guards and transactional parent-relative/absolute geometry. The Windows
target selects a private Taffy adapter from `src/layout/taffy`, with the pinned
shared kernel under `native/layout`; normal builds are offline. Real flex/grid/
intrinsic/measured CPU geometry and ownership/fault checks pass in checked and
unchecked builds. The existing element-frame path is still active. Next complete
the current Element style mapping and GPUI device-pixel behavior, then connect
text/image measurement and frame/list rollback before selecting that engine for
element frames. This is partial core layout coverage, not full GPUI parity.
T87 adds all layout fields consumed by the pinned GPUI Taffy adapter within
declared grid bounds, plus copied Element translation and the authored/stroke,
measurement-ceiling and final absolute-edge device-pixel pipeline. Native
percent/min/max/rem/basis/aspect, margins/insets, wrap/alignment, per-edge metrics,
overflow gutters and grid placement have independent geometry checks at 1x,
1.25x and 1.5x. An oversized-padding regression corrected the older nonnegative
available-space assumption; signed finite constraints now reach measurement
while known/results stay nonnegative.
T88 replaces the default element-frame solver with checked Taffy at 1x. Text/image
preflight, mixed-content containers, inferred/Auto list viewports, materialized
row/decorative subtrees and natural-width samples share that engine. Commit-only
scene/input/model publication and explicit engine cleanup remain. Prototype
overflow/containing-block/fractional expectations are reconciled to pinned native
behavior; there is no custom fallback. T89 adds typed custom leaf request/measurement/prepaint/paint callbacks with
separate owned phase states, checked ephemeral contexts, scoped clipped drawing
and reverse disposal on commit/abort/fault. Native list samples and incremental
decorations retain one request per node and final-geometry prepaint.
T90 adds consumed stateless components and explicitly leased typed entity-backed
views, checked nested subtree builders and exact type/entity namespace boundaries.
Model replacement/omission cannot reuse old control identity; renderer faults
preserve committed UI and release model scopes. Custom child graphs, dynamic
AnyElement and retained entity/window dependencies remain next.
T91 adds checked AnyView/AnyWeakView type erasure, heterogeneous mounts, type/entity
metadata and consuming/nonconsuming typed downcasts. Weak controls own metadata
without extending model lifetime, including recreation after erased strong
retirement. Dynamic element phase/child graphs and retained Window dependencies
remain; cached reactive views are not claimed.
T92 adds prepared AnyElement collections spanning built-ins, custom payloads,
components and typed/erased views, with copied snapshots, checked typed mutation
scopes and one-shot attachment. Custom request callbacks now build native child
graphs through scoped builders. Reverse phase cleanup, retry/admission failure,
renderer rollback and runtime ownership guards have headless evidence. Manual
AnyElement phase/root APIs and retained Window/dependency integration remain.
T93 adds retained shared window identities owning root views and independent CPU
trees, typed read/update/replacement/removal and committed entity/global read
dependencies. Matching changes redraw only dependent windows; failed renders
preserve scene/dependencies. This shared lifecycle does not open native windows.
Connect it next to desktop renderer ownership and the native multi-window pump,
then complete Window/AppContext breadth and retained view-cache behavior.
T94 adds desktop Host renderer ownership, fair routed batches, explicit key/IME
delivery, resize and pending-presentation retries. Native adapter fake queue
regressions fix foreign-window key translation and post-destroy null-filter
draining. A two-window example compiles; live multi-window/GPU behavior is unrun.
Next expand Window/AppContext services, DPI and retained per-view caches while
keeping rich text/drawing and accessibility as breadth priorities.
T95 adds copied C3 path builders, immutable meshes and private pinned Lyon
fill/stroke/curve/transform tessellation. Ordered clipped scene/custom painting
uses triangle instances with checked capacity and rollback. Geometry, CPU edge
ownership, optimized lifetime checks and the real pipeline on a headless GPU
device pass. Edges remain binary; smooth antialiasing, SVG arcs/dashes and full
canvas/material APIs remain. The supplied product targets now prioritize fonts,
vector assets, gradients/shadows and ordered backdrop blur/fallbacks above any
generic Kit catalog. See [T95 evidence](docs/validation-history.md#validation-t95).
Live DPI/rendering qualification is unrun.
The first label Button/theme from T38 remains a partial historical Kit slice;
further Kit work requires a concrete framework/POC need under the user's latest scope.

Windows x64 comes first because it is executable here. Add Metal/macOS and
Vulkan/Linux adapters next; do not infer support from a portable renderer alone.
Broad tests, accessibility/IME, performance and release engineering follow useful
behavior. Keep a few ownership checks early because they define the public API.

## Remaining completion areas

T108 adds shared-layout mixed-font/feature ranges for static labels and matching
atlas/caret/hit/selection queries, with copied frame/erased descriptions and native
source pins ([run API](docs/font-runs.md)). T109 adds copied per-run foreground,
background and solid underline/strike, native effect masks/line metrics and atomic
layered atlas/Scene/Frame paint ([styled API](docs/styled-text.md)). Actual CPU/GPU
evidence earns TEXT-04, bringing the fixed estimate to 50% overall / 56% Windows.
Wavy/ink exclusions, full inherited TextStyle, wrapping/truncation, color glyphs, richer
text services and broad qualification remain.

This summary contains 12 work streams, each with multiple features. The pinned
[port inventory](docs/port-inventory.md) now lists 30 core behavior families and
records 46 GPUI root module declarations plus 70 public Kit component modules.
Those module counts are not feature or completed-port counts; a line-by-line
API audit remains open.

| Area | Current position |
|---|---|
| Text fields and editing | Model/history, widget/caret/selection, clipboard and logical graphemes have focused checks; basic live review done; word/visual-bidi behavior and broader qualification remain |
| Keyboard/shortcuts/actions | 117 typed named keys (four native modifier state bits; hardware Fn unclaimed), contextual maps/action routes, nontext chords and native key preview/decision protocol checked; printable replay/admission headless checks pass, live review pending; named context conditions integrated with headless checks; layered runtime source/disabled precedence checked headlessly; inspection/current shortcut labels checked headlessly; logical parsing/named conversion checked headlessly; logical layout integration and standalone recognition/needed-timeout policy checked headlessly; owner-scoped pause/final-release resume checked headlessly; live layout/modifier review and broader input APIs remain |
| IME | Owned Windows transport, provisional field/controller and candidate/focus adapter checked; real IME/language/TSF review remains |
| Advanced layout | Checked Taffy is default for frame text/image/list layout at 1x; rich Style/grid/device conversion has standalone CPU evidence; custom element/Style refinement facade, window DPI and broader qualification remain |
| Rich drawing | Quads/text, per-corner shapes, solid/dashed asymmetric borders, gradients/shadows, RGBA/QOI/Windows decode, pinned Lyon paths and parsed static SVG color/alpha icons execute; offscreen GPU pixel fixtures pass; path edge antialiasing, named SVG providers/caches/paging, fuller primitive/Style surfaces, ordered blur and arbitrary masks remain |
| Windows and multi-window lifecycle | Retained typed roots/dependencies and desktop Host ownership/routing have headless CPU/fake-transport evidence; two-window example compiled, live multi-window/GPU and broader Window facade/DPI remain |
| Async/resources/invalidation | Typed value/resource entities/reservations, globals/services, events, deferred/timed callbacks, foreground tasks/results/dependencies, background CPU jobs/future polling, independent timers, weighted priorities, dedicated workers with managed session-local resources, delayed task rendezvous and weak cross-thread wakes with checked app-thread delivery implemented; realtime/device policy, broader task/scheduler/context APIs and dependency invalidation remain |
| Kit controls/themes | Historical label Button/theme slice retained; general Kit expansion excluded unless a specific framework/POC requirement justifies reuse |
| Accessibility | Native accessibility tree/actions/focus remain |
| macOS | Architecture seam defined; native adapter/qualification remain |
| Linux | Architecture seam defined; native adapter/qualification remain |
| Broad qualification/release | Focused regressions only; broad correctness/performance/platform/release work deferred |

T110 adds copied pixel line height across static/rich text and editors, plus
original signed tracking for the product targets. Actual native glyph coverage,
geometry/options/cache/cleanup and GPU fixtures pass ([API](docs/line-options.md)).
Remaining decoration and full TextStyle controls keep TEXT-06 partial; the fixed
estimate stays 50% overall / 56% Windows.

T111 adds selected GPUI analytic wavy underlines, source 1x snapping and explicit
phase-preserving exclusion spans, including mixed-font rich continuity and custom
painting ([API](docs/underlines.md)). Accumulated line-height/decoration controls
earn TEXT-06: 51% overall / 57% Windows. Full inherited/retained/wrapped text,
Window/handler/DPI facades, automatic ink discovery and broad qualification remain.

T117 adds single-line Start/End/Middle/custom-affix copied truncation output and
font/style remapping with an honest native shaped-fit guard and scoped isolated
measurements ([API](docs/truncation.md)). Native/pure failure and lifetime checks
execute without atlas publication. Multiline/clamp/responsive integration keeps
TEXT-05 unearned; the estimate remains 51% overall / 57% Windows.

T118 adds copied wrapped/LF truncation output, ICU last-line word/newline/indent
rules, directional fallbacks and canonical font/style remapping with actual
native paragraph paint checks ([API](docs/truncation.md)). Visible painting clamps
and responsive Element integration remain; TEXT-05 is still unearned.

T119 integrates copied static overflow/directional affixes and explicit global
hard-plus-soft row limits into actual-width measured/final mono/font-run/rich
paragraph paint. Resize/erased/zero/empty/failure/hidden-source/normal-stack and
16-frame offscreen comparisons execute in checked/unchecked builds
([API](docs/responsive-overflow.md), [evidence](docs/validation-history.md#validation-t119)). The stated
bounded static TEXT-05 milestone is earned: 52% overall / 58% Windows. Full
TextStyle/Window services, wrapped editing/controls, color glyphs/fallback and
broad text/platform qualification remain; no audited API percentage is inferred.
T120 adds selected native COLR color layers, checked ordered mask caches and
static mixed/rich responsive text ([API](docs/color-glyphs.md)). Expanded raster
controls and bitmap/COLRv1 remain, keeping TEXT-07 unearned and the estimate at
52% overall / 58% Windows. Font fallback/services and full raster policy follow.

T121 adds [explicit font fallback](docs/font-fallbacks.md) with ordered named/
bundled policies, checked weak selectors and native layout/target-file pins.
The shared Windows loader/text factory context resolves in-memory fallback.
Complete metrics/cache services, primary-resolution stacks/aliases and broad
qualification keep TEXT-08 unearned: 52% overall / 58% Windows.

T122 adds [retained primary metrics](docs/text-system.md), typed font/glyph IDs,
explicit face/source lifetimes and bounded copied query caches. Wider retained
line/provider/resolution services remain; TEXT-08 stays unearned at 52% overall /
58% Windows.

T123 adds ordered full-selector primary resolution and direct/missing/fallback
cache distinctions, with confirmed native absence and transactional explicit
stack pins. Existing face IDs survive stack replacement; clear preserves the
configuration while expiring IDs. Family aliases and wider line/provider services
remain. TEXT-08 is unearned: 52% overall / 58% Windows.

T124 adds exact current/legacy family aliases and a copied read-only Windows UI
font snapshot, shared by membership/selection/metrics/ranges/fallbacks. Original
coverage masks and native geometry agree with concrete names. Live font settings,
retained line/provider services and broad qualification remain; TEXT-08 stays
unearned at 52% overall / 58% Windows.

T125 adds explicit retained original native line owners, typed FontId runs and
copied source/cluster/geometry/wrap queries. Native/fake ownership, independent
clear lifetimes, atomic close, capacity rollback and normal-stack checks execute.
Previous/current-frame cache/painting and full glyph/provider/Window breadth
remain; TEXT-08 stays unearned at 52% overall / 58% Windows.

T126 adds explicit bounded current/previous unwrapped line caches, exact full
selector/options keys, independent returned owners and checked reuse/truncate/
finish indices. Native/fake frame, capacity, failed-return-clone, epoch and source
lifetime checks execute. Wrapped cache and retained-line paint/Window breadth
remain; TEXT-08 stays unearned at 52% overall / 58% Windows.

T127 adds independent WrappedLine owners, checked no-wrap/width/clamp options,
original-cluster plans and source min-width/row-count dimensions. Native/fake
ligature, empty/fractional/64-row, nested capacity and source/clear lifetimes
execute. Wrapped frame caching, row geometry and paint/full-service breadth
remain; TEXT-08 stays unearned at 52% overall / 58% Windows.

T128 adds wrapped current/previous maps, clamp-aware keys, dual usage indices and
all-or-nothing original/wrapper/caller publication. Native/fake reuse, different
clamp plans, both-map bounds and late plan/owner/clone rollback execute. Force-width
glyph adjustment and full row/paint/provider/Window breadth remain; TEXT-08 stays
unearned at 52% overall / 58% Windows.

T129 adds checked immutable combined/system FontSet sources and private typed
file/set pins throughout metrics, formats/ranges, fallback, stacks and retained
lines. Original regular/bold style/mask/Frame and sparse fallback/source-lifetime
checks execute. Mutable global providers, force-width/full row/paint services and
qualification remain; TEXT-08 stays unearned at 52% overall / 58% Windows.

T130 adds configured per-service FontSet providers, checked provider-first family
resolution, explicit source priority and staged font-epoch replacement. Native/fake
style/HRESULT/source/cache/epoch/capacity and old line/wrapper/fallback/Frame lifetime
checks execute. Mutable add-fonts, full name/glyph/row/paint services and broader
qualification remain; TEXT-08 stays unearned at 52% overall / 58% Windows.

T131 adds transactional copied-byte/file font additions, flattened immutable
provider extensions and installed/custom source preservation. Native/fake malformed
bytes/HRESULT/object/lease/epoch rollback, regular/bold and old-line/cache/Frame
lifetimes execute. Full name/glyph/row/paint/reporting and qualification remain;
TEXT-08 stays unearned at 52% overall / 58% Windows.

T132 adds explicit sorted unique copied installed/provider family snapshots,
packed actual bytes and independent registry ownership. Native/fake family/style
deduplication, Unicode/order/bounds, late enumeration/admission failure and native-
free lifetime checks execute. Full glyph/row/paint/reporting/Window and broad
qualification remain; TEXT-08 stays unearned at 52% overall / 58% Windows.

T133 adds original-layout full/crop/wrapped monochrome atlas painting from retained
line/wrapper owners, with no reopen/shape/plan recompute. Native/fake original Draw,
independent masks, phase/alignment, failure/empty/depth/source/cache lifetimes and
retained-row offscreen cases execute. Full glyph/row/styled-color/reporting/Window
services and qualification remain; TEXT-08 stays unearned at 52% overall / 58% Windows.

T134 adds wrapped original-native caret/hit/selection projection, explicit boundary
affinity, stored visual-row/alignment transforms and bounded copied range clipping.
Native/fake authored/ligature/mixed/Unicode/RTL/failure/bounds/clear/depth/source
checks execute. Full physical glyph/runs/force-width/styled-color/reporting/Window
services and qualification remain; TEXT-08 stays unearned at 52% overall / 58% Windows.

T135–T140 add retained physical glyph/font access, common scoped AppContext, focus scopes/traps, read-only display snapshots, pinned method inventory and frozen verification waves. See docs/implementation-workflow.md for the six acceleration changes and docs/validation-history.md#validation-t135 through validation-history.md#validation-t140 for scoped evidence. Per-glyph image queries/raster, forced positioning, full focus handles, common window targets, Window text/style services and platform breadth remain.

T141–T144 add retained per-glyph diagnostics, common-context window access, explicit owned focus/tracking/tab stops, and source-reviewed metric mappings. The 545-input integrated wave passes native/portable checked and optimized checks; see docs/validation-history.md#validation-t141, docs/validation-history.md#validation-t142, docs/validation-history.md#validation-t143 and docs/metric-api-review.md. Per-glyph raster and explicit current-window association are the next active lanes.

T145/T146 add independent physical glyph raster masks and direct entity/current-window routing. All four 553-input frozen native/portable suites, 64 tooling tests and all 58 compiler-rejection fixtures pass. See docs/glyph-raster.md, docs/current-window.md and their validation evidence. Typed atlas/Scene use, forced positioning, source effects and remaining common/visual-context behavior are next.

T148–T150 add checked visual contexts, immutable glyph sprites and notifying mutable borrows. All four 572-input runtime modes, both independent 108-frame GPU modes, all 61 compiler rejections and 64 tooling tests pass. See docs/visual-context.md, docs/glyph-sprites.md and docs/mutable-borrow.md. Constructor/background adapters, forced positioned text and creation observers are the next scoped lanes.

T196/T197/T199 add committed focus observations, explicit system appearance/motion preferences and text-style authoring. The964-input frozen integration passes all four O1 runtime modes,93 ownership rejections and67 tooling tests. See docs/validation-focus-preferences-typography.md; fixed progress remains58%overall/64%Windows, Kit excluded.

T201/T202 add rich clipboard Items and current listener/semantic metadata on genuine cached hits. T200 callback/query/drag/readiness work is integrated while its exact source reveal policy remains open. Four1000-input B runtime modes pass;101 rejection and67 tooling checks pass on the preceding A inputs. See docs/validation-list-clipboard-cache.md. Fixed58%overall/64%Windows, Kit excluded.

T200/T203 source list facade closure, immediate scoped focus actions and committed tab groups pass final1005-input four O1 modes. LIST-05 earned:59%overall/66%Windows, Kit excluded. T206 unbound focus identity, T204 cursors and T205 nested caches remain active. See docs/validation-focus-tab-list.md.

T204–T207 retained cursors, nested/named/anchored cache replay and checked reflexive/weak focus identity pass1020C four O1 integration modes. Original INPUT-08 earned:60%overall/67%Windows, Kit excluded. T208 properties/T209 deferred cache/T210 wheel continue. See docs/validation-cursors-cache-focus.md.

T208/T209/T210 Window property observers, disjoint deferred-cache replay and typed SPI-aware scrolling pass1038-input four O1 modes,101CF and67tools. Fixed60%overall/67%Windows; pending/global keys, cached list closure and internal drag continue. See docs/validation-properties-deferred-wheel.md.

T212/T214 complete uniform-list and decoration cached replay. Combined1042-input native checked/portable unchecked O1 entries and individual four-mode focused suites pass; T212 complete1040-input four modes pass. Fixed60%overall/67%Windows. Variable retention/external wrappers remain; implementation continues solo. See docs/validation-uniform-decoration-cache.md.

T213 internal typed drag/session/terminal AnyView preview passes1055-input native checked/portable unchecked integration, focused native/portable O1 drag suites and103ownership rejections. External file routing separation has real red/green proof. Fixed60%overall/67%Windows; broader input/gesture/native qualification remains. See docs/validation-internal-drag.md.

T211 editor prerequisite adds actual handled/default outcomes without changing legacy Change returns. Native/portable O1 editing/controller/listener suites pass; pending/global observers and real key-consumption adapter remain incomplete. Fixed60%overall/67%Windows. See docs/validation-editor-dispatch-outcome.md.

T220 prioritizes the reported roughly3% idle CPU/100MB prototype footprint.
Track wake/redraw causes and memory categories before claiming improvement; see
[idle performance investigation](docs/idle-performance.md). No process baseline
or broad performance qualification has been established.

T220 now has a bounded hidden idle/memory diagnostic: no rapid wakes/redraws in
the first manifested7s run, with explicit CPU/working-set/private-byte samples.
The visible3% report is not reproduced or resolved; allocation attribution and
measured reductions remain active.

T220 staged observations locate the main footprint increase at GPU adapter/device
setup. Single-backend experiments are measured without changing automatic
production selection; visible qualification and shipped reductions remain open.

T221 runs the existing independent renderer/background/color/styled pixel
oracles under explicit Auto/DX12-only/Vulkan-only values. This advances backend
qualification without changing public constructors or the shipped default;
native surface/compositor and fallback qualification remain separate.

T222 fixes a reproduced native auxiliary-message idle spin while preserving
owned-window key gates and bounded queue fairness. Hidden old/fixed native
probes and complete regressions pass; visible-user causation and T220 memory
reduction work remain open.

T223 adds checked logical line-length views without reshaping or changing
physical glyph/source/decorations. Root pins flatten view chains and share
lazy raster masks/Atlas identity. Native checked/portable unchecked O1,67tools
and12 independent styled GPU frames pass. Cursor/split, broad qualification
and T220 visible-idle/memory work remain open; fixed61%overall/68%Windows.

T224/T225 deliver stored raw/styled split_at and forward cursors, preserving
glyphs/fonts/zero decorations, signed source advances and atomic checked owners.
Full1104-input native checked/portable unchecked O1,67tools and18GPUframes/
552,960channels pass; source/font owners retire before copied fragment paint.
TEXT-09 application/service integration and wider glyph metadata/qualification
remain; fixed61%overall/68%Windows. See docs/validation-stored-line-transforms.md.

T226/T227 add generation-aware App missing-glyph callbacks with a persistent
detached foreground receiver and focused optimized/fast verification entries.
Full1112-input native checked/portable unchecked O1,70tools and112 intended
rejections pass; both focused modes pass. Windows reports are injected, not
detection evidence. Automatic UI text-cache integration remains; fixed61%overall/
68%Windows. Fresh bounded agents capped at3 plus orchestrator, lighter models
for suitable tasks; see AGENTS.md and docs/validation-app-missing-glyphs.md.

T235–T243 integrate copied Windows ClearType coverage, optional dual-source GPU
blending and renderer-aware default Tree/Host text. Real prototype screens now
survive longer text and density transitions using compact glyph metadata, exact
content reuse, bounded cache replacement and explicit text-pool/line-work limits.
Full optimized native checked/portable unchecked suites,114 compiler rejections
and72 tooling tests pass. Both Auto/Vulkan and DX12 synthetic GPU modes pass;
actual glyph+Tree checks total72frames/1,474,560channels/zero mismatches. The
prototype passes100headless frames in checked O0/O1 with normal1MiB stack.
Emoji fallback/grayscale correction and broad qualification remain open; fixed
61%overall/68%Windows, Kit excluded. See docs/validation-cleartype-text.md.

T244/T245 preserve renderer-selected emoji whole-device origins, phase-zero
coverage and foreground-independent black fallback, and connect App-global
keyboard bubble handlers to actual key/Host completion. Full1166-input optimized
native checked/portable unchecked and both actual-glyph GPU modes pass:
80frames/1,638,400channels/zero mismatches. Three new capture ownership guards
pass; App/observer sizes stay unchanged. Source mappings now86, explicitlypartial
for these methods. No-window actions, grayscale/COLR correction and bitmap group
opacity remain; fixed61%overall/68%Windows, Kit excluded. See
docs/validation-emoji-actions.md and docs/app-global-actions.md.

T246–T249 add distinct native grayscale contrast and glyph-only correction,
App-only scoped action callbacks, typed persistent Window consumers and deferred
captured-focus delivery. Full1183-input optimized native/portable suites pass;
Vulkan/DX12 checked+unchecked grayscale oracles total128frames/2,621,440channels,
zero mismatches. All73tooling andfournewstaticguards pass. A64-path verification
probe improves372.091ms→35.2707ms without removing ancestor/link/hash checks.
Native-activeAppselection, RGBhelperinput andemojierrorrecovery remain nextwork;
COLRbitmap/groupopacity andbroaderqualification stayopen. Fixed61%overall/
68%Windows;89reviewedmappings, semanticAPIcoverageunset, Kitexcluded. See
docs/validation-grayscale-actions.md.

T250–T252 add native-active App action routing/availability, correct RGB helper
color-domain inputs and recover automatic emoji color extraction failures before
one original monochrome retry. Full1187-input optimized native/portable andfour
synthetic backend/safety cases pass; actual-glyph GPU80frames/1,638,400channels
pass withzero mismatches. OldRGBhelper redG188versus185 caught the domain error;
sourcecorrection fixed it without widening tolerance. COLRgroupopacity andtyped
actionpayload/catalog follow; fixed61%overall/68%Windows,92source mappings and
semanticcoverageunset. See docs/active-actions-and-emoji.md.

T253/T254 compose corrected COLR glyphs into one cached bitmap before opacity
and add checked typed action values/catalog metadata. Full1201-input optimized
Windows checked/portable unchecked suites,16GPUframes/327,680channels withzero
mismatches,3newstaticguards and73tooling checks pass. Original TEXT-07 criterion
earned after pinned-Windows review, retaining explicit C3 color/phase/rawAPI
adaptations. Fixed62%overall/69%Windows;95reviewedAPI mappings, semanticcoverage
unset. Typed delivery/keybindings and broader native/platform/IME/AT/idle/perf
qualification remain separate. See docs/validation-group-actions.md.

T255–T258 add typed programmatic payload delivery, independent numeric/typed
Window consumers, owned physical typed bindings/current-map rematching and
checked metadata facades with explicit-empty presence. Full1,214-input optimized
Windows checked/portable unchecked andtwo newcaptureguards pass; normal1MiBstack.
Selected mappings99, semanticcoverageunset; fixed62%overall/69%Windows. Native
keyboard/reports, named/logical/Unbind and broadqualification remain separate.
See docs/validation-typed-actions.md.

T259/T260 connect physical typed keyboard payloads and owned action reports to
Window/Host, and add standalone typed named predicates/canonical-name Unbind.
Full1,222-input optimized Windows checked/portable unchecked andeightAPIinventory
tests pass. Packet-order/timer/pause/identity regressions are covered; injected
Host tickets are distinguished from OS input. Native named attachment continues
separately. Fixed62%overall/69%Windows;104reviewedmappings, globalcoverageunset.
See docs/validation-typed-keyboard.md.

T261–T264 pass the1,225-input core runtime gate and separate counter build.
Typed named maps now attach to Window/Host; hidden native UIA value/selection
transport and an opt-in D3D12-first prototype policy have identified source proofs.
Three normal process pairs reduce median idle-sampled private memory13.76%; ranges
and fallback costs remain explicit. The GPU matrix passes303frames/8,665,344
comparisons; production headless passes100frames on its recorded projection.
No new whole criterion:62%overall/69%Windows. See docs/validation-windows-core.md
and docs/windows-feature-closure.md for actual scope and next Windows packages.

T273 connects typed logical named bindings to keyboard snapshots, normalized
controls, display/inspection and pending-chord rematching. Production number
shortcuts refresh on layout/focus events. Full1,266-input optimized Windows
checked/portable unchecked suites,100production headlessframes andhidden
two-window lifecycle pass. Real keyboard/IME/desktop qualification remains;
fixed62%overall/69%Windows. See docs/validation-typed-logical.md.

T274 retains private native layout trees across Engine computes and Frame epochs.
Unchanged nodes/styles and static measurements are reused; topology, intrinsic,
device-policy and dynamic-callback changes dirty safely. Full1,269-input optimized
Windows checked/portable unchecked suites,6captured native release tests with
150fresh-tree comparisons,100production headlessframes andhidden lifecycle pass.
Descriptor packing/full topology rewiring andfull facade parity remain; fixed
62%overall/69%Windows. See docs/validation-retained-layout.md.

T275-T277 pass the 1,277-input optimized Windows checked/portable unchecked
milestone: owned GIF/WebP animation with inactive-window suspension, logical
word navigation/deletion, and modal pause/callback preservation. The production
workbench passes 100 headless frames and hidden two-window lifecycle checks;
independent Vulkan/D3D12 animation pixels pass. Repository cleanup consolidates
156 historical validation records and prunes obsolete builds. Subsequent visual
caret, device-recovery and generic input-handler work requires a new final gate.
See [combined evidence](docs/validation-windows-continuation.md).

The continuation wave 9 milestone captures 1,357 inputs and passes complete
optimized checked Windows/unchecked portable runtime checks, 116 production
headless frames, hidden two-window lifecycle and actual SDK UIA read/action
transport. Async About prompts and typed density processors use the production
callers. Later single-path dialogs, fixed-window observers and display-none
facades require a fresh combined gate. Narrow visible review and hidden timing
probes are recorded separately from broad IME/AT/platform and final budgets.
Fixed estimates remain 62% overall / 69% Windows; framework implementation waits
for the Windows gate. See [combined evidence](docs/validation-windows-continuation.md).

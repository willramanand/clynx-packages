# Port boundaries and source references

W1.5 1.5C/2C async bridge, adapted from pinned GPUI `async_context.rs`,
`executor.rs` and the Windows dispatcher:
- `src/core/async_context.c3`: `AsyncApp` weak App handle through a checked
  directory (`App`/`Runtime`/task `to_async`), `num_cpus`, unmetered idle time.
- `src/ui/window/async_window.c3`: `AsyncWindowContext` and window-bound
  `window_future` spawns; `src/core/realtime.c3`: `spawn_realtime` dedicated
  thread (TIME_CRITICAL on Windows, normal priority on the portable backend).
- Deviations: window-bound tasks are cancelled when their window closes (pinned
  lets the future observe a failed update); idle tasks run after the flush
  batch's other effects instead of a Windows low-priority queue;
  `block_with_timeout` flushes foreground effects (no native message pumping).

T170–T173 adapt pinned GPUI Windows application/menu behavior, `style.rs`
refinements, `elements/animation.rs` and `spring.rs` into checked C3 values and
explicit lifecycle/ownership. Source attribution remains in the implementation.
The App-global timer/presentation boundary, explicit style inheritance and
caller-owned scalar spring state are documented adaptations rather than claims
of complete Rust facade or native display-link parity.

T87 extends the engine using pinned GPUI layout conversion and device-pixel
semantics from `style.rs` (blob `323c79e004fef41ffce959ac67eee2600ab50d39`),
`util.rs` (`13ee752dadf00ac0f4f2e450bb908ba544550943`) and grid placement in
`geometry.rs` (`234299825c92fd53e05d284559d166cce0d33dac`). The source/contract
ledger records these identities. The C3 implementation remains original, with
private supporting Taffy computation. See [T87 validation](validation-history.md#validation-t87).

T86 promotes the pinned Taffy kernel and package identities into `native/layout`.
Public C3 `ui::layout` owns engine leases and checked LayoutIds; the Windows-only
selected adapter in `src/layout/taffy` keeps packets/native IDs private. The
experimental C3 frontends remain excluded. This implements a production layout
boundary with executed geometry/ownership evidence; full style/DPI and existing
element-frame migration remain. See [T86 validation](validation-history.md#validation-t86).

T84's [API audit](api-audit.md) and [source/contract ledger](api-audit.json)
record the root facade plus selected context, Element/View and Taffy contracts.
The exact Taffy 0.15.0 bridge began as an isolated dependency proof; T86 now
selects the kernel through the production typed engine. The element-frame
replacement remains open. Its source/package identities and attribution are retained
in `native/layout/pin.json` (promoted from the experiment in T86) and
[layout dependency notices](../third_party/layout-dependencies.md).

The expanded [full-port inventory](port-inventory.md) records the current partial
coverage and remaining behavior families against the same pinned snapshots.

T34 references the decoded/render image source and contain-default style concepts
in pinned [`elements/img.rs`, lines 1–170](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/img.rs)
(Git blob `6cc5db89ab0e80be3440b9b1c3883fae563a245a`). The C3 implementation is
original, with explicit checked leases and frame-owned pixel copies. No Rust
implementation text, Arc behavior, loading/decoding/caching parity is claimed.

Reference snapshots selected on 2026-11-09:

- GPUI in Zed: `f0d896f2c18a543335eb155f729d36b624695591`.
- GPUI Kit: `0a2a64339c1821e9914e4c19603c0e543f618f7d`.
- GPU binary/header boundary: wgpu-native `v29.0.1.1`.

These are reference identities, not runtime dependencies. T7 is an original C3
behavioral adaptation of selected GPUI concepts; no Rust implementation text has
been copied. GPUI/Kit work must preserve source attribution when implementation
portions are adapted.

| Upstream concept | Current C3 experiment | Next port work |
|---|---|---|
| GPUI Entity / WeakEntity / Context | Typed stores, checked scopes, explicit leases, context expiry and runtime reentrancy faults | Resource-bearing state, broader context capabilities |
| GPUI notify / observe / Subscription | Coalesced explicit flush, weak typed endpoints, generation-checked cancellation and global dirty flag | Per-window dependency invalidation, events and async integration |
| GPUI Render / element descriptions | Counter builds keyed column/label tree using scoped Frame and value/fluent descriptions | Custom element interfaces and broader render contract |
| GPUI layout/prepaint/paint | Checked phases, keyed identity, committed output, shared paint/hit clipping and signed two-axis scroll state | General layout, masks/textures, richer scrolling |
| GPUI platform adapters | Separate private Win32 window/input module | macOS/Linux |
| GPUI focus / input dispatch | Ordered named/scalar/composition packets, keyed focus, visible Tab order, committed action capture/bubble routes | Contextual bindings/chords, remaining key map and accessibility focus |
| GPUI text | DirectWrite shaping/grayscale atlas, bounded editing/history/graphemes, provisional composition field and Windows IMM adapter | Wrapping, word/visual-bidi movement, real IME/language qualification |
| wgpu Rust/C API | Generated private C3 raw subset + C3 device/pipeline/frame lifecycle | Grow typed resource APIs on demand; broader surface/platform support |
| GPUI Kit controls | Counter's two rectangular pointer targets | Actual behavioral/component ports after focus/text foundations |

The renderer boundary consumes a quad slice. Application and UI code do not
reference native GPU descriptors. T4 preserves that boundary while replacing the
GPU bootstrap bridge. Expose additional resource APIs only when a real element needs
them; give each resource a typed owner and document its parent/thread/lifetime.

## T7 behavior references

All paths below are under `crates/gpui/src/` in the pinned Zed snapshot
[`f0d896f2`](https://github.com/zed-industries/zed/tree/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src).
The ignored local reference copies were read for semantics; their SHA256 hashes
record the exact evidence used.

| Reference | Selected behavior | SHA256 |
|---|---|---|
| `app/entity_map.rs` | Entity/weak identity, temporary update leases, reads versus active update | `1d715e3bade069c1b0df15c4ffb73f9272e411cd268b540311c23c3bd93d7fe9` |
| `app/context.rs` | Context entity/weak access, notify and weak observer target | `66f967fb132e67ab415ee2d05f09a9a953533d185dd6e13cfef5ce1015d1d090` |
| `app.rs` | Notification effects and invalidation intent | `c8373021181270662bf02713235d01edb5dae4220a30f702a7630f3c6a9cbed3` |
| `subscription.rs` | Cancellation state and safe iteration during callbacks | `5c5ed44c12bd0ed777ae5f22a583602258c3455882c222a68f03d53deb2ffb40` |

Intentional C3 differences: explicit clone/release/cancel instead of Drop, value
read/set instead of Rust references, runtime scope tokens instead of lifetimes,
fallible access conflicts instead of panics, and an explicit one-batch flush.
`set` automatically notifies; an update scope by itself does not. Observers receive
a weak subject plus a checked target context. Snapshot ordering and fixed limits
are this prototype's contract, not a GPUI compatibility claim. T7 did not include
element phases; T8 adds the built-in subset below. Window dependency tracking and
Kit components remain future work.

## T8 behavior references

The pinned [`crates/gpui/src/element.rs`](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/element.rs)
defines `Element::request_layout`, `prepaint`, `paint`, `ElementDrawPhase` and
`GlobalElementId`. Its local reference SHA256 is
`4318bbb9ffd65044b5187bfce2ca07a8ecf2f60461bd63f569dc305caf177d47`.

T8 adapts transient descriptions, phase separation and persistent keyed identity.
It is original C3 code; no Rust implementation text was copied. Instead of trait
erasure and Taffy, this slice uses concrete built-in value descriptions,
fixed-height columns, scoped macros and checked frame/node tokens. IDs compare
bounded integer paths directly. Atomic staging and generation-checked press state
are explicit C3 prototype contracts, not GPUI rendering/layout/API compatibility.

## T9 behavior references

The pinned [`crates/gpui/src/elements/div.rs`](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/div.rs)
was read for content-mask scopes, retained scroll offsets, range clamping after
content/viewport changes and scroll-event dispatch. Local reference SHA256:
`85f4d0ab9cf607e3ace1fe84d24dfcf7a629de148249465de4dfcbbf568aae6b`.

T9 is original C3 code with scoped rectangle intersections, copied value results
and generation-checked keyed scroll state. It uses positive vertical offsets,
direct-child extents and explicit residual bubbling through visible scroll
ancestors. Those are this prototype's contracts, not a reproduction of GPUI's
full event propagation, Taffy sizing, scroll handles or GPU content-mask system.
No Rust implementation text was copied.

## T10 behavior references

The pinned [`crates/gpui/src/window.rs`](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/window.rs)
was read for focus identity/handles, tab-stop concepts, invalidation after focus
changes, pending-keystroke cancellation and focused input/action dispatch.
Local reference SHA256:
`65d9626dbaf1d18cc5f5ae6379991460e45acba04f9736b59b6b89eb82444663`.

T10 is original C3 code. It reuses keyed element generations for focus rather than
copying GPUI's handle map, and dispatches direct action values instead of a full
key-context or capture/bubble engine. The bounded queue, transactional native
normalization, overflow policy, visible-only traversal and release-activation
rules are explicit prototype contracts. No Rust implementation text was copied.

## T11 behavior references

The same pinned `elements/div.rs` reference describes requesting child layouts
before resolving bounds and aggregating child extents during prepaint. T11 adds
an original measured row/column engine behind those existing phases. It borrows
the architectural split, not Taffy's implementation or full flexbox semantics.
The deterministic intrinsic-percentage rule, explicit grow, fixed overflow and
bounded storage are this prototype's contract. No Rust implementation text was
copied. Textures, wrapping/shrink and general GPUI layout compatibility remain open.

## T12/T13 boundaries

Text now uses an original C3 adapter to Windows DirectWrite layout/glyph analysis,
with system fallback and copied grayscale coverage in a transactional GPU atlas.
The native implementation lives under `src/platform/windows`; shared Unicode
validation, cache admission and paint cropping live under `src/text`/`src/ui`.
The GPU subset grew to include texture upload and binding. It remains private.

The library is separated into core, input, UI, text, render and platform groups.
Runtime/window/text/surface contracts and selected build adapters allow additional
native backends without introducing OS ABIs into shared modules. This architecture
work is independent of upstream API parity. See [architecture](architecture.md).

## T26 action reference

The pinned `window.rs` reference above defines `DispatchPhase` and
`dispatch_action_on_node_inner`: capture walks the dispatch path toward the target,
bubble reverses it and stops by default unless a handler propagates. Its verified
SHA256 remains `65d9626dbaf1d18cc5f5ae6379991460e45acba04f9736b59b6b89eb82444663`.

T26 is original C3 code using value listener declarations and checked copied route
steps instead of Rust callback erasure/action trait objects. The caller applies
typed state/context effects explicitly. Bounded registration and rejection after
a newly committed frame are prototype contracts, not upstream API compatibility.
No Rust implementation text was copied. Global handlers and contextual key
bindings/chords remain separate increments.

## T38 Kit Button and theme references

Read through the GitHub connector at Kit commit
`0a2a64339c1821e9914e4c19603c0e543f618f7d`:

| Source | Selected behavior | Git blob identity |
|---|---|---|
| [button/button.rs](https://github.com/longbridge/gpui-kit/blob/0a2a64339c1821e9914e4c19603c0e543f618f7d/crates/component/src/button/button.rs) | Variants, centered content, keyed identity/focus, disabled and controlled selected states | `2e67be45bf8d6c58ce969b6ca35ecb631982b37d` |
| [theme/mod.rs](https://github.com/longbridge/gpui-kit/blob/0a2a64339c1821e9914e4c19603c0e543f618f7d/crates/component/src/theme/mod.rs) | Light/dark presentation, semantic colors, font/radius/focus values | `ff86c0e23052a0e3fb122cc964f80e51d148715e` |
| [sizing.rs](https://github.com/longbridge/gpui-kit/blob/0a2a64339c1821e9914e4c19603c0e543f618f7d/crates/component/src/sizing.rs) | Four named size classes and control spacing | `871b8ba14e0c2b843087ffd43c7322caf3aa240a` |

The implementation is original C3. Palettes and size metrics are explicit project
choices, not copies of upstream theme configuration. Builders produce one checked
built-in element value, using explicit action values and existing keyed phases.
Theme values copy directly rather than using Rust global/Rc/Arc infrastructure.
No Rust implementation text was copied. Full Button and theme API/style parity,
icons, custom content, loading, tooltips, native accessibility and the remaining
component library are not claimed by this first subset.

## T39 key-sequence reference

The pinned GPUI [keymap.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/keymap.rs)
was read through the GitHub connector for exact versus pending sequence matching,
context precedence and possible next bindings. Git blob identity:
`6283fe6b968455aae5285c36326970419c36c67b`.

The resolver is original C3 code with a four-stroke bound, copied context/map
snapshots, explicit monotonic deadlines and ordered command/replay values.
The closest matching context owns a pending prefix until it resolves. This is an
explicit C3 prototype policy, not a reproduction of upstream source/meta/null
binding precedence or all context predicates. No Rust implementation text was
copied. Tree/native dispatch, wakeup and text correlation remain separate work.

## T41 tree chord integration

T41 uses the pinned `keymap.rs` sequence/context concepts above and the existing
GPUI `window.rs` references for focus, action dispatch and cancellation. The C3
implementation is original and copies no Rust implementation text. It adds
explicit deadline calls, full key-packet replay and a two-phase retry contract
so replayed input can change focus before the current key is rematched.
Lifecycle generations extend the existing frame/identity checks rather than
reproducing Rust focus handles. Possibly text-producing sequences remain excluded
until native key/text correlation exists; full upstream keymap compatibility and
broader qualification are not claimed.

## T42 Windows key preview and translation decision

Read through the GitHub connector at the same pinned GPUI commit:

| Source | Selected behavior | Git blob identity |
|---|---|---|
| [gpui_windows/src/events.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/events.rs) | `process_key` nonmutating text preview, dead-key and modifier-dependent character preference | `4dd0c38c0304643c7017f04082d8c36d7984b596` |
| [gpui_windows/src/platform.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/platform.rs) | Input handling before translating an unconsumed native key | `4cf4b6be35f0952e5d6b2d12a7a21dae361d9faf` |

The code is an original C/C3 behavioral adaptation. Instead of a synchronous Rust
input callback, a checked typed ticket pauses native polling and gives the C3
application an explicit translation decision. The bounded strict UTF16/UTF8
conversion, API injection tests and window/sequence validation are project code.
No Rust implementation text is copied. Printable replay/admission and broader
keyboard/language compatibility remain separate requirements.

## T43 printable tree consumer

T43 connects the T39/T41 key-sequence behavior references to the T42 Windows
preview/decision contract. Its per-event proof mask, copied literal packets,
caller-owned output, heap staging and explicit replay/default-editor handoff are
original C3 code. No Rust implementation text is copied. Buffered literals resolve
before independent text or composition start; physical focus/lifecycle changes
retire them instead of redirecting input. The demonstration adds g h for Swap.
Broader keymap precedence, context expressions and platform/language qualification
remain separate work. See [T43 validation](validation-history.md#validation-t43) for executed scope.

## T44 named contexts and predicate values

Read pinned GPUI [keymap/context.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/keymap/context.rs)
through the GitHub connector. Git blob identity:
`a29de173abe9f4772df5af833e1e39687b7554aa`.
Selected behavior includes copied flag/value contexts, first-declaration wins,
identifier/equality/inequality/negation/conjunction/disjunction/descendant parsing,
operator precedence, full-scope negation, descendant child scope and deepest match.
The nearby [key_dispatch.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/key_dispatch.rs)
reference has blob `764f31f7d4f7228b370125ab9dc300e405d7e28e`; committed context
stack/keymap dispatch integration remains T45.

The implementation is original C3 with bounded copied byte storage, checked
backward AST indices and a heap memo cache. No Rust implementation text is copied.
Unicode17 Alphabetic, Number and White_Space data are pinned/generated under the
existing Unicode license. See [UAX44 revision36](https://www.unicode.org/reports/tr44/tr44-36.html),
[data identities](unicode-data.json) and [T44 validation](validation-history.md#validation-t44).

## T45 committed named conditions

T45 connects the same pinned context/keymap/dispatch references through copied
frame admission, a caller-owned named map, compact depth resolution and the
existing chord transport. The pinned `keymap.rs` exact-match ordering uses deepest
predicate depth, then reverse registration order. That selected behavior informs
the condition-map adapter. Original C3 code adds explicit numeric compatibility,
separate committed context tables, checked route domains and copied full pending
snapshots; no Rust implementation text is copied.

The prototype numeric-global fallback and scope-pinned chord policies remain
explicit differences. Upstream unconditional bindings use the deepest active
depth, and source metadata/no-action/Unbind affect exact and pending precedence.
Those remaining semantics are recorded as T46, rather than claimed complete by
this adapter. [T45 validation](validation-history.md#validation-t45) records headless execution only.

## T46 layered runtime keymap resolution

The same pinned `keymap.rs` reference supplies runtime `bindings_for_input` exact
ordering, source-sensitive no-action suppression, targeted Unbind and separate
pending sequence precedence. Its selected regression cases were read for deeper
contexts, stronger-source survival, targeted actions with different predicates
and later pending registrations. The pinned
[keymap/binding.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/keymap/binding.rs)
reference, blob `1ca888b67bc592a742e6ab684e319872c91de420`, describes copied binding
metadata and prefix matching. Existing pinned `window.rs` references show trying
bindings until handled, followed by ordinary input dispatch if none handles it.

Original C3 code implements bounded ordered candidates, explicit BindingSpec
registration, checked candidate iteration and copied unhandled input. It copies
no Rust implementation text. Legacy map/global/scope policies remain explicitly
available. The owned native-ticket transport requires an explicit default replay
buffer when candidates are exhausted; this C3 buffer preserves all admitted
prefix packets without another native translation. See
[T46 validation](validation-history.md#validation-t46). T47 adds inspection/superset APIs below;
keystroke parsing, layout equivalents and timer pause/modifier behavior remain
separate requirements.

## T47 binding inspection and structural coverage

The same pinned `keymap/context.rs`, `keymap.rs` and `key_dispatch.rs` sources
describe `is_superset`, static action visibility, context-independent exact
inspection, active action labels and possible next bindings. Stored action
visibility uses later full-sequence controls with broader context; possible-next
queries keep controls during runtime matching and return surviving candidates in
depth/registration order. Static visibility intentionally differs from runtime
source-sensitive suppression.

Original C3 code uses validated backward AST indices with memoized subtree
comparison/coverage, copied caller-owned lists and explicit compact-to-named
registration indices. Current-context labels additionally require the original
registration to be active, avoiding an inactive same-action sibling's appearance.
This is a stated C3 contract, not a claim of line-for-line source/API equivalence.
Tree wrappers use committed scopes and never advance pending input. No Rust
implementation text is copied. [T47 validation](validation-history.md#validation-t47) records executed
scope; keystroke/layout/timing and broader qualification remain open.

## T48 logical keystroke grammar and named input

Read pinned GPUI
[platform/keystroke.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/platform/keystroke.rs)
through the GitHub connector. Git blob identity:
`b995508cc3f554e82bf3990708e248671b5c90aa`. Selected behavior includes explicit
modifiers, OS-sensitive secondary alias, ASCII uppercase normalization,
modifier-only keys, literal hyphen, optional simulation input and canonical
serialization. Original C3 code copies bounded UTF8 values and rejects ambiguous
or unsupported named conversion explicitly. Simulation suffixes may contain
hyphens; malformed/empty key forms reject rather than inheriting parser quirks.
No Rust implementation text is copied.

Native OEM/numpad mapping uses private SDK constants, with copied typed values and
independent C/C3 facts. Microsoft documents
[virtual-key meanings](https://learn.microsoft.com/en-us/windows/win32/inputdev/virtual-key-codes)
and the [extended-key flag](https://learn.microsoft.com/en-us/windows/win32/inputdev/wm-keydown)
used to distinguish Numpad Enter. OEM identities do not determine a character for
every layout. Logical/native keyboard equivalents and standalone modifier
transport remain separate work. [T48 validation](validation-history.md#validation-t48) records the
executed headless scope.

## T49 keyboard mapper seam (in progress)

Read pinned GPUI
[gpui_windows/src/keyboard.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/keyboard.rs)
through the GitHub connector, blob `8164bc1564d48b4adcb23deb40e91ee28a00a656`.
Selected behavior includes 24 candidate virtual keys, plain/shifted label lookup,
last-candidate collision precedence, explicit US reference equivalents and distinct
normalized/display binding values. Original C3 code copies labels and layout ID,
adds bounded atomic capture and compares full snapshot values. It copies no Rust
implementation text and does not import upstream registry-based friendly names.

Microsoft documents [MapVirtualKeyExW](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-mapvirtualkeyexw)
plain/dead-key output and [ToUnicodeEx](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-tounicodeex)
nonmutating flag support and UTF16 counts. The private adapter passes its captured
HKL explicitly and checks it and layout ID again before publication. It never
activates or installs layouts. The new typed ABNT C1 value identifies the Brazilian
candidate slot without assigning it a fixed character. Public mapping/matching
values provide no native consumption authority. [T49 validation](validation-history.md#validation-t49)
records current execution; logical map/tree integration remains unfinished.

T49 integration retains original logical patterns, copied per-stroke text evidence
and full map snapshots through the existing C3 precedence/resolver/tree contracts.
No fake named key or hash substitutes for a logical character or layout identity.
Public legacy named patterns preserve their explicit compatibility domain. Mapped
logical aliases share normalized full-pattern controls and display base/Shift
metadata. The same pinned keystroke/keymap references inform these selected
semantics; no additional upstream implementation text is copied.

Microsoft's [WM_INPUTLANGCHANGE documentation](https://learn.microsoft.com/en-us/windows/win32/winmsg/wm-inputlangchange)
specifies post-change notification and DefWindowProc forwarding, and explicitly
notes that some IME profile changes require TSF notifications. The private window
adapter retains forwarding, publishes a distinct value event and leaves TSF
profile tracking as remaining work. Headless normalization/controller execution
is separate from live window notification qualification.

## T50 modifier recognition and timeout policy

Read the existing pinned Windows events reference (blob
`4dd0c38c0304643c7017f04082d8c36d7984b596`), pinned core window reference (SHA256
`65d9626dbaf1d18cc5f5ae6379991460e45acba04f9736b59b6b89eb82444663`) and
key_dispatch.rs tests (blob `764f31f7d4f7228b370125ab9dc300e405d7e28e`).
Selected behavior includes aggregate modifier/Caps notification, release-based
standalone recognition, used-combination suppression, consumed-modifier pending
preservation and conditional pending timeouts. Original C3 code adds explicit
baseline-sync events, copied retry input, policy/status values and checked
publication. No Rust implementation text is copied.

The pinned timeout owner pause/resume implementation and release regression cases
were read. Their selected owner lifecycle behavior informs the completion increment below. Existing C3 ALWAYS timing remains explicit; NEEDED is
opt-in. Pointer use, Caps changes and nonzero state switches also suppress a clean
tap in the C3 policy, and native Caps Lock retains its prior named-key path.

Microsoft documents queue-relative state in
[GetKeyState](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getkeystate)
and key repeat/transition flags in
[WM_KEYDOWN](https://learn.microsoft.com/en-us/windows/win32/inputdev/wm-keydown).
The adapter reads queued state, never installs hooks, changes keyboard state or
synthesizes Fn hardware support. [T50 validation](validation-history.md#validation-t50) separates fake
adapter/portable execution from unreviewed live system shortcut behavior.

T50 completion adapts preserved remainder, owner identity, automatic owner-release
resume and paused advancement reset from the same pinned Window implementation
and key_dispatch.rs tests. Original C3 code uses a bounded final-disposal watch,
app clock injection and explicit cancellation instead of Rust subscription drops
or captured closures. The next tree operation reconciles release from its recorded
timestamp; no callback retains or accesses tree storage. Assignment never retains
an entity or watch registration. Release-time arithmetic, atomic publication and
cleanup behavior are recorded separately in [T50 validation](validation-history.md#validation-t50).
This is selected behavior adaptation, not a claim of identical executor scheduling
or complete callback/observer API parity.

## T51 app globals and services

Read pinned GPUI
[app.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/app.rs)
and [global.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/global.rs)
through the GitHub connector. Git blob identities are respectively
`75da2eb6e50723fabc6a0864f3707225d92454c9` and
`a16934c129d70c3a7be5272dd8704a443b521f5b`.
Selected behavior includes per-type app storage, optional/default reads,
read/update access, change observation and set/remove notification. The pinned
remove implementation queues notification despite its nearby comment.

Original C3 code uses bounded app-owned slots, generation-checked scopes,
explicit service ownership transfer/clone and deterministic reverse-publication
cleanup. No Rust implementation text is copied. Immediate registration with
flush-generation snapshots, explicit notifying clear, scoped payload access and
service teardown are deliberate C3 contracts; upstream deferred activation and
global lease implementation are not claimed identical. App-dependent services
can be cleared before external stores close. [T51 validation](validation-history.md#validation-t51)
records actual portable/native headless execution and remaining scope.

## T52 typed entity events and effects

Read pinned GPUI
[app/context.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/app/context.rs)
and [subscription.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/subscription.rs)
through the GitHub connector. Git blob identities are
`aba73617e38c094b09fe21e5b9fce6f449b48bc3` and
`6bd455e5f39876f6efaee9c9c8de6e016bba2d0e` respectively. The already read pinned
app.rs blob `75da2eb6e50723fabc6a0864f3707225d92454c9` supplies subscription
registration, event type dispatch and ordered Notify/Emit/global effects.

Selected behavior includes typed distinct event payloads, weak endpoint upgrades,
target context delivery, deferred subscription activation, callback cancellation
and registration order. Original C3 code uses an explicitly owned bounded queue,
generation-checked payload views, emission-serial registration boundaries and
explicit adopt/clone/discard. No Rust implementation text is copied.

The shared effect journal preserves first-enqueue ordering across the C3 app's
three effect kinds. Callbacks enqueue the next explicit flush batch, rather than
copying upstream's executor drain schedule. C3 source/event generic pairing
replaces the Rust marker trait; explicit cleanup replaces Drop. Registration
serials implement the selected no-earlier-event observation behavior without
claiming general deferred callback activation parity. [T52 validation](validation-history.md#validation-t52)
records actual execution and the remaining window/executor/context scope.

## T53 resource-bearing entity state

Read pinned GPUI
[app/entity_map.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/app/entity_map.rs)
through the GitHub connector, Git blob
`93e5be0bfa34bca96e73a21005c7339f1396daaa`. Selected behaviors include typed
stored state, checked lease/read/update exclusion, explicit end-of-update
restoration, entity handle identity and final state release. The already recorded
app/context references provide write/notify and scope behavior.

Original C3 code extends its existing checked entity registry with explicit state
adoption, replacement, scoped clone and transfer. It copies no Rust implementation
text. C3 assignment is an ordinary shallow value copy; the port uses declared
dispose/clone conventions and explicit source clearing rather than Rust moves,
Drop or upstream atomic reference counting. App/store checks remain main-thread
runtime operations in both optimized modes.

Final lease release retires weak identity and invokes typed cleanup. Resource
state is never implicitly copied through the value facade. Reservations and
broader contexts remain separate work. [T53 validation](validation-history.md#validation-t53) records
the executed ownership/rollback evidence and current boundaries.

## T54 entity reservations and construction

Read pinned GPUI
[gpui.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/gpui.rs)
through the GitHub connector, Git blob
`5b31a3557fb436c818a162254650087441b3645f`. Its Reservation facade exposes identity
before creation. The previously read pinned app.rs blob
`75da2eb6e50723fabc6a0864f3707225d92454c9` supplies reserve_entity/insert_entity and
builder context handoff; entity_map.rs blob
`93e5be0bfa34bca96e73a21005c7339f1396daaa` supplies Slot reserve/insert and shared
identity storage. Source details were reviewed at the pinned commit.

Original C3 code adds explicit cancellation, lease transfer, construction scope
validation, candidate adoption and pending/cancelled payload rejection. No Rust
implementation text is copied. Explicit take/cancel/adopt replace Rust ownership
and Drop conventions; abandoned future handles remain explicitly releasable.
Construction is a selected identity facade, not full Context or entity-created
observer parity. [T54 validation](validation-history.md#validation-t54) records actual checked and
unchecked headless evidence and remaining scope.

## T55 typed deferred app and entity callbacks

Reviewed App::defer and its ordered Effect::Defer application in the previously
read pinned
[app.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/app.rs),
Git blob `75da2eb6e50723fabc6a0864f3707225d92454c9`. The previously read
[app/context.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/app/context.rs),
blob `aba73617e38c094b09fe21e5b9fce6f449b48bc3`, informs weak entity context handoff.
Selected behavior schedules after current entity access returns to the app and
preserves app effect ordering.

Original C3 code uses explicit typed captures/function pointers, generation-checked
cancellation/status, weak target scopes and explicit resource adoption/clone.
No Rust implementation text is copied. Cancellation handles and bounded registry
status are C3 contracts rather than a claim to port Task/future execution.
Callback-generated work enters the next explicit flush under the existing C3
batch policy; executor/drain scheduling parity remains open.
[T55 validation](validation-history.md#validation-t55) records executed evidence and boundaries.

## T56 foreground timer behavior

Read pinned GPUI
[executor.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/executor.rs)
through the GitHub connector, Git blob
`18f45e7aac51710db5ed4a894454fdd6f3cc6a8c`. Selected behavior includes timer
eligibility after an elapsed duration, zero-duration readiness, deterministic
test clock advancement and foreground main-thread scheduling. Upstream notes
that actual completion can occur after the requested duration.

Original C3 code extends explicit deferred captures with bounded waiting slots,
deadline/order promotion, reset/cancel and native wait composition. No Rust
implementation text is copied. C3 callbacks are not upstream scheduler Task/future
objects; registration tie order, next-flush batches and finite wait clamping are
explicit C3 contracts. Default ticks remain behind the private platform seam.
[T56 validation](validation-history.md#validation-t56) separates executed deterministic timing/fake
native checks from unreviewed live wakeup and full executor qualification.

## T57 foreground tasks and results

Reviewed foreground spawn/order in pinned GPUI
[executor.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/executor.rs),
blob `18f45e7aac51710db5ed4a894454fdd6f3cc6a8c`. Read scheduler package metadata
through the GitHub connector: Cargo.toml blob
`714bcc9d6b1f2218e7b2523a2cb27abfa7640dce` selects src/scheduler.rs, blob
`6f83a6a139d9c52a00e3aac3419c1b3e0aa118cd`. Its
[executor.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/scheduler/src/executor.rs),
blob `f655a5a19b14d3b49d348bfbb0eecce539c2d341`, defines Task ready/spawned state,
one-time output polling, completion inspection and cancel-on-drop/detach behavior.

Original C3 code uses manually polled typed state, explicit leased handles,
checked poll/result scopes, weak wakers and bounded timer/dependency wakeups.
It copies no Rust implementation text. Explicit release replaces Drop; detach
permits ownerless continuation, and result adoption/clone/take follow C3 ownership
conventions. Main-thread checked values do not import upstream Arc/thread claims.

The existing C3 next-batch FIFO policy remains instead of claiming identical
async-task executor scheduling. Background tasks, cross-thread wakes, idle
dispatch, rendezvous/downcast/fallible Task facade variants and broader context
parity remain open. [T57 validation](validation-history.md#validation-t57) records executed scope.

## T58 background CPU work and checked result delivery

Reviewed BackgroundExecutor spawn and scheduling in the same pinned scheduler
[executor.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/scheduler/src/executor.rs),
blob `f655a5a19b14d3b49d348bfbb0eecce539c2d341`. Its background futures/results
require Rust Send, schedule through a weak scheduler and return cancellable Task
values. Foreground work has separate thread ownership. These behaviors motivate
actual worker execution and result handoff; no Rust implementation text is copied.

Original C3 code uses the pinned C3 standard-library bounded thread pool,
explicit CPU payload transfer, checked worker scopes and foreground Task results.
The selected Windows backend uses an unnamed manual-reset event per engine.
[CreateEventW](https://learn.microsoft.com/en-us/windows/win32/api/synchapi/nf-synchapi-createeventw)
documents persistent signal state until reset. The private window poll includes
this event beside input through
[MsgWaitForMultipleObjectsEx](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-msgwaitformultipleobjectsex).
Reset and completion publication share the engine mutex. Shutdown joins workers
before closing the event, preserving its wait lifetime.

This implements CPU callbacks rather than claiming upstream background future,
priority, dedicated/realtime session or Send semantics. No captured app pointer
becomes safe to share. [T58 validation](validation-history.md#validation-t58) separates real worker/
event checks from compiled-only desktop polling and unrun broad qualification.

## T59 background future polling and weak rescheduling

Reviewed background future spawn/schedule and weak scheduler capture in the same
pinned [scheduler executor.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/scheduler/src/executor.rs),
blob `f655a5a19b14d3b49d348bfbb0eecce539c2d341`. Selected behavior is future
polling on the background pool, scheduling subsequent runnable work through a
weak executor reference, and typed Task result/cancellation handoff. No Rust
implementation text is copied.

Original C3 code exposes explicit Pending/Ready poll callbacks and a checked
worker Context. Weak BackgroundWaker values use a bounded synchronized directory
with engine/job generations; they never capture an App/engine pointer or retain
it. Shutdown retires lookup authority before joining/freeing engine resources.
Per-poll generation and worker TLS check scoped state access. Explicit C3
clone/adopt/take/cleanup conventions remain distinct from Rust Send, Arc and Drop.
The pinned standard-library thread pool and once/mutex APIs are reused directly.

Background timers, priority scheduling, dedicated/realtime sessions and complete
upstream executor/context facades remain open. [T59 validation](validation-history.md#validation-t59)
records actual concurrent producer, failure, ownership and retirement evidence.

## T60 background timer wakes

Reviewed pinned GPUI [executor.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/executor.rs),
blob `18f45e7aac51710db5ed4a894454fdd6f3cc6a8c`: timer Tasks become ready after
their duration, zero-duration requests are ready, and contention can delay actual
completion. The pinned scheduler [scheduler.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/scheduler/src/scheduler.rs),
blob `6f83a6a139d9c52a00e3aac3419c1b3e0aa118cd`, defines Timer future readiness
through its completion receiver. No upstream implementation text is copied.

Original C3 code registers one bounded replaceable wake per background future,
uses an independent lazy condition-variable dispatcher and queues due polls on
the worker pool. Clock/status/admission and joined teardown are explicit C3
contracts. A timer is a wake source; another source can poll the future earlier.
No Rust async syntax, exact timing, dedicated-session or full scheduler claim is
made. The pinned standard-library thread pool/clock/condition variables are
reused; configured workers are prewarmed on first admission after a regression
exposed lazy-submit underutilization. [T60 validation](validation-history.md#validation-t60) records
actual real/injected deadlines, queue order, lifetime and shutdown evidence.

## T61 weighted background scheduling

Reviewed Priority and scheduling contracts in pinned scheduler
[scheduler.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/scheduler/src/scheduler.rs),
blob `6f83a6a139d9c52a00e3aac3419c1b3e0aa118cd`. HIGH/MEDIUM/LOW carry relative
weights 60/30/10, MEDIUM is default, and higher priority favours scheduling rather
than imposing strict ordering that starves other work. RealtimeAudio uses a
separate dedicated thread, not that weighted selection. The pinned executor
[executor.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/scheduler/src/executor.rs),
blob `f655a5a19b14d3b49d348bfbb0eecce539c2d341`, carries the chosen priority
through later background rescheduling. No Rust implementation text is copied.

Original C3 code uses three FIFO ready rings and deterministic 6:3:1 weighted
opportunities, selected by two engine drainers on the pinned standard-library
pool. Default/explicit priorities persist across poll and timer wakes. Checked
indices/generations protect marker claims and explicit main-thread disposal
retains C3 ownership conventions. This is not a claim of the upstream randomized
policy, OS priority/preemption, dedicated audio support or full scheduler parity.
[T61 validation](validation-history.md#validation-t61) records actual gated dispatch, fairness,
failure, priority inheritance and lifetime evidence.

## T62 dedicated native sessions

Reviewed DedicatedExecutor in pinned scheduler
[executor.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/scheduler/src/executor.rs),
blob `f655a5a19b14d3b49d348bfbb0eecce539c2d341`. It starts a persistent dedicated
session, sends future runnables onto that session and returns normal Task values.
The session owns a single executor thread; task cancellation/detach remains
separate from the dedicated executor's lifetime. No Rust text is copied.

Original C3 code adds explicit main-thread owner leases over a bounded native
session record, a FIFO checked queue and typed background spawn_on/adopt_on/
future variants. The existing checked worker Context, timer/waker routes and
main-thread task delivery are reused. Closing the last session owner cancels and
joins; completed task results remain independent. Session/job reference pins
protect explicit cleanup ordering without claiming Arc/Drop/Send semantics.
The pinned standard-library Thread and temporary allocation environment are
reused directly. [T62 validation](validation-history.md#validation-t62) records actual native thread,
TLS, FIFO, producer/timer, owner-admission and shutdown evidence. Managed local
resources, realtime/audio policy and broader scheduler facades remain open.

## T63 worker-created session-local state

Reviewed dedicated factory construction in pinned scheduler
[executor.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/scheduler/src/executor.rs),
blob `f655a5a19b14d3b49d348bfbb0eecce539c2d341`. spawn_dedicated accepts a
factory taking LocalExecutor; its produced Future lacks a Send bound even though
the factory crosses threads. This motivates constructing retained thread-bound
work on the destination thread. No Rust implementation text is copied.

Original C3 code adds typed CPU seed/worker-local initialization, per-poll local
contexts and explicit worker teardown hooks to existing dedicated sessions.
Local resources are created/retained/disposed on that worker; accepted CPU seed
storage is disposed on the app thread after join. Managed initialization faults
join and dispose partial local state before returning the caller's unchanged
seed ownership. Checked TLS/type/generation scopes and explicit clone/take/adopt
replace any assumption of Rust Send, Drop or compiler-enforced lifetime rules.
[T63 validation](validation-history.md#validation-t63) records actual owned-resource thread checks,
scope failures, failed-startup generation regression and teardown evidence.


## T64 delayed task rendezvous

Reviewed Task::rendezvous and RendezvousSender/RendezvousReceiver in pinned
scheduler [executor.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/scheduler/src/executor.rs),
blob `f655a5a19b14d3b49d348bfbb0eecce539c2d341`. Pending receivers retain a
waker; delivery stores a Task and wakes it. Dropping or detaching the receiver
records disposition so a later-delivered Task is dropped or detached. The pinned
facility is internal (`pub(crate)`). No Rust implementation text is copied.

Original C3 code uses bounded transport cells, explicit producer leases and
process-lifetime checked directory identities. Producers transfer opaque Task
tokens; ordinary Task validation, typed result transfer and cleanup remain on
the app thread. An ownerless detached receiver records disposition and retires
its placeholder immediately; app pumping applies detach to later delivery.
Explicit last-producer release fails an undelivered receiver, and checked relay
chains reject cycles. These ownership and batch rules adapt the behavior rather
than claiming Arc/Drop/Send or exact Rust Future semantics.
[T64 validation](validation-history.md#validation-t64) records real producer wake, late disposition,
owned-result, cycle, bounded admission and shutdown evidence.


## T65 reversed main-axis layout

Reviewed FlexDirection and AlignContent/JustifyContent in pinned GPUI
[style.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/style.rs),
blob `323c79e004fef41ffce959ac67eee2600ab50d39`. RowReverse/ColumnReverse select
negative main axes; flex-relative start/end are distinct from physical start/end.
The pinned GPUI types convert into Taffy direction values. No Rust implementation
text or Taffy layout code is copied.

Original C3 placement now supports a reversed container flag over existing
bounded row/column sizing and source-order line formation. C3 Justify.START/END
remain flow-relative, with unchanged cross stacking and declaration paint/focus
order. Reversed-column leading overflow has an explicit signed minimum in the
existing vertical scroll model. This is a selected behavioral adaptation;
RTL, wrap-reverse, horizontal scrolling and complete CSS/Taffy parity remain
open. [T65 validation](validation-history.md#validation-t65) records both-axis geometry, input order,
signed nested scroll and transactional publication evidence.


## T66 reversed wrap-line direction

Reviewed FlexWrap and AlignItems in pinned GPUI
[style.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/style.rs),
blob `323c79e004fef41ffce959ac67eee2600ab50d39`. NoWrap/Wrap/WrapReverse select
line direction, while physical Start/End remain distinct from FlexStart/FlexEnd.
These style types convert into Taffy values. No Rust implementation text or
Taffy layout code is copied.

Original C3 placement now adds a separate reversed-wrap flag and explicit
no_wrap. Line membership/flex sizing stays in source order. Cross placement,
flex-relative alignment and constrained stretch fallback follow the selected
line direction. Reversed-row-wrap vertical overflow reuses the existing signed
scroll model and candidate publication. RTL, align-content, horizontal scrolling
and complete CSS/Taffy behavior remain open.
[T66 validation](validation-history.md#validation-t66) records both-axis placement, alignment,
intrinsic sizing, input order, nested signed scroll and rollback evidence.


## T67 wrapped-line align-content distribution

Reviewed AlignContent/JustifyContent in pinned GPUI
[style.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/style.rs),
blob `323c79e004fef41ffce959ac67eee2600ab50d39`. AlignContent supplies physical
Start/End, FlexStart/FlexEnd, Center, Stretch, SpaceBetween, SpaceAround and
SpaceEvenly. GPUI converts these into Taffy layout values. No Rust or Taffy
implementation text is copied.

Original C3 code adds a typed LineAlign value with default FLEX_START, preserving
prior placement. Natural line extents resolve before optional line stretch and
item stretch; other choices add cross offset/gap shares, independently of main
reversal. Intrinsic measurement excludes allocated free space. This engine's
bounded overflow/default/intrinsic policies remain explicit rather than a full
CSS/Taffy claim. [T67 validation](validation-history.md#validation-t67) records all distributions,
axes/reversals, fractional spacing, constrained stretch, input/scroll geometry
and rollback evidence.


## T68 physical margin edges

Reviewed Style.margin in pinned GPUI
[style.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/style.rs),
blob `323c79e004fef41ffce959ac67eee2600ab50d39`: four Length edges separate from
padding and border. No Rust or Taffy layout implementation text is copied.
The [W3C flex item margin](https://www.w3.org/TR/css-flexbox-1/#item-margins)
and [auto margin](https://www.w3.org/TR/css-flexbox-1/#auto-margins) contracts
inform noncollapsing physical edges, width-based percentages and zero auto bases
with post-flex free-space allocation. Cross auto behavior follows the
[physical-leading overflow rule](https://www.w3.org/TR/css-flexbox-1/#cross-margins).

Original C3 code adds typed signed pixel/percentage/auto edges, checked private
resolution and outer sizing over the existing bounded engine. Main/cross auto,
constrained stretch, reverse/relative/absolute placement and margin-aware scroll
extents retain explicit C3 intrinsic, containing-block and publication policies.
This is not full CSS/Taffy or writing-mode parity.
[T68 validation](validation-history.md#validation-t68) records executed sizing, ownership-boundary,
input/scroll and rollback evidence.


## T69 two-axis scrolling and Windows horizontal wheel

Reviewed independent overflow_x_scroll/overflow_y_scroll and retained element
scroll offsets in pinned GPUI
[div.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/div.rs),
blob `ce038047780c04b7888cb64ce305557f0ec6244c`. This supports separate axis
selection and shared descendant translation. No Rust implementation text is
copied; typed values, bounded direct-child ranges, explicit residual routing and
atomic C3 staging remain selected adaptation policies.

[Microsoft WM_MOUSEHWHEEL](https://learn.microsoft.com/en-us/windows/win32/inputdev/wm-mousehwheel)
defines signed screen coordinates, fractional WHEEL_DELTA units and positive
horizontal rotation toward the right. The private C helper implements those
packet conventions with injected coordinate conversion for headless checks.
Public events carry copied axis kinds/detents rather than Win32 arguments;
Tree pixel requests retain a separate typed vector contract.
[T69 validation](validation-history.md#validation-t69) records independent/diagonal/nested routing,
render/text/caret geometry, packet normalization, ownership/lifecycle and rollback
evidence. Real wheel/gesture/device qualification and full upstream scroll
propagation remain open.


## T70 owned scroll handles and queued reveal

Reviewed ScrollHandle/ScrollHandleState and scroll_to_active_item in pinned GPUI
[div.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/div.rs),
blob `ce038047780c04b7888cb64ce305557f0ec6244c`. Handles retain independent scroll
state, queue child-index/top/bottom operations for prepaint and expose copied
bounds/offset information. Nearest item scrolling aligns oversized items to
physical start; missing item indices remain pending. No Rust implementation text
is copied.

Original C3 code uses App-bound explicit lease registries, frame/binding pins,
checked weak upgrades and commit-only snapshot/request publication. Keyed
nested-descendant reveal and start/center/end options extend the selected
behavior over this tree's existing coordinate/range conventions. Offset sign,
fixed capacity, active-frame guards and atomic publication remain explicit C3
policies rather than Rc/RefCell or full facade parity claims.
[T70 validation](validation-history.md#validation-t70) records ownership, prebind/queued requests,
reordering/retirement, rebinding, nested projection and native caret evidence.


## T71 scroll edge and logical position queries

Reviewed ScrollHandle.top_item/bottom_item, logical_scroll_top/bottom and
children_count in pinned GPUI
[div.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/div.rs),
blob `ce038047780c04b7888cb64ce305557f0ec6244c`. The upstream sorted child-bound
search returns an edge item and signed item-relative scroll position, with empty
index/offset zero. No Rust implementation text is copied.

Original C3 queries scan bounded committed geometry to support unsorted/reversed
layouts. Tie/edge/gap rules are explicit; strict local visible indices are a
separate caller-slice query. Both axes and queued anchor restoration extend the
selected behavior over existing commit-only requests. This is not an occlusion,
global visibility or virtualized-list parity claim. See
[T71 validation](validation-history.md#validation-t71).

## T72 fixed-height uniform lists

Reviewed range selection, flipped ordering, deferred item reveal and local row
placement in pinned GPUI
[uniform_list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/uniform_list.rs),
blob `ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e`. The upstream element measures a
representative row, derives a visible range with double intermediates, renders
only that range, and subtracts the scroll offset before converting row position
to float Pixels. No Rust implementation text is copied.

Original C3 adaptation uses an explicit fixed row height, scoped post-layout
materialization, optional overscan/flipped order and existing owned scroll handles.
Local rebasing supports the existing transactional tree and nested scroll
projection. Analytical queries address full logical indices without allocating
omitted rows. This is a selected behavioral slice: representative measurement,
infer/auto sizing modes, unconstrained width, decorations, richer scroll strategies
and full UniformList/UniformListScrollHandle facade parity remain. Variable-height
List is also separate. See [T72 validation](validation-history.md#validation-t72).

## T73 representative uniform-row measurement

Reviewed measure_item and request_layout/prepaint in the same pinned
[uniform_list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/uniform_list.rs),
blob `ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e`. GPUI clamps the representative
index, skips rendering for an empty model, and lays out that item at a definite
list width when supplied, using its height for uniform content extent/ranges.
No Rust implementation text is copied.

Original C3 adaptation adds a shared scoped sample/visible builder with an isolated
temporary layout frame at the assigned content width. It reuses common intrinsic,
wrap, text and image layout behavior, then applies existing uniform range/scroll
logic. Separate measurement and materialization scopes support coupled viewport
sizing; commit-only copied metadata and ordinary runtime guards preserve the
existing frame contract. This does not implement upstream MaxContent width,
Infer/Auto sizing parity, decoration/facade/strategy completeness or variable-height
List. See [T73 validation](validation-history.md#validation-t73).

## T74 uniform-list horizontal sizing

Reviewed with_horizontal_sizing_behavior and prepaint in pinned
[uniform_list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/uniform_list.rs),
blob `ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e`. FitList removes horizontal
overflow; Unconstrained enables it. Prepaint measures the representative without
a definite list width and chooses max(padded viewport width, representative width)
for content/row width. No Rust implementation text is copied.

Original C3 adaptation adds typed width options and an isolated intrinsic pass,
including selected percentage intrinsic contributions before definite layout.
It shares resolved row width with the existing two-axis transactional scroll,
reveal, input and copied query paths. An explicit content minimum also supports
the caller-height API. This selected intrinsic model does not claim complete
MaxContent/Infer/Auto sizing parity or full UniformList facade/decorations/strategies.
Variable-height List remains separate. See [T74 validation](validation-history.md#validation-t74).

## T75 uniform-list Auto and Infer sizing

Reviewed ListSizingBehavior in pinned
[list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/list.rs),
blob `070d4b081eadd13fde1726792b01d557f1964653`, and request_layout in
[uniform_list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/uniform_list.rs),
blob `ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e`. Auto is the upstream default and
uses ordinary style layout. Infer provides a measured preferred size, taking the
smaller of total item height and definite available height, with representative
width as the intrinsic fallback. No Rust implementation text is copied.

Original C3 adaptation adds an explicit sizing mode, upstream Auto default,
available-height capping during placement and uncapped intrinsic measurement.
Representative natural width participates in Infer box sizing. A bounded
sample/source controller reuses one builder result to reconcile responsive width
and height. Constraints, explicit dimensions, weighted flex and anchors reuse the
common engine. This is selected behavior over the prototype, not full Taffy
available-space/flexbox or UniformList facade parity. See
[T75 validation](validation-history.md#validation-t75).

## T76 uniform-list decorations

Reviewed UniformListDecoration.compute and decoration prepaint/paint in pinned
[uniform_list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/uniform_list.rs),
blob `ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e`. Compute receives the visible
logical range, bounds, offset, item height and total count. Returned elements
layout at a definite viewport size and paint after rows under the content mask;
empty lists skip that branch. No Rust implementation text is copied.

Original C3 adaptation declares keyed roots and uses a lexical post-model builder
with copied context. Viewport-local row helpers replace reliance on a large
scrolled origin. A second/incremental prepaint preserves candidate IDs and pending
subtree reservations, enabling ordinary interactive elements, nested virtual lists
and commit-only keyed reveal. This selected value/scoped API does not implement
the retained trait/entity facade or complete list parity. See
[T76 validation](validation-history.md#validation-t76).

## T77 uniform-list deferred scroll strategies

Reviewed ScrollStrategy, DeferredScrollToItem, UniformListScrollHandle queue
methods and deferred request evaluation in pinned
[uniform_list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/uniform_list.rs),
blob `ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e`. The selected behavior covers
vertical top/center/bottom/nearest, strict visibility gating and row offsets.
The pinned code applies the offset to leading eligibility and top/center targets;
bottom target uses the actual viewport end despite broader offset prose in that
source. No Rust implementation text is copied.

Original C3 adaptation queues typed options on existing explicit scroll leases
and evaluates against fresh uniform layout before virtualization. It preserves x,
uses double intermediates and commits requests with the scene. Missing future
indices retain the project's existing wait contract; nonuniform targets have an
explicit checked diagnostic. This does not complete the retained upstream handle
facade, flipped viewport transition policy, variable-height lists or broad/live
qualification. See [T77 validation](validation-history.md#validation-t77).

## T78 flipped uniform viewport lifecycle

Reviewed UniformList.y_flipped and last_item_size publication in pinned
[uniform_list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/uniform_list.rs),
blob `ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e`, together with offset clamping in
[div.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/div.rs),
blob `ce038047780c04b7888cb64ce305557f0ec6244c`. A newly flipped handle starts at
the physical bottom; a direction change reflects using previous content/viewport
dimensions. Empty layouts still record item size and clamp offsets. No Rust
implementation text is copied.

Original C3 adaptation stores numeric history separately from current binding
geometry and publishes it only at commit. It reflects the live keyed offset,
clamps against fresh layout, then applies queued C3 requests. Exact double model
height avoids reflecting about a rounded maximum; row placement keeps the existing
local-base calculation. History survives detached/regular bindings without owning
the old tree. This does not establish tail-following, retained handle facade,
variable-height or broad/live parity. See [T78 validation](validation-history.md#validation-t78).

## T79 variable-height measurement index

Reviewed ListItem, ListItemSummary, ListState.splice/reset, uniform hints and
remeasure invalidation in pinned
[list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/list.rs),
blob `070d4b081eadd13fde1726792b01d557f1964653`. Measured sizes and unmeasured size
hints both contribute known height; entirely unknown rows remain distinct.
Uniform hint application preserves existing hints while invalidating measurement.
Remeasure retains hints; splice preserves unaffected cached items. No Rust
implementation text is copied.

Original C3 adaptation uses an explicitly leased App-thread index with a bounded
segment tree rather than Rust Rc/RefCell/SumTree. Copied model-local row IDs make
survival across splices explicit. Candidate edits, finite dimensions, exact double
binary-quantum admission and checked serial/revision exhaustion fit the project's
transactional conventions. Public range/position queries are a C3 foundation,
not an upstream API compatibility claim. There is no variable-row renderer yet;
logical scroll anchors, follow-tail, focused-item retention and full list facade
behavior remain. See [T79 validation](validation-history.md#validation-t79).

## T80 variable-height row frames

Reviewed ListState layout_items, splice anchoring, measurement caching and List
layout/prepaint in the same pinned
[list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/list.rs),
blob `070d4b081eadd13fde1726792b01d557f1964653`. The selected behavior builds rows
around the logical viewport, supports overdraw, retains cached sizes and moves
logical item position through edits. No Rust implementation text is copied.

Original C3 adaptation requires a known/hinted bounded model and uses explicit
frame pins plus private candidate copies. Shared sample/visible builders reconcile
fresh heights before materialization; copied full-model scroll snapshots support
queries without owning the model registry. Model identity namespaces and local
row IDs preserve C3 element authority. Existing physical/index/keyed/anchor requests
use full prefix geometry and commit transactionally with the scene. A removed
anchor fallback includes replacement rows; double subtraction and float admission
keep nearby geometry consistent.

Unknown-height discovery, proportional remeasurement policy, readiness/all-item
measurement, bottom alignment/follow-tail, offscreen focused-row retention and
the full retained ListState facade remain. This is a scoped implementation with
headless evidence, not API/source/performance parity. See
[T80 validation](validation-history.md#validation-t80).

## T81 unknown-height discovery

Reviewed logical scroll/reveal, forward/backward layout_items traversal and
layout_all_items in pinned
[list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/list.rs),
blob `070d4b081eadd13fde1726792b01d557f1964653`. Unknown rows remain distinct from
zero-sized measured rows; logical targets can be laid out without calculating all
prior heights, and end layout walks backward. No Rust source text is copied.

Original C3 adaptation keeps a frame-local logical goal while fresh measurements
change known prefixes. It discovers viewport/overdraw and a positive frontier,
or explicitly measures the entire bounded model. Estimated extent metadata and
checked unknown-gap bounds prevent partial geometry from implying a complete
measurement. Nearest and keyed reveal use fresh sizes and complete materialized
coverage. Candidate measurements, requests and scene remain commit-only.

The current physical input range is the known extent; undiscovered-frontier
motion/endpoint routing, readiness, cached all-item scheduling, follow-tail and
full retained facade parity remain. See [T81 validation](validation-history.md#validation-t81).

## T82 measurement readiness and cache scheduling

Reviewed ListItem.with_measurement, measurement-readiness values and completed
size reuse in layout_all_items in pinned
[list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/list.rs),
blob `070d4b081eadd13fde1726792b01d557f1964653`. Not-ready sizes remain hints,
completed offscreen sizes can be reused, and consumers request a frame when
readiness changes. No Rust source text is copied.

Original C3 adaptation declares readiness inside checked sample/actual row scopes
rather than retaining a raw closure. Actual declarations must agree with accepted
sample/cache state. The private candidate preserves not-ready sizes, retries
selected zero-size hints and tracks latest current-width provisional metadata.
ALL skips completed offscreen dimensions while refreshing viewport samples and
invalidated rows. Publication and cleanup reuse explicit frame leases.

This does not port provisional anchor/pending-end settling or the retained
readiness callback facade. Follow-tail, broader input/focus/list facade behavior
and qualification remain. See [T82 validation](validation-history.md#validation-t82).

## T83 provisional scroll settling

Reviewed provisional forward/backfill behavior and pending-end handling in pinned
[list.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/list.rs),
blob `070d4b081eadd13fde1726792b01d557f1964653`. Original C3 adaptation stores copied
logical intent separately from float pixel geometry, retains it through zero-size
hints, and settles only after required measurements are ready. End intent is
one-shot; automatic following remains separate. No Rust source text is copied.

Commit-only metadata, bounded temporary range extension, live-input revision
cancellation and cached/rebound handles use existing explicit ownership rules.
Keyed exact alignment covers neighboring height even when the selected row is much
taller than adjacent rows. This does not establish follow-tail, proportional
remeasurement anchors, full retained facade or broad/live parity. See
[T83 validation](validation-history.md#validation-t83).

## T98 text metrics

Selected metric scaling, baseline/underline and glyph bounds follow GPUI at
`f0d896f2c18a543335eb155f729d36b624695591`:

| Source | Git blob | Lines |
|---|---|---|
| [text_system.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs) | `0b75b980e6e440682a78db3e8b8ef94d71189026` | 1400 |
| [Windows direct_write.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/direct_write.rs) | `82ff963c1d7136af3d387f05169f9f3fcbcc0455` | 2076 |

Apache-2.0 attribution remains. Descent is negative and metric boxes use baseline
design coordinates with upward Y. UI rectangles remain downward Y. Missing
primary scalars report glyph zero/.notdef, separate from shaped fallback. Retained
text cache/services and full typography remain; see [T98](validation-history.md#validation-t98).

## T99 gradient values and angle mapping

At Zed `f0d896f2c18a543335eb155f729d36b624695591`, selected two-stop values,
color-space conversion and aspect-adjusted angle mapping follow:

| Source | Git blob | Lines |
|---|---|---|
| [color.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/color.rs) | `3bd893f99357051e1936f52e22c4c40d6dd24887` | 1070 |
| [Windows shaders.hlsl](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/shaders.hlsl) | `2f9a00c4186c37269e1b16f63838816e42179ec1` | 1268 |

Apache-2.0 attribution retained. Exact sRGB transfer/linear output replace the
reference gamma approximation. Equal stops have an explicit hard edge; dither is
deferred. C3 scene lifetime/admission and WGSL interface adaptation are original.
See [T99 evidence](validation-history.md#validation-t99); no full Background/CSS or live parity claim.

## T100 box shadows

Selected BoxShadow values, outer/inset offset/spread/order and Gaussian masks
follow pinned Zed `f0d896f2c18a543335eb155f729d36b624695591`:

| Source | Git blob | Lines |
|---|---|---|
| [style.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/style.rs) | `323c79e004fef41ffce959ac67eee2600ab50d39` | 1529 |
| [window.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/window.rs) | `28752574dc8450390fb072f3abf3bbdfe1ebc7bb` | 10682 |
| [scene.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/scene.rs) | `a4116aa52519db1035b8b58cdc7fc2a08e6cc38d` | 949 |
| [Windows shaders.hlsl](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/shaders.hlsl) | `2f9a00c4186c37269e1b16f63838816e42179ec1` | 1268 |

Apache-2.0 attribution remains. C3 uses dimensionless Gaussian weighting, copied
frame-owned shadow arrays and checked reused instance modes. Full per-corner/DPI
facade and visual/performance qualification remain; see [T100](validation-history.md#validation-t100).

## T101 corners and solid asymmetric borders

At pinned Zed `f0d896f2c18a543335eb155f729d36b624695591`, corner fields/clamping
and selected solid-border SDF/inner-ellipse rules follow:

| Source | Git blob | Lines |
|---|---|---|
| [geometry.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/geometry.rs) | `234299825c92fd53e05d284559d166cce0d33dac` | 4088 |
| [Windows shaders.hlsl](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/shaders.hlsl) | `2f9a00c4186c37269e1b16f63838816e42179ec1` | 1268 |

Apache-2.0 attribution retained. Copied C3 values, checked payload separation and
Scene/Element/custom integration remain original. See [T101](validation-history.md#validation-t101).

## T102 dashed border style

At Zed `f0d896f2c18a543335eb155f729d36b624695591`, BorderStyle and selected dash
phase/fitting rules follow:

| Source | Git blob | Lines |
|---|---|---|
| [scene.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/scene.rs) | `a4116aa52519db1035b8b58cdc7fc2a08e6cc38d` | 949 |
| [Windows shaders.hlsl](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/shaders.hlsl) | `2f9a00c4186c37269e1b16f63838816e42179ec1` | 1268 |

Apache-2.0 attribution retained. Shared C3 float-range admission, checked style
values and explicit zero-side/corner guards avoid undefined arithmetic, including
the pinned shader's noted single-side corner limitation. No new attributes or
native dependencies; see [T102 evidence](validation-history.md#validation-t102).

## T103 offscreen evidence

The existing adapted GPUI shader math and attribution remain unchanged. Original
C3 readback diagnostics share the production renderer and use generated native
copy/map/adapter-info declarations from the existing pinned WebGPU headers.
Callback/poll behavior was inspected in wgpu-native v29.0.1.1 `src/lib.rs`, SHA256
`8a9f63f022059975fced8e463474b08b96f05eea4200f929acfaf61bf0d503c8`.
See [T103 evidence](validation-history.md#validation-t103); no extra native dependency is added.

## T104 parsed static SVG assets

At Zed `f0d896f2c18a543335eb155f729d36b624695591`:

| Source | Git blob |
|---|---|
| [svg_renderer.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/svg_renderer.rs) | `49f77a170dc5c142e0be836ced8f75323795e929` |
| [elements/svg.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/svg.rs) | `e87f0da63ca04d814bd8d01d7dbb39eb8491ff86` |
| [Cargo.lock](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/Cargo.lock) | `9bd8b4cc56f6b6f255e23b5ffadfd220464e9e9b` |

The original wrapper adapts ExactSize independent-axis scaling and selected
color/alpha output behavior. Apache-2.0 GPUI attribution remains. Native
resvg/usvg 0.46.0 and the selected support packages retain exact upstream lock
versions/checksums and their own notices in native/svg/pin.json. C3 ownership,
static subset admission, straight RGBA conversion and custom sprites are original.
Named providers/caching and full Svg Element behavior remain partial; see
[T104 evidence](validation-history.md#validation-t104).

## T105 named asset sources

Selected load/list/default-source semantics follow
[GPUI assets.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/assets.rs),
blob `cb8b47ed0166ba1bf67842766cd50cdd30e8a6d2`, 133 lines. Zed Industries
Apache-2.0 attribution remains. C3 canonical identifiers, explicit Blob/Source
leases, private typed provider adapters and checked load/list sinks are original;
no upstream Send/Sync or asynchronous Asset facade is claimed. See
[T105 evidence](validation-history.md#validation-t105).

## T107 OpenType feature values

At Zed `f0d896f2c18a543335eb155f729d36b624695591`,
[font_features.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system/font_features.rs),
blob `9ce82d76d3c3c0c126d6b6c74e851c7cc60fc926` (163 lines), defines the selected
ordered tag/value list, first calt lookup and calt-only disable helper. Native
application follows the already pinned Windows direct_write.rs default policy.
Apache-2.0 attribution remains. C3 copied/bounded storage, canonical identity and
private ABI implementation are original. The new GSUB/rectangle fixture is original
software generated from Microsoft's OpenType format, with no third-party outlines.
See [T107 evidence](validation-history.md#validation-t107).

## T108 mixed-font ranges

Selected UTF8 font-run lengths/conversion follow the already pinned text_system.rs,
blob `0b75b980e6e440682a78db3e8b8ef94d71189026`; native ranged formatting follows
gpui_windows/direct_write.rs, blob `82ff963c1d7136af3d387f05169f9f3fcbcc0455`.
Pinned commit and Apache-2.0 attribution remain. C3 bounded copied storage,
canonical coalescing, checked weak identities and source lifetime handling are
original. Per-run paint/decorations and the full rich facade remain partial.
See [T108 evidence](validation-history.md#validation-t108).

## T109 rich static paint

Selected TextRun/decorations and background-independent glyph grouping follow
the existing pinned text_system.rs/style.rs/window.rs sources. Line paint baseline
formulas also use
[text_system/line.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system/line.rs),
blob `bbaa8f9cd73fb9d87c15dea5ad9646fdde363a6d`, 1996 lines. Native alternating
next-up font sizes follow pinned gpui_windows/direct_write.rs. Apache-2.0
attribution remains. C3 copied values, private IUnknown filter markers,
transactional grayscale layer staging and explicit source ownership are original.
Solid decoration scope excludes wavy/ink exclusions and the full retained facade.
See [T109 evidence](validation-history.md#validation-t109).

## T110 line options

Centered line baseline/solid-decoration placement follows already pinned GPUI
text_system/line.rs (`bbaa8f9cd73fb9d87c15dea5ad9646fdde363a6d`) and text_system.rs.
Apache-2.0 attribution remains. Copied C3 options, private uniform line-box handling,
native hit-metric normalization and signed tracking are original. Tracking serves
the supplied product design systems and is not claimed as a pinned GPUI API.
SDK method declarations remain generated from unchanged pinned headers.
See [T110 evidence](validation-history.md#validation-t110).

## T111 analytic underlines

Selected band bounds/snapping/exclusions follow pinned window.rs and util.rs
(blob `13ee752dadf00ac0f4f2e450bb908ba544550943`, 253 lines). Analytic coverage
follows pinned gpui_windows/shaders.hlsl (blob
`2f9a00c4186c37269e1b16f63838816e42179ec1`, 1268 lines), frequency 2/amplitude 0.8
and derivative-normalized distance. Apache-2.0 attribution remains. Bounded copied
C3 geometry, private mode packing, connected rich-range handling and custom paint
integration are original. See [T111 evidence](validation-history.md#validation-t111).

## T112 shaped-cluster wrap plans

At Zed `f0d896f2c18a543335eb155f729d36b624695591`,
[text_system/line_layout.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system/line_layout.rs),
blob `0686a7043c3ba8a098888572f0534c35e20fb464` (1075 lines), supplies selected
greedy segment-transition, candidate/emergency and max-line boundary rules.
[text_system/line_wrapper.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system/line_wrapper.rs),
blob `fea2c7921ceb70786c8929ef43cd9854b2cb4eb0` (2069 lines), supplies the selected
ICU non-complex-script configuration. Apache-2.0 attribution remains. Exact ICU
2.3.0 and all locked archive checksums match the same upstream Cargo.lock.
Copied C3 cluster/row values, private adapter and original GSUB ligature fixture
are original. This does not port the complete per-glyph/LineWrapper/paragraph or
truncation facade. See [T112 evidence](validation-history.md#validation-t112).

## T113 original-shape wrapped raster

Selected wrap plans continue the pinned T112 line_layout.rs rules. C3 bounded
wrapped cache/measurement, private native glyph-description filtering, exact
advance-prefix transforms, moved-row ink bounds and transactional raster are
original. Native structure declarations follow the unchanged pinned Windows SDK
and add independent C++ facts; no SDK implementation is incorporated. Existing
GPUI Apache-2.0 attribution remains. See [T113 evidence](validation-history.md#validation-t113).

## T114 responsive label measurement

At Zed `f0d896f2c18a543335eb155f729d36b624695591`,
[elements/text.rs](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/text.rs),
blob `4e095fbc23289252da8375dd2944cc001be58e53` (1312 lines), supplies the selected
TextLayout known-width/definite-available-width wrapping decision. Zed Industries,
Apache-2.0 attribution remains. Copied opt-in C3 flag, measured Frame bridge,
measurement-only behavior and final-width raster admission are original. This is
not the full TextStyle/retained TextLayout/paragraph/truncation facade. See
[T114 evidence](validation-history.md#validation-t114).

## T115 aligned rich rows

Selected per-row START/CENTER/END offsets and ignored partial-glyph style runs
follow already pinned GPUI text_system/line.rs,
blob `bbaa8f9cd73fb9d87c15dea5ad9646fdde363a6d` (1996 lines).
Zed Industries Apache-2.0 attribution remains. C3 copied alignment, row-aware
background/decoration geometry, private effect-plus-cluster masks and transactional
rich cache are original. See [T115 evidence](validation-history.md#validation-t115).

## T116 LF paragraphs

Selected LF splitting and TextRun/font-run consumption follow already pinned
GPUI text_system.rs `shape_text`, blob
`0b75b980e6e440682a78db3e8b8ef94d71189026` (1400 lines).
Zed Industries Apache-2.0 attribution remains. Bounded C3 source spans/global row
plans, staged flattened masks, fractional phase handling and Frame integration
are original. CR/tab/other controls, truncation and the full retained facade are
not established by this increment. See [T116 evidence](validation-history.md#validation-t116).

## T117 single-line truncation

Selected directional/affix/budget/trim/span rules follow pinned GPUI
text_system/line_wrapper.rs, blob `fea2c7921ceb70786c8929ef43cd9854b2cb4eb0`
(2069 lines). The honest shaped-fit guard follows elements/text.rs, blob
`4e095fbc23289252da8375dd2944cc001be58e53` (1312 lines). Zed Industries,
Apache-2.0 attribution remains. Copied C3 plans/results, checked scalar and
span admission and native scoped measurement are original. Multiline/Element
integration is pending. See [T117 evidence](validation-history.md#validation-t117).

## T118 wrapped truncation output

Selected `truncate_wrapped_line` word/last-line/newline/indent behavior and its
directional fallbacks follow the same pinned line_wrapper.rs blob
`fea2c7921ceb70786c8929ef43cd9854b2cb4eb0`. Zed Industries Apache-2.0 attribution
remains. Shared bounded C3 scalar validation, LF-aware copied outputs/spans and
scoped native width collection are original. Visible clamp and responsive
integration follow. See [T118 evidence](validation-history.md#validation-t118).

## T119 responsive overflow and row limits

Selected TextLayout known/available-width, overflow direction and honest-fit
orchestration follow pinned elements/text.rs blob
`4e095fbc23289252da8375dd2944cc001be58e53` and the existing LineWrapper source.
Zed Industries Apache-2.0 attribution remains. Copied C3 descriptor capture,
transactional final masks, explicit content clipping and the global hard-plus-soft
row bound are original. Unlike the pinned shape_text soft-break accounting,
every visible physical row counts toward the C3 limit. Native and GPU evidence
does not establish full inherited TextStyle/Window or broad language/platform
qualification. See [T119 evidence](validation-history.md#validation-t119).

## T120 selected native color text

COLR run enumeration and scoped analysis follow pinned GPUI
crates/gpui_windows/src/direct_write.rs, blob
`82ff963c1d7136af3d387f05169f9f3fcbcc0455` (2076 lines), particularly
`color_layers`, `rasterize_glyph` and its color-bitmap path. Window emoji
opacity/placement is reviewed in the already pinned window.rs. Zed Industries
Apache-2.0 attribution remains. Private SDK declarations add Factory4 and
ColorGlyphRunEnumerator1, checked against 99 independent DirectWrite facts.

The explicit C3 opt-in and ordered grayscale planes, checked color cache,
current-foreground fallback, linear compositing, original COLR/CPAL fixtures and
transactional responsive/rich paragraph integration are original. Upstream
encoded CPU bitmap alpha/gamma correction is not reproduced. Bitmap/COLRv1,
expanded raster policy and broad qualification remain; TEXT-07 is unearned.
See [API](color-glyphs.md) and [T120 evidence](validation-history.md#validation-t120).

## T121 explicit fallback policies

Ordered lists adapt pinned GPUI text_system/font_fallbacks.rs, blob
`63dc89ba41ea9cf44bdffb7d81d3015d696f4413` (21 lines). Native per-family Unicode
coverage mappings, ordered system tail and first-format application follow the
already pinned gpui_windows/direct_write.rs `generate_font_fallbacks` and
`layout_line_without_separators`. Zed Industries Apache-2.0 attribution remains.

Explicit policy/file leases and weak C3 selectors replace source Arc ownership;
bundled source mappings, bounded family lists and identity-based cache keys are
original. Shared native factory/loader context fixes in-memory fallback while
preserving explicit per-file registration lifetimes. Unavailable named targets
keep the system tail, while primary-family resolution stays strict. Full primary
resolution/aliases, metrics/cache services and broad qualification remain.
See [API](font-fallbacks.md) and [T121 evidence](validation-history.md#validation-t121).

## T122 retained metric/query service

FontId, cached FontMetrics, primary glyph bounds/advances, em/ch helpers and the
separate actual `layout_width` distinction follow the already pinned GPUI
text_system.rs. Native design-unit conversion follows the pinned Windows
direct_write.rs. Zed Industries Apache-2.0 attribution remains. Checked C3
service/epoch IDs, explicit primary/policy pins, bounded copied query caches and
clear/close lifetime guards are original. No Arc/RwLock or implicit retention is
claimed. The new m/zero/OS/2-v2 font is generated from original project outlines.
Retained line/provider/resolution services and broad qualification remain.
See [API](text-system.md) and [T122 evidence](validation-history.md#validation-t122).

## T123 primary-font resolution

Default ten-font order and direct/missing/fallback lookup behavior adapt pinned
GPUI text_system.rs `TextSystem::new` and `resolve_font_uncached` (same revision
as T122). Zed Industries Apache-2.0 attribution remains. Full fallback selectors
retain their own properties; resolved fallback entries are not direct candidates.
Bounded FIFO replacement, mutable copied configuration, explicit file/policy
pins, checked fresh weak requests and faults instead of source panic are original
C3 choices. Family aliases remain separate. See [API](text-system.md).

## T124 exact family aliases

`font_name_with_fallbacks` adapts the already pinned GPUI text_system.rs helper,
and the read-only icon-title LOGFONT query follows the pinned Windows
`get_system_ui_font_name`. Zed Industries Apache-2.0 attribution remains.
Consistent native expansion, logical C3 cache identities, copied process snapshot
and strict malformed-value fallback are documented C3 policies. Independent
Windows SDK facts check the private LOGFONT layout/action/conversion flag.
No new font or runtime dependency is incorporated. See [API](text-system.md).

## T125 independently retained lines

Selected original-shape line reuse and copied geometry contracts follow the
already pinned GPUI text_system.rs and line_layout.rs. Zed Industries Apache-2.0
attribution remains. The C3 TextLine is an explicit lease owner of a private native
layout, not Arc. Independent line/font epochs, copied source/fonts/cluster data,
explicit policy/file pins and preflight close are original C3 lifetime policy.
No full glyph facade, previous/current-frame cache or retained-line paint is
claimed in this slice. See [API](retained-lines.md).

## T126 previous/current unwrapped line cache

Map promotion, usage append rules, truncation and frame turnover adapt the
already pinned LineLayoutCache in GPUI line_layout.rs. Zed Industries Apache-2.0
attribution remains. Explicit C3 lease owners, canonical selector/options keys,
32-per-frame/128-use bounds, typed cache/font/frame indices and stale-index faults
are documented C3 policies. Wrapped cache and force-width glyph adjustment are
not claimed. See [API](line-cache.md).

## T127 independently owned wrapped lines

Original-layout retention and min(original,wrap-width)/row-count dimensions adapt
WrappedLineLayout from the already pinned GPUI line_layout.rs, copyright Zed
Industries, Apache-2.0. The existing pinned ICU/greedy cluster plan remains in use.
Explicit C3 wrapper/child leases, checked optional-width values, copied plans and
independent font-clear lifetimes are original integration policy. Wrapped cache
and row geometry/paint are not claimed. See [API](wrapped-lines.md).

## T128 wrapped frame maps and staged admission

Selected current/previous wrapped-map promotion, underlying-line reuse and dual
usage rules adapt the pinned GPUI LineLayoutCache in line_layout.rs, Zed Industries,
Apache-2.0. The C3 key additionally includes max_lines (the pinned source CacheKey
omits it). Typed frame indices, bounds and all-or-nothing staged original/wrapper/
caller ownership are explicit C3 policies. No force-width glyph mutation or row
paint is claimed. See [API](line-cache.md).

## T129 immutable font collections and typed source pins

Selected Windows collection construction aggregates native font sets, following
the already pinned GPUI gpui_windows/direct_write.rs add_fonts path. Zed Industries
Apache-2.0 attribution remains. The explicit public C3 FontSet, per-file pins,
read-only installed snapshot, weak source-kind identity and private SourcePin are
original integration policies. The pinned SDK independently provides method slots
for collection GetFontSet and builder AddFontSet, plus the collection interface ID.
The original bold TTF fixture encodes its own 700 weight/style and 900-unit advances;
no external font is redistributed. Global provider/generation work remains.

## T135–T140 behavior references

Original shaped-run/glyph/font metadata follows the pinned GPUI text_system.rs and platform text contracts, copyright Zed Industries, Apache-2.0. Common app-context operations follow pinned gpui.rs; focus containment/trap behavior follows pinned window.rs and element contracts. Explicit bounded C3 leases, checked non-owning element focus views, trap tokens and atomic copied display snapshots are adaptation policies. Windows display facts and physical font slots use the pinned SDK. The lexical inventory preserves all upstream source/hash identities and attribution; no upstream font/source is relicensed. Verification-wave tooling is original project workflow infrastructure. See the feature API and validation documents.

## T141–T144 glyph/context/focus references

The singleton color-translation probe follows pinned gpui_windows direct_write.rs; declared image formats and successful translation remain independent. GPUI text_system.rs metric helpers are reviewed in docs/metric-api-review.md. Common window access follows pinned gpui.rs AppContext; explicit focus identities/tab behavior follow pinned window.rs. Zed Industries Apache-2.0 attribution remains. Bounded C3 leases, copied per-glyph diagnostics, trap tokens and runtime guards are adaptation policy. Independent MSVC SDK dispatch verifies Face4 same-interface overload order; native SDK ABI stays private.

## T145/T146 physical raster and route references

Physical singleton rendering recommendations/analysis and flat COLR selection follow pinned GPUI Windows direct_write.rs and core RenderGlyphParams. The copied A8/linear-color model deliberately differs from source BGRA/system gamma. Current-window lookup follows pinned app.rs; synchronous C3 READY insertion seeding is an explicit adaptation. Zed Industries Apache-2.0 attribution remains. C3 packed-output ownership, bounded admission and private generational routing are original policies; SDK facts verify the private native ABI.

## T148–T150 visual scopes, sprites and mutable borrow

Visual selection/construct/root/focus rules follow pinned gpui.rs/async_context.rs; GpuiBorrow notify-on-drop follows pinned app.rs. Zed Industries Apache-2.0 attribution remains. Expiring C3 views, staged root owners, reserved exit notification authority and explicit flush are adaptation policies. Immutable raster resources/typed sprite epochs and atomic upload/paint reuse the C3 A8/linear-color renderer. Positive four-by-one placement quantization follows pinned window.rs; negative floor split is explicitly C3 policy, not a source parity claim.

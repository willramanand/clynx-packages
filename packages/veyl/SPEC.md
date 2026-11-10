# GPUI C3 experiment

## §G

Explore idiomatic C3 native UI: wgpu-native binding/ownership layer + incremental
GPUI architecture/behavior port; small working demos before broad parity.

## §C

- Separate project; Helios/Vortex unchanged.
- User authorizes fast experimental iteration; broad qualification deferred.
- C3 compiler v0.8.5_1 + wgpu-native v29.0.1.1 pinned locally; no global installs.
- GPU implementation reused as native binary, not rewritten. No browser.
- First executed platform Windows x64; macOS/Linux adapters pending.
- C3 owns GPU descriptors/device/pipeline/frame submission/cleanup through generated
  private raw ABI subset. Native C only Win32 window/input + verification facts.
- Raw ABI subset49functions/122types/40initializers ≠ complete wgpu API.
- C3 no implicit destructor/copy hook; scoped cleanup ≠ compiler-enforced RAII.
- First UI borrows GPUI architecture; no GPUI source/API/component parity claim.
- First text bitmap ASCII; T12 DirectWrite shaped single lines + grayscale atlas; bounded editing + IMM adapter added; real IME/accessibility qualification deferred.
- Native input ! bounded ordered normalized events; navigation/activation/edit keys + owned scalar/composition packets; full key map + broader IME remain.
- No runtime network services, telemetry, package fetching or incidental downloads.

## §I

- I.build: `./tools/build.ps1 [-Target windows-x64] [-Checks]` → target-selected local executable(s) under build/target; library/example/test entrypoints separate.
- I.run: `./tools/run.ps1` → interactive native demo; `-Smoke` → bounded real GPU frames then exit.
- I.check: `./tools/check.ps1 [-Headless]` → separate focused checks + compile-fail/tooling/ABI checks, safe+unchecked; full mode adds Win32 input + native smoke; `./tools/check-portable.ps1` → core/UI without native backend linkage.
- I.ownership: typed `Owner{T}`/`Weak{T}` + explicit clone/take/release/upgrade;
  registry owns stable slots + independent lease tokens; assignment aliases lease.
- I.gpu: typed renderer wrapper, C3 quad slices, explicit close + scoped cleanup; poll wait + optional uint millisecond interval (uint::max indefinite); key_decision(owner,KeyTicket,consumed) resolves native key translation.
- I.bindings: `python tools/bindings/wgpu.py [--check]` → source-pinned raw C3 subset + independent C ABI/default verification; `python tools/bindings/dwrite.py [--check]` → SDK-pinned COM slots; VS LLVM/Python development tools only.
- I.ui: retained typed state + transient element descriptions → layout/scene/hit testing.
- I.entities: typed Store/Entity/WeakEntity + checked scoped Context read/set/notify; App flush/invalidation + cancellable typed weak observers. Initial value-state subset, no Rust lifetime guarantee.
- I.elements: keyed value descriptions → scoped Frame build/layout/prepaint/paint/commit; typed transient Node + persistent ElementId; committed quad/hit output + identity-based pointer dispatch.
- I.scroll: Element.clip/scroll_y + scoped Scene clip; keyed scroll_info and Tree.scroll pixel deltas; nested residual routing + native vertical-wheel events.
- I.input: typed Event/Batch + bounded native queue, validated ABI/normalization; copied KeyText preview + checked KeyTicket decision boundary; Tree.dispatch, focus/focused/window_focus + key activation; TEXT Scalar values + edit keys; copied contextual Keymap sequences + explicit-clock Resolver and Tree.key_chords/expire_chords/chord_wait ordered command/replay values; same Action values as pointer input.
- I.layout: row/column value descriptions; pixel/percentage/content lengths, min/max bounds, opt-in weighted grow/shrink, alignment/justification; measured text + nested content; root viewport authoritative.
- I.text: UTF8 shaped_label values → private Windows DirectWrite shaping/rasterization → bounded frame-owned grayscale atlas; C3 owns native scoped cleanup + wgpu upload; legacy bitmap labels remain explicit.
- I.platform: portable runtime/window/text/surface contracts + capability values; target-selected implementations, Windows first; absent backend rejects explicitly before building; no inferred macOS/Linux support.
- I.architecture: responsibility-based source groups; examples + tests separate from library; target manifest selects backends; generated ABI code colocated with backend/verification consumers.
- I.editing: bounded copied UTF8 Buffer values + checked byte selections; atomic insert/replace/delete, Unicode17 extended grapheme navigation, explicit edit result/revision; bounded explicit History undo/redo; IME/visual-bidi/word movement remain.
- I.clipboard: thread-checked typed Service.read(caller_slice)/write(UTF8); selected Windows scoped Unicode adapter; copy/cut/paste via injected service, headless tests use mocks only.
- I.composition: copied portable Session.begin/update/preview/commit/cancel; bounded scalar-boundary preedit separate from grapheme-boundary committed Buffer; keyed widget + explicit History commit; scoped Windows IMM adapter, typed target/caret settings through renderer; actual IME/language review pending.
- I.actions: value listener declarations in element descriptions; committed keyed ancestor capture/bubble routes; checked route iteration + explicit propagate/stop, bubble stops by default; no retained raw callback state.
- I.images: typed explicit image registry/owner/weak values; copied straight-alpha sRGB RGBA8 + strict QOI/selected Windows PNG/JPEG byte decode, frame-owned color atlas and clipped quads; no automatic file I/O/network service implied.

## §V

V1: every completion claim ! executed evidence; bootstrap ≠ full port.
V2: ordinary handle copy aliases lease; only clone allocates independent lease/ref.
V3: expired/foreign/released lease ! reject before payload/native access; final release destroys once.
V4: weak handles never extend payload lifetime; upgrade validates generation + creates own lease.
V5: registry ! outlive handles; registry objects address-stable; UI/registry/GPU API main-thread only.
V6: cleanup ! reverse ownership order on normal/error exits; take clears source; no panic cleanup guarantee.
V7: C3 GPU frontend ! checked lengths, partial-init cleanup, balanced scoped frame resource release; Win32 adapter only window/input; resize/zero-size handling.
V8: normal demo ! demand-driven redraw; smoke ! three presented frames or10s timeout; real GPU render/present/error status.
V9: required lifetime checks ! normal runtime branches; release/safe-mode switches cannot remove them.
V10: public generic read/write ! reject disposable payloads at call site; typed resource adapters use private validated access.
V11: generated raw bindings ! pinned header identities + C/C3 layout/default checks; known unimplemented native exports excluded. Request callback contract ! source-pinned, not inferred from headers.
V12: entity scopes ! runtime app/store/thread/lease/generation validation; writers exclusive, readers shared; scope pins payload; copied context rejects after scope exit.
V13: notifications coalesce per entity; flush only outside scopes, no recursive flush; each flush snapshots notifications/subscriptions, callback-generated work waits next flush.
V14: subscriptions hold weak subject/observer; cancellation/retirement skips stale delivery; running callback state retained until return; reused subscription slot rejects old token authority.
V15: Context.set ! writable scope + notification admission before commit; regular error exits release access guards, committed writes/notifications retained; readonly scopes reject mutation.
V16: element frame ! checked tree/app/thread/epoch + build→layout→prepaint→paint→commit order; copied Node/Frame rejects after exit; normal/fault scope exit aborts uncommitted work.
V17: stable element identity ! exact keyed ancestor path, independent of sibling order; duplicate sibling keys reject; omission on successful commit retires identity; reappearance/reparenting cannot revive stale generation.
V18: publish element identities/hits/quads together only after successful paint; aborted/failed frame preserves prior committed output/state; prepaint hit order follows tree paint order.
V19: element descriptions ! bounded nodes/depth/copied text, labels paint exactly admitted bytes, finite nonnegative layout dimensions; pointer activation ! matching live press/release identity + action; removal/cancel clears press, reorder cannot redirect activation by position/action alone.
V20: native primary press/release ! preserve order/individual positions across multiple clicks per poll; normal release ! finish state before capture-loss callback; capture cancellation clears down without synthesizing activation.
V21: tree paint/hit regions ! same viewport/ancestor clip intersection; partial solid/bitmap quads cropped geometrically; invisible content consumes no quad/hit capacity; scoped Scene clips restore on normal/fault exit.
V22: vertical scroll ! keyed offset/range retention, finite deltas, clamping to measured direct-child extent; rebuild/shrink clamps candidates only, aborted frames preserve prior state; removal/reappearance resets scroll.
V23: wheel ! deepest committed visible scroll region first, same-sign residual to scrolling ancestors despite float rounding; consumed motion invalidates + cancels press; stale committed hit/scroll routing blocked + pointer activation suppressed until successful commit.
V24: native wheel ! preserve individual fractional signed deltas + screen→client positions in event order; poll drains bounded owned batch; C/C3 event/batch layouts/constants independently checked.
V25: input ! validate kind/key/modifiers/finite fields/count before publishing typed batch; overflow latches explicit error, no partial activation; poll stops at ticketed key decision; demo rebuilds CPU geometry between ordered events, GPU presents final frame once per poll.
V26: focus ! live keyed visible enabled action target, committed tree order Tab/Shift+Tab; pointer focus + programmatic checked focus; reuse/removal/clipping/disable cannot redirect focus or held activation; Tab/focus change/blur/resize cancel held input, including one-target Tab wrap.
V27: Enter/Space ! one activation on matching initial-down/up identity/action/key; repeat cannot multiply activation; unfocused window/modifier shortcuts/keyup without arm cannot activate; focus ring clipped with content, failed frame cannot publish focus candidates.
V28: layout ! finite nonnegative measured/resolved sizes; row/column gaps/padding + explicit pixel/percentage/content sizing; min/max before weighted positive free-space distribution; bounded items freeze, residual redistributes; no implicit shrinking without opt-in.
V29: content sizing ! bottom-up child/text measurement; percentages resolve against final parent content box, intrinsic percentage contribution zero before constraints; root uses viewport; layout failure/abort cannot publish geometry/identity/focus/scroll candidates.
V30: shaped text ! strict UTF8→UTF16 validation, bounded size/input/raster/cache capacity, native shaping metrics/overhang used for layout/paint; no splitting UTF8 by bytes; COM layout/format/factory/glyph analysis released on ordinary/fault exits.
V31: atlas ! frame-owned copied pixels + exact text/size cache keys; failed frame cannot mutate committed atlas; clipped text adjusts atlas coordinates with geometry; GPU descriptor/default ABI checks + finite bounded UV validation before native upload.
V32: portable core/UI/input/scene/text-cache code ! no OS/raw ABI imports; native window/input/text/surface details isolated in selected backend; platform capabilities report implemented subset only.
V33: source selection ! explicit common+target groups, one runtime/window/text/surface implementation; examples/test entrypoints excluded from library; unsupported target fails before compiler/native tool execution.
V34: editing ! valid single-line UTF8 within capacity; anchor/caret only extended-grapheme byte boundaries; malformed/overflow/revision-exhausted edit preserves value+selection; replacement snapshots aliased source before mutation; copied buffer independent.
V35: editing ! ordered selection bounds for replacement, directional anchor for extension; logical grapheme navigation/deletion never splits encoded scalar/cluster; text revision changes only on changed content, no-op/selection-only operations preserve revision.
V36: single-line text admission ! reject C0/C1 controls + Unicode LS/PS consistently before layout/edit commit; malformed or multiline input cannot enter text atlas/editor.
V37: edit history ! bounded snapshots + exact current content/revision validation; failed edit leaves buffer/history unchanged; new content edit drops redo branch; undo/redo restore selection but issue new text revision; untracked content edits reject history use.
V38: native text ! ordered validated Unicode scalar events; UTF16 pairs combine, malformed units emit replacement; focus/cancel/resize/Escape clear pending surrogate; native text does not activate buttons; editing dispatch requires explicit active focus eligibility.
V39: text geometry ! checked UTF8 byte↔UTF16 scalar boundaries; shaping-backed caret/hit/selection geometry returned as copied C3 values; finite fields + bounded regions; no position inside surrogate/UTF8 encoding; COM references released after queries.
V40: editable element ! keyed live visible enabled focus eligibility; Enter/Space text target cannot arm button activation; caret/selection/text share content clip + keyed horizontal reveal; text hit queries use copied committed text/geometry, aborted frame cannot replace them; empty/edge caret retains visible stroke when space permits.
V41: editable text ! layout width independent of atlas tile width; raster only visible bounded regions, adjacent paint chunks cannot double-blend; tile cache identity includes region and exact text/size, shared text bytes not duplicated per tile.
V42: clipboard ! scoped native clipboard/global-memory locks + explicit transfer only after successful set; bounded strict UTF16/UTF8 conversion + caller-owned output; cut deletes only after successful copy; failed clipboard operation leaves editor content/history unchanged; inactive targets never invoke service.
V43: editing ! pinned Unicode17 UAX29r47 extended grapheme boundaries for selection/navigation/deletion; combining/ZWJ/RI/Indic sequences stay whole; edits snap merged-cluster caret before atomic publication; source hash/license + official conformance cases retained.
V44: composition ! copied provisional text separate from committed Buffer/history; begin captures text/revision/selection; divergence rejects update/preview/commit; cancel preserves committed state; final result replaces captured selection in one history edit; invalid/capacity/history/revision failure preserves session+model.
V45: composition packets ! bounded owned UTF8 payloads + scalar-boundary byte cursors; native IMM context scoped, exact byte counts + strict surrogate conversion; ordered result before following preedit; normalization failure cannot publish partial batch; large queues explicitly allocated.
V46: composing field ! keyed focus + explicit start gates provisional/result packets; blur/cancel/resize/target change/escape/tab reject late results until new start; committed model/history isolated until finalization; provisional underline/selection/caret share clip/reveal; failed frame preserves prior display geometry; stage controller/session with entity admission.
V47: native IME settings ! copied target identity + finite clipped client caret rectangle; disabled/changed target cancels native composition before context reassociation; scoped candidate/cancel context cleanup on all paths; no IMM handles escape backend; unavailable input method cannot block ordinary editing.
V48: colors ! packed sRGB decoded once into linear RGB; alpha/coverage remain linear; renderer selects supported sRGB surface explicitly for linear blending/output encoding; unsupported output rejects instead of silently changing transfer behavior.
V49: keys ! portable named key values independent of text scalars; exact known modifiers + unknown rejection in unchecked builds; Win32 letters/digits/function/navigation mapping verified; system close/menu shortcuts preserved; Super-modified keys cannot trigger editor commands/button activation.
V50: action routes ! listener/identity publication atomic with frame; capture root→target then bubble target→root, bubble stops unless explicitly propagated; route tied to tree + committed epoch + live target/handler generations; committed rebuild rejects old route, aborted rebuild preserves it; bounded duplicate-free listeners + runtime checks in unchecked builds.
V51: key bindings ! copied bounded map + exact stroke/modifiers, nearest committed ancestor context before global; replacement/removal versioned atomically; consumed bindings cancel held activation; match→action checks frame/focus/map before delivery; no matching during composition, blur or stale layout; conservative text-entry stroke gate until key/text correlation exists.
V52: flex shrink ! explicit finite nonnegative weights scaled by resolved main-axis bases; min/zero floors freeze, remaining deficit redistributes; gaps/nonshrinking items retain size, unresolved deficit stays overflow; row/column and failed-frame publication rules unchanged.
V53: wrapping ! finite nonnegative line gap, stable sibling-order lines split on resolved pre-flex bases; oversized first item stays on its line; flex/justify per line, cross-align within natural line extent; content cross sizing uses assigned main dimension, intrinsic cross percentages contribute zero; root viewport authoritative; scroll/hit/paint and aborted-frame publication remain consistent.
V54: responsive intrinsic sizing ! wrapping cross extents propagate through content-sized ancestors before publication; recompute natural bases independent of allocated grow/stretch and zero intrinsic percentage contribution; deterministic bounded reconciliation, explicit failure on nonconvergence; final geometry alone drives hits/paint/scroll; failure preserves prior commit.
V55: rounded fills/borders ! finite nonnegative radius/stroke, clamp to half smallest dimension; clipping preserves original shape coordinates, not a newly rounded crop; analytic coverage multiplies linear alpha; zero-radius solids/text retain behavior; checked C3 quad/shader layout and failed-frame publication; child clips/hits remain explicitly rectangular.
V56: positioning ! absolute children excluded from intrinsic/flex/gap/line formation; relative offsets retain original flow space; finite signed pixel/percentage insets resolve against parent content box; leading edge wins, opposing edges stretch only content dimensions within min/max; root viewport authoritative, declaration paint order retained; final positioned bounds shared by descendants/scroll/hits/paint, failure cannot publish.
V57: image resources ! checked stable registry/thread/lease identity, explicit clone/take/release + weak upgrades; admission copies exact bounded RGBA8 bytes; frame admission copies pixels without retaining caller alias, cache identity cannot revive released/reused resources; atlas/run expiry/capacity failures cannot publish; sRGB RGB decoded once by image texture, straight alpha remains linear; clipped UVs preserve source region.
V58: QOI decode ! exact bounded header/dimensions/channel/color-space/packet/pixel/end validation before codec allocation; force straight RGBA8 with sRGB contract; initial palette/run and all opcode results match independent byte fixtures; malformed/truncated/run-overflow/extra input rejects without resource admission; reused codec cleanup on every regular exit.
V59: native image decode ! selected private platform seam, bounded encoded bytes/dimensions + copied straight RGBA8 output; SDK GUID/vtable facts independently verified; scoped COM init/objects/borrowed memory stream balanced on success/failure, existing apartment preserved; unsupported animation/profile policy explicit, no inferred other-OS support; image admission only after complete decode.
V60: item cross alignment ! inherited unless explicitly overridden; stretch affects content dimensions only within constraints, start/center/end use final nonnegative line cross space; wrapped stretch uses natural line extent; cross alignment cannot alter main-axis flow, keyed identity or aborted-frame publication.
V61: Kit label buttons ! checked copied theme/style values + one admitted keyed element; disabled overrides selected/interactive styling and cannot activate/focus; selected ! app-controlled, no implicit toggle; static label alignment uses final content width without changing text-field geometry; helper failure admits no partial control.
V62: chord resolver ! bounded copied sequences + exact contextual precedence; ambiguous exact command waits for longer sequence or explicit deadline; mismatch/expiry emits fallback then unmatched suffix in original order; repeat cannot advance pending sequence/deadline; map/context change cancels stale buffered authority; invalid clock/map/input preserves resolver; no native text suppression inferred.
V63: native poll ! explicit finite timeout or indefinite wait, queued/dirty input bypasses wait; timeout returns live empty batch, queued messages remain ordered, wait failure ! platform error; waiting never requires busy polling; raw wait API private.
V64: tree chords ! captured keyed focus/context + checked lifecycle generation; ordinary commits retain matching pending target, focus/blur/resize/scroll/composition/cancel retire it; failed chord replays bounded key-down/up/repeat packets in original order, then current event retried against resulting focus; command delivery revalidates map/sequence/context/frame/lifecycle; text-producing sequences excluded until native text correlation.
V65: native key text ! copied UTF8 preview from nonmutating translation; opaque window/sequence ticket pauses native message translation until explicit consumed/pass decision; consumed key never translated, pass translates once; stale/foreign/duplicate decision rejects, unacknowledged poll faults; independent text/IME untouched; dead/character-preferred input cannot be mistaken for safe printable command.

## §T

id|status|task|cites
T1|x|Pin local tools/dependencies; architecture/API/provenance + build scripts|V1,I.build
T2|x|Typed ownership/weak lease prototype; safe+unchecked runtime checks pass; disposable payload copy rejected at compile time|V2,V3,V4,V5,V6,V9,V10,I.ownership,I.check
T3|x|C3 scene/state/layout/click demo through real wgpu-native window;3frames/0GPUerrors + native increment/reset/maximize/Escape observed|V1,V6,V7,V8,I.gpu,I.ui,I.run
T4|x|Generated C3 raw40functions/99types/30initializers + C3 GPU lifecycle;768ABI/194defaults + checks/smoke/nativeinteraction pass; public ownership API preserved|V1,V3,V6,V7,V9,V10,V11,I.gpu,I.bindings
T5|~|Port selected GPUI entity/context/element behavior with pinned upstream mapping; current slice T42; remaining printable shortcut replay/richer layout/render/resources remain, real IME/clipboard review pending; full-port inventory docs/port-inventory.md|V1,V4,V5,I.ui,I.entities,I.elements,I.scroll,I.input,I.layout,I.text,I.editing,I.clipboard,I.composition,I.actions,I.images
T6|~|Port selected GPUI Kit components: first scoped label Button/theme T38; remaining components/native macOS/Linux adapters/qualification open|V1,I.ui
T7|x|T5 entity/context slice: checked scoped value access, typed weak observers/deferred notification/invalidation; counter+metrics adoption; safe+unchecked checks/native interaction pass|V1,V2,V3,V4,V5,V6,V8,V9,V10,V12,V13,V14,V15,I.entities,I.ui
T8|x|T5 element slice: checked phases, scoped builder, exact keyed identity + retained press/count state, committed hit/paint output; safe+unchecked/native checks + reorder/drag/resize review pass|V1,V5,V6,V8,V9,V16,V17,V18,V19,V20,I.elements,I.entities,I.ui,I.gpu
T9|x|T5 overflow slice: shared paint/hit clipping, keyed vertical scroll, nested wheel routing + native wheel adapter; safe+unchecked checks/GPU smoke/native scroll+selection review pass|V1,V5,V6,V8,V9,V16,V17,V18,V19,V20,V21,V22,V23,V24,I.scroll,I.elements,I.ui,I.gpu,I.run
T10|x|T5 input/focus slice: ordered native events, typed batch, keyed Tab focus/Enter/Space actions; safe+unchecked/native queue checks/GPU smoke + keyboard/pointer review pass|V1,V5,V6,V8,V9,V16,V17,V18,V19,V20,V21,V23,V24,V25,V26,V27,I.input,I.elements,I.scroll,I.gpu,I.run
T11|x|T5 layout slice: rows, constrained pixel/percentage/content sizing, measured nested content, weighted grow/alignment; focused geometry/transaction checks + safe/unchecked/native smoke + pointer/reorder review pass|V1,V16,V18,V19,V21,V22,V26,V28,V29,I.layout,I.elements,I.scroll,I.input,I.run
T12|x|T5 text slice: private DirectWrite shaping/rasterization, strict Unicode decoding, transactional grayscale atlas + C3 GPU sampling; native text/ownership/geometry + safe/unchecked/GPU checks; live Latin/Greek/Hebrew/Arabic/CJK/emoji review T24; broader font/language qualification deferred|V1,V3,V5,V6,V7,V9,V11,V18,V19,V21,V28,V29,V30,V31,I.text,I.layout,I.gpu,I.bindings,I.check
T13|x|Reorganize core/UI/input/text/render/platform modules, examples/tests/tooling; target-selected portable contracts + explicit capabilities; headless safe/unchecked + no-native-linkage core/UI + architecture/source-selection checks pass; native/visual review pending|V1,V3,V5,V6,V9,V11,V32,V33,I.architecture,I.platform,I.build,I.check
T14|x|T5 editing model: bounded UTF8 value buffer, checked directional selection, alias-safe transactional replacement/deletion, scalar navigation/revision, bounded undo/redo; portable + Windows headless safe/unchecked regressions pass; widget/IME remain|V1,V9,V30,V32,V34,V35,V36,V37,I.editing,I.check
T15|x|T5 text input: scalar events, extended edit keys, Win32 UTF16/UTF32 assembly, model command/undo routing; native decoder/normalization/ABI + safe/unchecked regressions, live basic typing/navigation/undo review T22/T23 pass; literal Unicode helper unverified, broader keyboard/IME deferred|V1,V9,V24,V25,V26,V27,V32,V34,V35,V37,V38,I.input,I.editing,I.platform,I.check
T16|x|T5 text geometry: private DirectWrite caret/hit/selection queries, portable copied values + checked UTF8/UTF16 positions; Windows headless + portable safe/unchecked geometry/cleanup/Unicode regressions pass; widget integration follows|V1,V9,V30,V31,V32,V34,V39,I.text,I.editing,I.platform,I.check
T17|x|T5 editable element: clipped caret/selection, committed hit geometry, focus-kind routing + demo typed editor/history integration, visible text tiles; headless safe/unchecked + portable regressions, live basic caret/click/drag/select-all/typing/undo review T22/T23 pass; broader interaction qualification deferred|V1,V9,V18,V21,V26,V27,V34,V37,V38,V39,V40,V41,I.elements,I.input,I.text,I.editing,I.check
T18|~|T5 clipboard: portable typed service + Win32 strict scoped text adapter, Ctrl+C/X/V controller/demo; mock-only safe/unchecked + native cleanup fault checks pass; real clipboard untouched, live review pending|V1,V5,V6,V9,V15,V32,V34,V37,V38,V40,V42,I.platform,I.input,I.editing,I.clipboard,I.check
T19|x|T5 grapheme editing: pinned Unicode17 properties + 766 official conformance cases, portable extended boundaries, cluster-safe model/controller; offline generation + Windows headless/portable safe/unchecked checks pass; live widget review remains T17|V1,V9,V11,V30,V32,V34,V35,V37,V39,V40,V43,I.editing,I.text,I.bindings,I.check
T20|x|T5 portable composition model: copied preedit/preview, captured selection/revision, atomic final history edit + cancellation/divergence; Windows headless + portable safe/unchecked checks pass; native IME events/widget/candidate positioning remain|V1,V9,V32,V34,V35,V36,V37,V43,V44,I.composition,I.editing,I.check
T21|x|T5 owned composition transport: typed payloads + Win32 scoped IMM query adapter/lifecycle; fake IMM/strict UTF16/normalization + Windows headless/portable safe/unchecked checks pass; live IME/widget integration remains|V1,V5,V6,V9,V11,V24,V25,V32,V38,V44,V45,I.input,I.platform,I.composition,I.check
T22|x|T5 composing field/controller: keyed lifecycle gate, provisional display/underline/scalar caret, final history edit + demo staged entity integration; headless safe/unchecked, native lifecycle/GPU smoke + live basic widget review pass; native candidate/real IME review remains|V1,V9,V15,V18,V21,V26,V34,V37,V39,V40,V43,V44,V45,V46,I.elements,I.input,I.editing,I.composition,I.check
T23|x|T5 IME focus/candidate adapter: committed clipped caret + typed target settings, renderer/window seam, scoped native cancellation/association/candidate positioning; fake OS + safe/unchecked/native/GPU + live basic focus/edit checks pass; actual IME language/TSF qualification remains|V1,V3,V5,V6,V9,V11,V18,V21,V26,V32,V39,V40,V45,V46,V47,I.platform,I.input,I.text,I.composition,I.gpu,I.check
T24|x|T5 color correctness: shared linear color values + packed sRGB decode, explicit sRGB surface selection; safe/unchecked byte-ramp/transfer/format regressions + GPU smoke/live palette/mixed-script/scroll review pass; broad color/output qualification deferred|V1,V9,V11,V31,V32,V48,I.ui,I.gpu,I.check
T25|x|T5 broader named keyboard packets: A-Z/digits/F1-F24/navigation/locks + Super modifier, centralized validation, private native mapping/system-key delivery; safe/unchecked mapping/ABI/modifier/native Alt+Q/Alt+F4/GPU checks pass; layout-specific punctuation/numpad/IME keys remain|V1,V9,V11,V24,V25,V26,V27,V32,V38,V46,V49,I.input,I.editing,I.platform,I.check
T26|x|T5 committed action routing: value listener descriptions, keyed capture/bubble path, explicit propagation + stale-snapshot checks, demo button adoption; safe/unchecked order/stop/rebuild/abort/identity/capacity + native/GPU/live click/key/reorder checks pass|V1,V5,V9,V16,V17,V18,V19,V26,V32,V50,I.actions,I.elements,I.entities,I.ui,I.check
T27|x|T5 contextual command bindings: copied revisioned map, committed context tags, nearest-scope matching + repeat policy, checked match→action handoff, conservative text/composition guards + demo shortcuts; safe/unchecked/native/GPU/live scoped shortcuts/typing/undo pass; chords/DSL/key-text correlation remain|V1,V5,V9,V16,V17,V18,V25,V26,V27,V32,V46,V49,V50,V51,I.actions,I.input,I.elements,I.editing,I.check
T28|x|T5 opt-in flex shrink: scaled resolved-basis weights, min freezing/deficit redistribution, fixed/gap overflow policy; safe/unchecked row/column/percent/content/bounds/rollback, native/GPU + live narrow-window/hit review pass|V1,V9,V18,V19,V21,V22,V28,V29,V32,V52,I.layout,I.elements,I.scroll,I.check
T29|x|Pinned full-port planning inventory:46GPUI root declarations/70public Kit modules +30core behavior families, explicit partial/missing/unqualified scope; source identities recorded; no API/parity claim|V1,I.architecture,I.platform
T30|x|T5 explicit row/column wrapping: bounded stable line planning, per-line flex/justify/cross alignment, content cross measurement and shared scroll/hit/paint; focused safe/unchecked + native/GPU/live resize/click/reorder/wide-row review pass; broader intrinsic propagation remains|V1,V9,V16,V18,V19,V21,V22,V28,V29,V32,V52,V53,I.layout,I.elements,I.scroll,I.check
T31|x|T5 responsive intrinsic reconciliation: wrapping cross measurements through content ancestors, bounded convergence and final-only publication; nested/transposed/deep resize, final hit/paint/scroll and safe/unchecked/native/GPU checks pass|V1,V9,V16,V18,V19,V21,V22,V28,V29,V32,V53,V54,I.layout,I.elements,I.scroll,I.check
T32|x|T5 rounded fills/inset borders: portable shape descriptors, crop-preserving analytic GPU coverage, element styling and clipped focus outlines; focused safe/unchecked/native/GPU + live visual/mouse/key/scroll review pass; pixel-readback/broad rendering qualification remains|V1,V6,V7,V9,V18,V19,V21,V31,V32,V48,V55,I.gpu,I.ui,I.elements,I.check
T33|x|T5 relative/absolute positioning: typed signed edge insets, out-of-flow measurement/flex, constrained opposite-edge fill and shared final geometry; focused safe/unchecked/native/GPU checks + live anchored resize/Add review pass|V1,V9,V16,V18,V19,V21,V22,V28,V29,V32,V53,V54,V56,I.layout,I.elements,I.scroll,I.check
T34|x|T5 decoded RGBA image resources/rendering: checked typed ownership, copied frame atlas, clipped contain/cover/stretch + private sRGB GPU texture; focused safe/unchecked/native/GPU + live alpha/update/scroll review pass; file decode/SVG/cache beyond frame remain|V1,V2,V3,V4,V5,V6,V7,V9,V18,V19,V21,V31,V32,V48,V57,I.images,I.gpu,I.ui,I.elements,I.architecture,I.check
T35|x|T5 bounded QOI byte decoding: strict preflight + reused pinned C3 codec/initial-run palette normalization, RGBA publication and independent opcode/alpha/truncation/bounds fixtures; portable/native safe+unchecked + decoded-demo GPU checks pass; PNG/JPEG/SVG/providers remain|V1,V5,V6,V9,V32,V48,V57,V58,I.images,I.check
T36|x|T5 Windows native PNG/JPEG decode: private WIC seam,66SDK facts,35original fixtures + shared admission/failure/apartment/resource checks; safe+unchecked/native/GPU + live embedded PNG review pass; broader color/animation/paging, other OS codecs/providers remain|V1,V5,V6,V9,V11,V32,V48,V57,V59,I.images,I.platform,I.bindings,I.check
T37|x|T5 per-item cross alignment: inherited/explicit start/center/end/stretch across row/column/wrapped layouts, natural control width + constrained sizing; portable/native safe+unchecked geometry/rollback + native/GPU checks pass|V1,V9,V16,V18,V19,V21,V22,V28,V29,V32,V53,V54,V60,I.layout,I.elements,I.check
T38|x|T6 first scoped Kit label Button/theme values: neutral/primary/secondary/danger/ghost variants, sizes, selected/disabled styling, centered static labels, keyed pointer/keyboard/action integration; portable/native safe+unchecked + live/GPU checks pass; icons/tooltips/loading/a11y and broader Kit remain|V1,V9,V16,V18,V19,V21,V26,V28,V29,V32,V48,V60,V61,I.ui,I.elements,I.input,I.actions,I.architecture,I.check
T39|x|T5 copied key sequences + portable deadline resolver: exact/prefix scope precedence, ambiguous fallback, ordered unmatched replay, repeat/cancel/map/context/clock guards; portable/native headless safe+unchecked checks pass; tree/native timeout + text correlation integration follows|V1,V9,V25,V32,V49,V51,V62,I.actions,I.input,I.check
T40|x|T5 native deadline wakeup: typed optional millisecond poll bound through private window adapter, resolver wait query, input-available wait + explicit failures; fake-wait/native idle/queue + safe/unchecked/GPU checks pass; chord tree/transport integration follows|V1,V5,V7,V8,V9,V11,V24,V25,V32,V63,I.gpu,I.input,I.platform,I.run,I.check
T41|x|T5 committed tree chord transport/action delivery + native demo: copied ordered key down/up/repeat replay, deferred fresh-event retry, pending focus/context retention + lifecycle retirement, safe map filtering, deadline poll integration; portable/native safe+unchecked + GPU/live checks pass; printable text correlation remains|V1,V5,V9,V16,V17,V18,V19,V25,V26,V27,V32,V46,V49,V50,V51,V62,V63,V64,I.input,I.actions,I.elements,I.composition,I.gpu,I.run,I.check
T42|x|T5 Windows key/text ownership protocol: copied preview + typed acknowledgement ticket, nonmutating ToUnicodeEx, deferred TranslateMessage/explicit drop, private native queue/lease guards + demo acknowledgement; portable/native safe+unchecked + native queue/GPU/live typing/chord checks pass; printable tree replay follows|V1,V3,V5,V6,V9,V11,V24,V25,V30,V32,V36,V38,V49,V62,V64,V65,I.input,I.platform,I.gpu,I.editing,I.run,I.check

## §B

id|date|cause|fix
B1|2026-11-09|wgpu INIT macro already compound literal; extra C cast rejected by MSVC|remove redundant cast; mechanical, no new invariant
B2|2026-11-09|catch used as expression; assertion-based checks disappear in unchecked builds|conditional macro + ordinary check branches; V9
B3|2026-11-09|C3 multiline control bodies require braces; method privacy attributes ignored|braces + private free functions; mechanical, no new invariant
B4|2026-11-09|C3 rejects zero-sized opaque marker struct|private nonempty pointer-only marker; mechanical, no new invariant
B5|2026-11-09|large scene exceeds default stack limit; obsolete formatter; call-form defined probe unsuitable|heap scene + bprintf + method-existence probe; V6
B6|2026-11-09|generic write function constraint instantiated for unused resource types|write becomes call-site checked macro; no new invariant
B7|2026-11-09|C3 appends executable extension to output basename|pass build/gpui-c3 basename; mechanical, no new invariant
B8|2026-11-09|frame-count-only smoke could spin indefinitely without acquisition|10s monotonic deadline; V8
B9|2026-11-09|foreach reference binding assigned value without dereference|explicit pointer assignment in capacity check; mechanical, no new invariant
B10|2026-11-09|generic state read exposed disposable payload copy|call-site resource rejection + private adapter accessor; V10
B11|2026-11-09|negative fixture used var outside permitted inference context|explicit types in fixture/example; intended constraint diagnostic required
B12|2026-11-09|Clang header parse lacked UCRT search path|discover explicit MSVC/SDK includes; tool setup, no new invariant
B13|2026-11-09|initializer regex accepted first physical macro line only|join C continuation lines before parsing; generated-default ABI checks planned in T4
B14|2026-11-09|C initializer trailing decimal/hex forms rejected|normalize decimal and accept hex literal grammar; mechanical
B15|2026-11-09|generated explicit struct literal omitted C3 type parentheses|emit (Type){...}; mechanical
B16|2026-11-09|generated ABI module referenced unqualified imported constants|prefix raw module globals; mechanical
B17|2026-11-09|distinct raw GPU handles reject untyped null initializer|preserve field type when translating null; no weakening of handle types
B18|2026-11-09|pinned C3 compiler does not resolve module aliases in imports|import full module paths; retain aliases at call sites
B19|2026-11-09|C3 if/else requires compound bodies|callback early-return blocks; mechanical
B20|2026-11-09|wgpuInstanceWaitAny declared/exported but aborting stub in pinned backend|source-pinned synchronous request path + generation denylist regression; V11
B21|2026-11-09|focused checks called private scope adapter directly|exercise public update macro through fallible helper; mechanical, no new invariant
B22|2026-11-09|zero entity clone/downgrade dereferenced store before validation|validate before argument evaluation + zero-handle regressions; existing V3,V12
B23|2026-11-09|combined metrics label can exceed old32byte counter buffer at uint limits|64byte formatting buffer; mechanical size correction, no new invariant
B24|2026-11-09|C3 element field and fluent method shared column name|rename field is_column; mechanical, no new invariant
B25|2026-11-09|C3 fixed array initializer required all16keys|zero node then set root depth/key explicitly; mechanical, no new invariant
B26|2026-11-09|C3 nonconstant array required explicit slice; colon range cannot omit length|pass path[..]; mechanical, no new invariant
B27|2026-11-09|text span passed end offset to C3 start:length slice; neighbouring labels leaked into paint and exhausted quads|exact admitted length + three-label buffer-copy regression; V19
B28|2026-11-09|frame macro cleanup could touch closed state after successful commit/close inside body|closed-tree no-op cleanup + scoped-close regression; V6,V16
B29|2026-11-09|ReleaseCapture synchronously cleared an unpolled pressed edge via WM_CAPTURECHANGED|finish normal release before releasing capture + real Win32 message-pump regression; V20
B30|2026-11-09|C3 positional struct initializer omitted pointer flags|designated coordinate fields for zero-default flags; mechanical, no new invariant
B31|2026-11-09|large float scroll offset rounded a small step beyond input distance, reversing residual into parent|bound charged input before bubbling + large-offset nested regression; V23
B32|2026-11-09|new empty-geometry fast path bypassed Scene.add negative-dimension rejection|validate before empty cull + negative-width/zero-height regression; V19
B33|2026-11-09|C3 switch rejects comma-separated case labels|stack explicit case labels; mechanical, no new invariant
B34|2026-11-09|one-target Tab wrap retained activation because focus identity did not change|cancel held input on initial Tab independently of focus change + regression; V26,V27
B35|2026-11-09|normalization checked event coordinates but not batch summary coordinates|finite summary check before publication + malformed-header regression; V25
B36|2026-11-09|pointer press survived a committed disable because slot was alive; re-enable revived activation|commit validates armed identity/action against eligible hits + disable/re-enable regression; V19,V26
B37|2026-11-09|C3 rejects initialized multi-variable declarations in layout code|split declarations; mechanical, no new invariant
B38|2026-11-09|C3 integer-expression widening to double ambiguous in spacing division|explicit double cast; mechanical, no new invariant
B39|2026-11-09|expanded bind-group defaults contain header struct-zero macro outside old generator grammar|typed record-zero translation + independent C default comparisons; existing V11
B40|2026-11-09|texture-copy defaults add undefined-stride sentinel outside selected constant grammar|translate UINT32_MAX sentinel + independent C defaults; existing V11
B41|2026-11-09|C3 rejects negative integer directly cast to Win32 error-sentinel pointer|cast pointer-width unsigned max; mechanical, no new invariant
B42|2026-11-09|C3 compound uint raster dimensions require explicit widening for slice allocation/comparison|cast checked product to sz; mechanical, no new invariant
B43|2026-11-09|all-uppercase OS identifier parsed as constant rather than type|use OperatingSystem type name; mechanical, no new invariant
B44|2026-11-09|desktop process redirects LOCALAPPDATA away from installed Python|try user-profile install path + explicit GPUI_C3_PYTHON override; environment discovery, no new invariant
B45|2026-11-09|editing candidate copied reference receiver rather than value|explicit dereference for snapshot/commit; mechanical, no new invariant
B46|2026-11-09|ASCII-only control admission allowed Unicode NEL/LS/PS in single-line labels/editor|shared scalar-aware line policy + regressions; V36
B47|2026-11-09|C3 distinct Scalar comparisons cannot implicitly accept integer constants|compare explicit uint view inside validator; mechanical, no new invariant
B48|2026-11-09|bidi selection fixture hardcoded byte endpoint inside final encoded scalar|derive endpoint from admitted string length; validator correctly rejected; existing V39
B49|2026-11-09|centering leading caret on content edge cropped stroke to half pixel|keep edge stroke inside content + long-line keyed reveal/hit regression; V40
B50|2026-11-09|full-line raster limit smaller than admitted editor capacity; long valid edits would fail frame build|measure separately + visible bounded atlas regions, full-capacity regression; V41
B51|2026-11-09|64 editor entity slots exceed compiler stack-object limit|explicit heap store + reverse close/free scopes; existing V5,V6
B52|2026-11-09|controller history could advance before entity notification admission failed|stage controller + buffer, publish controller only after Context.set success; existing V15,V37
B53|2026-11-09|clipboard routing used multiline unbraced if body|add braces; mechanical recurrence of B3, no new invariant
B54|2026-11-09|architecture source scan used host ANSI decoding on Unicode fixture|explicit UTF8 read; tooling locale correction, no new UI invariant
B55|2026-11-09|single-letter uppercase aliases parsed as constants instead of grapheme property types|use Property/Indic aliases; mechanical recurrence of B43
B56|2026-11-09|composition test imported nonexistent std::mem module instead of available core mem namespace|remove redundant import; mechanical, no new invariant
B57|2026-11-09|new text-input geometry function relied on another source file's input import|add file-local import; mechanical, no new invariant
B58|2026-11-09|packed sRGB channels passed as linear intensities to sRGB surface, visibly lifting palette; surface chosen by unchecked preference index|decode sRGB once + explicit supported sRGB format selection; V48
B59|2026-11-09|focus-outline regression identified its color through encoded-channel thresholds after colors became linear|compare semantic focus color; transfer correctness covered independently by V48 anchors/ramp
B60|2026-11-09|negative key test constructed an out-of-range enum constant, rejected by C3 before runtime|keep unknown raw-key admission regression before enum conversion; existing V25,V49
B61|2026-11-09|C named Up/Down key constants collided with existing key-up/key-down event constants|private ARROW_UP/ARROW_DOWN names + independent ABI comparisons; mechanical, no new invariant
B62|2026-11-09|negative test passed null to C3 reference receiver, which checked builds reject before method body|exercise nullable tree-adapter admission instead; explicit pointer check before reference methods, existing V9,V51
B63|2026-11-09|new wrapping helper used unbraced if followed by else|brace both branches; mechanical recurrence of B19, no new invariant
B64|2026-11-09|initial inset-border coverage multiplied outer and inverse-inner alpha, overstating subpixel strokes|subtract nested coverages; existing V55, GPU visual/coverage qualification scoped
B65|2026-11-09|position fixture compared signed percentage cancellation with exact float equality|use existing geometry tolerance; representation rounding, no new invariant
B66|2026-11-09|position fixture attached descendant to a leaf box|mark overlay as a container; existing descriptor admission correctly rejected, no new invariant
B67|2026-11-09|initial image UV ratio in float could overflow for tiny finite destination dimensions and crop rounding could exceed source edge|double ratios + bounded source endpoints + tiny-geometry regression; existing V57
B68|2026-11-09|QOI preflight widened compound uint run expression to sz ambiguously|explicit checked small-expression cast; mechanical recurrence of B42, no new invariant
B69|2026-11-09|external QOI channel constset value referenced as module constant|qualify QOIChannels.RGBA; mechanical, no new invariant
B70|2026-11-09|pinned std QOI decoder omits initial opaque-black RUN from palette, later INDEX53 yields transparent black|semantically equivalent first-RUN→RGB+residual normalization, independent 1/2/62-run fixtures; existing V58
B71|2026-11-09|PNG metadata preflight used multiline unbraced loop|brace body; mechanical recurrence of B3, no new invariant
B72|2026-11-09|initial WIC color-context expression read output pointer in another argument of its creating call|sequence native creation before acquisition bookkeeping; existing V59 scoped cleanup
B73|2026-11-09|image frontend imported private backend value types without explicit privileged import|use established @public backend import convention; mechanical, no new invariant
B74|2026-11-09|new image-preflight fixture used multiline unbraced loops|brace control bodies consistently; mechanical recurrence of B71, no new invariant
B75|2026-11-09|new sequence wrapper omitted array slice + resolver committed through pointer variable instead of pointee|explicit strokes[..] and *self assignment; mechanical recurrence of B26/B45, no new invariant
B76|2026-11-09|review found timed-poll regression checked deadline with one clock read then subtracted another, permitting unsigned underflow|snapshot elapsed once before checked subtraction; existing V63 bounded wait, no new invariant
B77|2026-11-09|review found pending repeat matched key alone, potentially buffering text-producing repeat after modifiers changed|match complete stroke before buffering repeat + modifier-change regression; existing V64 packet/text policy
B78|2026-11-09|MSVC rejects static dllimport function-address table under W4/WX|construct private keyboard API table at runtime; mechanical C initialization, no new invariant
B79|2026-11-09|review found direct Tree.dispatch CANCEL bypassed pending-chord retirement|retire chord state in direct cancellation path; existing V64
B80|2026-11-09|key cleanup used standalone catch expression instead of optional unwrap|explicit catch branch reports cleanup fault; mechanical C3 syntax, no new invariant
B81|2026-11-10|legacy native queue regression assumed every queued key drained in one poll despite new decision boundary|test drain helper acknowledges and aggregates ordered chunks; dedicated protocol check still tests pause, existing V25/V65

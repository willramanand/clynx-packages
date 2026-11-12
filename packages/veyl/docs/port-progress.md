# GPUI core progress estimate

Baseline 1, 2026-11-12. Kit excluded.

**Overall estimate: 62%** (62/100 capability milestones).
**Windows-core estimate: 69%** (62/90 milestones).

These are planning estimates from a fixed scope-grouped checklist, not audited
exported-symbol coverage, engineering-hours completion or release readiness.
The weights are a reporting convention. Full completion still requires the
transitive API/scope closure audit and all required execution/qualification.

The future C API/bundle compiler/VM/QuickJS/backdrop-blur product work is tracked
separately and does not inflate this GPUI-port percentage.

| Capability area | Earned / planned |
|---|---|
| Entities, state and effects | 8 / 10 |
| Elements, views and invalidation | 8 / 10 |
| Layout and style | 6 / 10 |
| Input, focus, editing and IME | 7 / 10 |
| Text and typography | 8 / 10 |
| Rendering, assets and effects | 6 / 10 |
| Tasks and execution | 7 / 10 |
| Scrolling and virtualization | 5 / 5 |
| Windows native lifecycle/services | 3 / 5 |
| macOS native adapter | 0 / 5 |
| Linux native adapter | 0 / 5 |
| Accessibility | 2 / 5 |
| Inspection, closure and release | 2 / 5 |

Live multi-window/DPI/IME/clipboard, accessibility, performance/release and non-Windows execution remain unqualified; focused evidence does not imply broad qualification.

Details and evidence: [ledger](port-progress.json). Latest product scope:
[product direction](product-direction.md). Baseline changes require an explicit
version/rescore; completion must not be manufactured by dropping missing work.

T255-T258 pass the1,214-input optimized Windows checked/portable unchecked
milestone andtwo newtypedcaptureguards. Typedprogrammaticdelivery,ownedbinding
rematching andmetadatafacades advance; nativekeyboard/named/logical/report
integration remainsseparate. No additionalwholecriterionearned:62%overall/
69%Windows;99selectedreviewedmappings, semanticcoverageunset. See
[validation](validation-typed-actions.md).

T253/T254 pass the1,201-input optimized frozen milestone,16GPUframes/327,680
channels withzero mismatches,3newstaticguards and73tooling checks. The original
TEXT-07 criterion is now earned after pinned-Windows source review, retaining
explicit C3 adaptations: **62% overall / 69% Windows**, Kit excluded. Typed action
values/catalog are foundation; delivery/keybindings and broad qualification remain.
See [validation](validation-group-actions.md) and [closure](text07-closure.md).

T233/T234 add retained wrapped paint-width overrides and correct fractional
row-origin raster cancellation. The1,126-input optimized milestone and independent
36-frame GPU oracle pass; see [validation](validation-wrapped-paint-width.md).
No new whole checklist item is earned:61%overall/68%Windows remains unchanged.

T228-T232 add automatic per-Tree text caching with transactional frame rollback,
cached usage replay, retained paragraph/color preparation and Windows per-glyph
emoji metadata. Complete optimized Windows/portable suites pass the corrected
1,123-input [milestone](validation-automatic-window-text.md). Wider glyph formats,
paint services and platform qualification remain; no new whole checklist item is
earned, so the estimate stays 61% overall / 68% Windows.

T120 adds selected native COLR color layers and static mixed/rich responsive text
([API](color-glyphs.md), [evidence](validation-t120.md)). Expanded raster controls
and bitmap/COLRv1 remain, so TEXT-07 is still unearned: 52% overall / 58% Windows.

T121 adds explicit ordered named/bundled fallback policies and checked native
source/layout lifetimes ([API](font-fallbacks.md), [evidence](validation-t121.md)).
Full metrics/cache services, primary-resolution stacks/aliases and broad
qualification keep TEXT-08 unearned; the estimate remains 52% / 58%.

T122 adds [retained metric queries](text-system.md) and checked font/glyph IDs
([evidence](validation-t122.md)). Wider retained line/provider/resolution services
keep TEXT-08 unearned; the fixed estimate remains 52% overall / 58% Windows.

T123 adds checked primary resolution, ordered full selectors and explicit pinned
stack configuration ([API](text-system.md), [evidence](validation-t123.md)). Family
aliases and wider line/provider services remain; TEXT-08 stays unearned and the
fixed estimate remains 52% overall / 58% Windows.

T124 adds exact family aliases and the read-only Windows UI-font snapshot
([API](text-system.md), [evidence](validation-t124.md)). Retained line/provider/
generation services remain; TEXT-08 stays unearned at 52% overall / 58% Windows.

T125 adds [explicit retained line owners](retained-lines.md) and independent
native geometry/source lifetimes ([evidence](validation-t125.md)). Frame caches,
painting and broader services keep TEXT-08 unearned: 52% overall / 58% Windows.

T126 adds [current/previous unwrapped line reuse](line-cache.md) and checked frame
indices ([evidence](validation-t126.md)). Wrapped cache/paint and wider services
keep TEXT-08 unearned: unchanged 52% overall / 58% Windows.

T127 adds [independent wrapped lines](wrapped-lines.md), copied original plans
and source dimensions ([evidence](validation-t127.md)). Wrapped cache and wider
row/paint/services keep TEXT-08 unearned: 52% overall / 58% Windows.

T128 adds [wrapped frame reuse and atomic admission](line-cache.md), with dual
usage indices and clamp-aware keys ([evidence](validation-t128.md)). Force-width
and wider row/paint/services keep TEXT-08 unearned: 52% overall / 58% Windows.

T129 adds [explicit immutable font collections](font-sets.md), style matching and
checked file/set source pins ([evidence](validation-t129.md)). Broader provider/
glyph/paint services keep TEXT-08 unearned: 52% overall / 58% Windows.

T130 adds [configured text providers](font-provider.md), checked source priority,
staged epoch replacement and immutable fallback snapshots ([evidence](validation-t130.md)).
Mutable add-fonts and full name/glyph/row/paint services keep TEXT-08 unearned:
52% overall / 58% Windows.

T131 adds [transactional font additions](font-loading.md), flattened source pins
and installed/custom family preservation ([evidence](validation-t131.md)). Full
name/glyph/row/paint/reporting services keep TEXT-08 unearned:
52% overall / 58% Windows.

T132 adds [copied available-family snapshots](font-names.md), sorted unique
installed/provider names, packed bytes and independent ownership
([evidence](validation-t132.md)). Full glyph/row/paint/reporting/Window services
keep TEXT-08 unearned: 52% overall / 58% Windows.

T133 adds [retained original-layout atlas painting](retained-text-paint.md), with
full/crop/wrapped monochrome raster reuse and atomic publication
([evidence](validation-t133.md)). Full glyph/row/styled-color/reporting/Window
services keep TEXT-08 unearned: 52% overall / 58% Windows.

T134 adds [wrapped original-native geometry](wrapped-geometry.md), explicit caret
affinity, aligned visual-row hits and bounded copied selections
([evidence](validation-t134.md)). Full glyph/runs/force-width/styled-color/reporting/
Window services keep TEXT-08 unearned: 52% overall / 58% Windows.

T135–T140 add [physical shaped glyphs](shaped-glyphs.md), [common app context](app-context-facade.md), [focus scopes/traps](focus-scopes.md), [read-only displays](displays.md), [pinned method inventory](api-inventory.md) and [frozen verification waves](verification-waves.md). Full frozen native/portable checks pass in both modes; 64 tooling tests pass. These are partial additions to larger milestones: fixed **52% overall / 58% Windows**, Kit excluded, API coverage unset.

T141–T144 add [glyph image diagnostics](glyph-images.md), [common window targets](app-context-facade.md), [owned focus/tracking](owned-focus.md) and [metric method review](metric-api-review.md). All four 545-input integrated runtime suites and 64 tooling tests pass. Full larger milestones remain partial: unchanged **52% overall / 58% Windows**, Kit excluded and API coverage unset.

T145/T146 add [independent glyph raster](glyph-raster.md) and [direct current-window lookup](current-window.md). Native/portable checked and optimized suites pass from one 553-input wave; all 64 tooling and 58 compiler-rejection checks pass. Broader milestones stay partial: fixed **52% overall / 58% Windows**, Kit excluded and API coverage unset.

T148–T150 add [visual contexts](visual-context.md), [glyph sprites](glyph-sprites.md) and [notifying mutable borrows](mutable-borrow.md). The 572-input four-mode wave, both 108-frame independent GPU runs, all 61 compiler rejections and 64 tooling tests pass. Larger milestones stay partial: unchanged **52% overall / 58% Windows**, Kit excluded and API coverage unset.

T151–T154 add common background/insertion adapters, [queued creation observers](creation-observers.md), associated-window construction fallback and [forced glyph lines](forced-glyph-lines.md). All four 594-input native/portable modes, both 109-frame GPU comparisons, all 63 compiler rejections and 65 tooling tests pass. All 16 scoped root-context operations are adapted; CORE-08 now earns its existing point: **53% overall / 59% Windows**. Other milestones, full API closure and broad qualification remain.

The earlier Windows and full-port hour ranges were withdrawn because their scope and throughput basis were inconsistent. No replacement completion-hour range is supported yet. Planning percentages are milestone counts, not elapsed-work or remaining-hours estimates.

T155 adds [fractional text](fractional-text.md) across retained layout, exact cache
keys and Atlas painting. All four 597-input O1 runtime modes and both 133-frame
GPU comparisons pass, with zero mismatches. `TextSystem.layout_width` becomes a
scoped adapted operation. Wider text services remain; the fixed planning score
stays **53% overall / 59% Windows**, Kit excluded and API coverage unset.

T156–T159 add [retained styled text and pooled wrapping](window-text.md),
multiline LF/clamp semantics and source-backed Windows prewarm dispatch. All four
627-input native/portable O1 modes, both styled16-frame and forced133-frame GPU
modes, and all64 compiler-rejection checks pass. The tooling run exposed one
registration-name collision; the final58 tooling checks pass alongside seven
unchanged wave checks from the full run, and all eight API tests pass. See
[verification and limits](validation-t156-t159.md). The selected method ledger
has47 records,45 scoped adapted and two partial reporting gaps; this is not global
API coverage. Wider reporting/paint/platform work keeps TEXT-08 unearned:
**53% overall / 59% Windows**, Kit excluded.

T160–T162 add [captured-glyph queries](glyph-position-queries.md),
[reporting transport](missing-glyph-reporting.md) and fractional Element/editor
sizes. All four642-input O1 modes, all65 compiler rejections,58 relevant tooling
checks and eight API tests pass. [Source review and evidence](validation-t160-t162.md)
close TEXT-08 against its original metrics/cache/fallback facade criterion.
Previous notes also listed broader paint/App/qualification gaps; those remain in
TEXT-07/TEXT-09/TEXT-10 rather than reopening this narrower facade milestone.
Caller-driven cache frame hooks do not imply automatic UI Frame/Window integration.
The denominator is unchanged: **54% overall /60% Windows**, Kit excluded. All51
selected reviewed records are scoped adapted; thousands of other lexical items
remain unreviewed, so audited global API coverage stays unset.

T163 adds retained styled/forced glyph packets, foreground and intrinsic COLR
colors, backgrounds and decorations. All four650-input native/portable O1 modes,
both12-frame GPU comparisons and58 relevant tooling checks pass, plus the changed
verification-entrypoint check. [Evidence](validation-t163.md) preserves remaining
wrap/callback/qualification limits. The next delivery prioritizes broad core-only
Windows app/platform/service integration. Fixed progress stays **54% overall /
60% Windows**, Kit excluded; no global API percentage is inferred.

T164-T177 close the unchanged anchored/deferred/canvas and portable semantic-tree
criteria after optimized integration and ownership tests. Native UIA, automatic
Tree semantics, broader cache/context/motion and platform qualification remain.
See [scope and evidence](validation-t176-t177.md). Fixed56/100 overall and56/90
Windows (62% rounded); API coverage remains unset.

T178-T187 add antialiased paths, bounded retained caching, native accessibility,
grid, Window lifecycle/chrome and reusable UI testing. All four855-input O1
runtime modes,83ownership compiler rejections and67tooling tests pass. The
unchanged ELEMENT-07 manual root/layout/offset/phase criterion is now recognized
as earned by executed T177; remaining manual Window/global-focus work stays
separate. Fixed57% overall /63% Windows; API coverage remains unset. See
[combined evidence](validation-t178-t187.md).

T188-T190/T192/T195 deliver retained density normalization, typed Element input,
scoped modal repaint and paint opacity. Four886-input O1 modes,87ownership
rejections, both4,096-channel opacity GPU checks and the100-frame native
prototype headless run pass. Explicit-zero pause and normal-stack text regressions
are fixed. Full facade/qualification work keeps the fixed estimate57%overall /
63%Windows. See [interaction evidence](validation-windows-interaction.md).

T191/T193/T194 add list follow/proportional/bottom/offscreen-focus behavior,
transactional compact Element semantics and external file drops. Four930-input
O1 modes,91ownership rejections and67tooling checks pass. Native provider/AT and
live drag qualification stay separate; unchanged fixed57%overall/63%Windows.
See [combined evidence](validation-list-semantics-drops.md).

T198 earns the original native Windows provider milestone through an actual
hidden production window/provider/client protocol smoke. Broader AT and native
focus/text-action qualification remain unearned. Fixed58%overall/64%Windows;
see [focused evidence](validation-hidden-provider.md).

T196/T197/T199 are integrated: committed focus observations, explicit system preferences and typography authoring. Four964-input O1 runtime modes,93 compiler rejections and67 tooling tests pass. Fixed58%overall/64%Windows; see [evidence](validation-focus-preferences-typography.md).

T201/T202 rich clipboard and interactive/accessibility cache reuse are integrated. T200 list callbacks/query/drag/readiness execute; exact source reveal policy still open. Four1000-input runtime modes pass;101 rejection/67 tooling checks on preceding A inputs. Fixed58%overall/64%Windows; [evidence](validation-list-clipboard-cache.md).

T200/T203 final1005-input four O1 integration modes pass. Original LIST-05 earned after exact source reveal/painted-tail closure: fixed59%overall/66%Windows. Full focus identity closure remainsT206; [evidence](validation-focus-tab-list.md).

T204/T205/T206/T207 pass1020C four O1 combined modes;101CF/67tools on precedingB, cursor-only compatibility correction afterward. Original INPUT-08 earned: fixed60%overall/67%Windows. Source-general cache/Window/native qualification stays open; [evidence](validation-cursors-cache-focus.md).

T208/T209/T210 pass1038-input four O1 integration modes,101ownership rejections and67tooling checks. Window properties/deferred cache/typed scrolling are implemented; original wider criteria remain open. Fixed60%overall/67%Windows; [evidence](validation-properties-deferred-wheel.md).

T212/T214 uniform-list/decoration cache replay passes combined1042-input native checked/portable unchecked integration and individual four-mode focused suites. Fixed60%overall/67%Windows; variable retention remains. [Evidence](validation-uniform-decoration-cache.md).

T213 internal typed drag and preview integration pass;103ownership checks. No full INPUT-07 award: fixed60%overall/67%Windows. [Evidence](validation-internal-drag.md).

T217 initial placement and restore queries close the three scoped Windows option gaps. WINDOW-03 earned with combined display/DPI/chrome/control/background evidence; WINDOW-05 live qualification remains open. Fixed61%overall/68%Windows; API coverage unset. [Evidence](validation-window-placement.md).

T218 corrects stopped-interceptor raw capture, wrapper ordering and pending-prefix
preservation; complete native checked/portable unchecked O1 and 67 tooling tests
pass. No additional fixed-baseline criterion earned: 61% overall / 68% Windows.

T219 connects actual scoped key completion to Host native decisions/retry and
retirement ordering. Complete native checked/portable unchecked O1 and 67 tooling
tests pass. Fixed-baseline planning remains61% overall /68% Windows; T220 tracks
reported idle CPU/memory without claiming a measured baseline or improvement.

T220 adds actual bounded hidden idle/process-memory observations and inline
component sizes. Visible idle reproduction and memory reductions remain open;
no additional capability earned, planning stays61% overall /68% Windows.

T220 adds15-stage current-process snapshots and five actual hidden backend
comparisons. Full native checked/portable unchecked O1 and67 tooling tests pass.
The default is unchanged and no footprint reduction is shipped; planning stays
61% overall /68% Windows, with T220 still active.

T221 qualifies three explicit offscreen backends in checked/unchecked O1:570
frames and16,224,768 channel comparisons, no mismatches. Complete native and
portable suites plus67 tooling tests pass. Native surface/default policy remains
unchanged; planning stays61% overall /68% Windows, with T220 still active.

T222 fixes the controlled native auxiliary-message busy spin and updates the
checked core-only prototype executable. Full native/portable suites,67 tooling
tests, actual hidden seed regression and prototype headless checks pass. Visible
user causation and memory work remain open; planning stays61% overall /68% Windows.

T223 ports logical line-length overrides with independent checked owners,
unchanged stored geometry/decorations and shared root raster identities. Full
native/portable suites,67tools and12GPUframes/368,640channels pass. Cursor/split
remain; planning stays61%overall/68%Windows, API semantic coverage unset.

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

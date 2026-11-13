# Engine track: item detail (Windows first)

Status: engine detail 2026-11-13. Boxes + progress: ROADMAP.md. Gates + triage: windows-framework-gate.md.
Pinned GPUI f0d896f2 at `.local/gpui-pinned/crates/gpui` (+ `gpui_windows`, 0C).

**Direction (user 2026-11-13): fork, own direction; Ptah = engine + framework.** Pin f0d896f2 = fork point.
- Gates G-F / G-W (two-track-plan.md). Triage in the gate doc.
- Upstream after pin = idea source; adopt on merit (kept: 1.5P, 1.5V, #66811 → 4B). No drift tracking, no
  per-module upstream pins.
- API parity audit stopped; gaps ranked in api-gaps-w15.md.
- Redesign allowed with reason + design doc. Apache-2.0 attribution + notices mandatory.

Triage: windows-framework-gate.md.

## Rules

- 4 lanes: 3 build lanes (one active agent each: builder → reviewer → fixes → verifier) + 1 research lane (audit/planning, read-only on src/); disjoint file ownership.
- Lead-only shared files: `config/targets.json`, `config/upstream-api-sources.json`,
  `tests/unit/runner.c3`, `ROADMAP.md`, `docs/port-progress.json`,
  `docs/third-party-notices.md`, `docs/validation-*`, `config/engine-public-modules.json`, `STATE.md`. Workbench (`examples/windows-prototype/**`) → 4A only.
- Focused check: `pwsh tools/check-focused-runtime.ps1 -Entry tests/focused/<x>.c3 -Include tests/unit/<x>.c3 -Fast`, then without `-Fast`.
  Portable: `pwsh tools/check-portable.ps1 -Entry tests/focused/<x>.c3 -Fast`.
- Full suites: freeze wave → `check-runtime -Wave <manifest>`, `check-portable -Unchecked -Wave`,
  `build-prototype -Wave` + `--headless` + `--hidden-verify`, `check-native-close-callback -Wave`.
- New regression guards shown failing on old code.
- After E-L lands: python -I tools/check-layers.py in focused + full checks. Framework lanes own framework/**,
  tests/framework/** only.

## stdx consumption

Vendored copy `third_party/stdx/stdx.c3l` + `provenance.json` (commit + sha256),
added to `commonDirectories`/`portableCheckDirectories`. Path dependency rejected:
frozen waves only hash workspace inputs. `-D STDX_PROFILE` behind `-Profile` switch.
No stdx lease (2.7x slower than registry when few live).

## Items (boxes in ROADMAP.md)

**Done, open follow-ups (LATER unless noted)**
- 1.5A: tooltip as own layout root (upstream `layout_as_root`) lifts list/CachedView/container-query/Frame.layout
  refusals; cursor/drag occlusion gaps.
- 1.5F: new_with_mapper fallback on INVALID_MAPPING (or mark partial); unify load CAPACITY faults; accept test at
  4 keystrokes; NamedKeymap.add_key_binding meta/action_input → BindingInfo; port-map section.
- 1.5S: poisoned-lock unwraps + full COM string marshal before cap → E-A11Y1; vendored LICENSE CRLF hashes → 1.5U.
- 2B-1: M1 facade_users counter race with Apps on two threads [multi-App]; M2 second Runtime reuses notifier
  identity; shared response queue drops other Runtime's responses (documented).

**G-F**
- **1.5S2 AccessKit consumer guards (security; merged 02ac3af):** sweep `docs/reviews/accesskit-consumer-sweep-2026-11-13.md` → 2 client-triggerable aborts (D stale range root, A valueless TextRun), infinite hang B1 (empty run before paragraph nav, holds tree lock → UI freeze), count-bounded hangs B2-B4/C (≤2^31 steps). Fix plan §Fix plan items 1-5 at bridge `model.rs validate` + vendored W `upgrade_range`/`move_position`; no consumer vendoring. Check: harness cases D/A/B1/C as model rejects + W unit tests (timeouts), shown failing on old code; vendor + bridge cargo tests, provider smoke, check-native-accessibility. Reviewer high; verifier if fixes. User 2026-11-13: C3 semantics projection omits non-trailing empty text runs (editor stays exposed) so legit forms never fail publish.
- 1.5H (new, after 1.5A merges; owns tree.c3) element tree capacity: `tree.c3:227-238` caps a frame at 64 nodes, depth 16, 4 KiB text — too small for real apps and blocks framework FW-D/FW-F (100k mounted nodes target). Heap-backed growable node/text storage with configurable hard caps + capacity faults tested; keep committed-snapshot semantics; measure per-frame alloc (4B).
- 1.5H2 (after 1.5H) NodeData slimming: measured 53,136 B/node post-1.5H (DEPTH 256 grows Path/CacheKey ×15) → 6.4–8.4 GB per 100k nodes incl. side stores. Design `docs/architecture/node-storage.md` (7 steps: baseline harness → lists by count → text run pools → CacheRecord out of line → PathTable → path consumers → NodeStyle split; target NodeData ≤ 1,920 B, 100k W2 ≤ 768 MiB). Follow-up 1.5H2b backlog in doc.
- 1.5H3 Scene caps: `ui::Scene` quads capped 8192 (SCENE_FULL) → growable. Design `docs/architecture/scene-capacity.md` (7 steps: baseline → shared stable buffer → scene core + glyph tail staging (kills 1 MiB/line staging alloc) → tree/view cache → renderer pow2 GPU growth + 100k DX12 pixels → trim → gate; QUAD_LIMIT 1M). After 1.5H merge; one lane at a time with 1.5H2. 3C FlatMap glyph staging folds into step 3 if same path (lead check).
- GAP-G1/S/S4/W1/T: api-gaps-w15.md §Steps + §Lanes. G1 merged 3e24eff.
- A11Y-N: accessibility.md NOW 1-4 (GPUI-core only; N2 after 1.5H); N5-N8 ride FW-D/FW-F.
- 2A text-style cascade (LAYOUT-07; text-style-cascade.md, 7 steps; must accept direction/writing-mode).
- **1.5M No-copy in-memory fonts:** `font_file.c3` passes null owner to `CreateInMemoryFontFileReference` → DWrite copies every bundled font (resident twice). Pass owner COM object (text-stack T9; landed as libc-buffer owner, not a C3 lease, see notes). Check: private bytes A/B after loading test fonts; font lifetime tests (lease released only after DWrite releases owner).
  Impl notes (w15/15m): owner = C3-implemented IUnknown in `platform/windows/font_file.c3` (atomic refcount; final Release frees only a libc buffer → safe on any thread, no C3 lease/allocator touched; worker-thread release tested). `font_bytes` keeps its copy contract (one owner copy replaces DWrite's copy → neutral); new `font_static_bytes` borrows process-lifetime bytes (`$embed`) → zero copies. DWrite drops the owner when the last face/collection/loader user goes (shared factory keeps no ref). Private-bytes A/B (-O1, 8× segoeui.ttf 960,076 B): old `font_bytes` 7,786,496-7,892,992 B; new `font_bytes` 7,786,496-7,790,592 B; new `font_static_bytes` 61,440-163,840 B (≈ -7.6 MB). 11 test fonts (11,240 B total) below heap/page noise (-69,632..241,664 B both builds). Tests `tests/platform/windows/font_owner.c3` (focused `tests/focused/font_owner_native.c3`); lifetime check fails with null owner. Borrow path then gained a VirtualQuery guard (committed MEM_IMAGE, READONLY/EXECUTE_READ, whole range) → heap/stack bytes reject with INVALID_FONT_FILE (A/B above predates it: harness borrowed a heap buffer); test fails with guard removed.
- 4B memory/frame cost (per-poll 379 KB alloc, per-row layout tree, atlas re-upload) + profile scopes, A/B vs wave
  12; upstream renderer perf PRs #66806/07/10/11/98 + #66811 after measurement; output = budget proposal (C4).
- E-L, E-R, E-A, E-A1, E-A2: two-track-plan.md.

**G-W**
- 3B-3 ImageCache (image-cache.md; Img fallback/loading, ObjectFit ScaleDown/None, Svg data/external/transform). Merged e657b44.
- 2B-2 custom chrome: start_window_move/resize, decorations, insets, window_controls, show_window_menu,
  request_attention.
- 2.5B (doc `docs/architecture/blend-layers.md`, 7 steps; fast path = multiply/screen/plus only, darken/lighten on layers D2) blend modes: fixed-function set via pipeline variants + full CSS set (overlay, soft-light, dodge/burn, difference, hue/sat/color/luminosity) via offscreen layer groups; groups also fix group opacity. Doc `docs/architecture/blend-layers.md`. Backdrop blur/filters = later follow-up on same layers.
- E-M materials, E-T transitions, E-CSS gaps: design docs first (research lane); inputs framework-language.md
  CSS table + docs/reference/veryaos/docs/Materials.md + Vortex reference.
- 1.5P path renderer per upstream #66809 (winding coverage, drop Lyon tessellation/MSAA). Design `docs/architecture/path-coverage.md` (7 steps; security review steps 2, 3, 5; partial pin ffe0fa29); closes path edge AA. Renderer steps after 1.5H3 or coordinate Scene ownership.
- 1.5V Levien shadow (#66812) + window placement on active display (#61459). Small slices.
- **1.5T Complex-script line breaks:** `native/text/src/lib.rs:20` uses `LineSegmenter::new_for_non_complex_scripts` (same as upstream `line_wrapper.rs:546`) → Thai/Lao/Khmer/Myanmar break only at spaces. Switch to `new_dictionary` (text-stack T4); record DLL size delta; port-map divergence entry. Check: Thai sentence without spaces wraps inside words; existing wrapper tests green; test shown failing on old code. Add Thai to human check Q5.
- 1.5U attribution cleanup (rescoped 2026-11-13, fork direction: drift tooling DROPPED): stamp missing attributions with full `crates/…/src/` paths (audit list); fix shorthand/ambiguous refs; port-inventory.md:83,86,87 stale rows; port-map: record fork point + divergences (renderer source, path AA, display-change defer, window placement). Check: attribution lint script (no upstream fetch) clean on master. [S] Also `.gitattributes -text` for vendored LICENSE blobs.
- 4C PNG/QOI via stdx ByteCursor (security) + guarded allocator for test builds.
- E-A11Y1/2: accessibility.md §Steps FW-A11Y 1-3, 5-6 (engine half; probe on workbench) + 5A real-UIA
  Focus/SetTextSelection/ScrollIntoView; step 8 only on Q evidence; slice probe stays FW-A11Y.
- 5C packaging notices. 4A workbench integration last.

**Non-gate**
- **1.5L Linux portable lane (user 2026-11-13: WSL2 Ubuntu + Docker available):** not OS parity — window/renderer/input stay Windows-only. Pinned Linux c3c + Rust toolchain in WSL (script `tools/linux/bootstrap.sh`, mirrors Windows bootstrap pins; later a Dockerfile for reproducible CI); `tools/check-portable-linux.sh` builds native kernels (layout/path/svg/image/text) + runs the portable suite with `--safe=yes`. Catches LP64 vs LLP64 struct/ABI drift (`long`, `wchar_t`), Windows assumptions in portable code (separators, CRLF, stdlib), kernel build breaks. Later hosts the F15 Linux shaping golden tests. Exit: portable suite passes on Linux or each failure filed with cause. Next free build lane.
- **Text stack S1-S8 (user 2026-11-13, F15 Chromium model):** design doc `docs/architecture/text-stack.md` (research lane; HarfRust shaper + read-fonts/skrifa + ICU4X, DWrite raster only) → HarfBuzz-class shaping on Windows replacing DirectWrite shaping, DirectWrite kept for rasterization, bundled fonts + engine fallback chain then system fonts for uncovered scripts (F15 revised), byte-compare shaping vs current DWrite on test corpus; then glyph-position/line-break golden tests also on Linux CI. S1 (corpus + DWrite oracle) can start anytime; S2/S3/S7 security review. Build before second-OS work; not a Windows-gate blocker.

**LATER (user postponed 2026-11-13, K10; ROADMAP Backlog; Q10/Q10a/Q10b with them)**
- 2.5A RTL layout direction: `direction` style resolved in C3, passed to Taffy 0.15 native `direction` (no post-mirror; D1), logical edges, scroll origin, DWrite reading direction, RTL editor nav, opt-in icon mirroring (cursors not mirrored; D2). 8 steps, needs 2A cascade. Doc `docs/architecture/layout-direction.md`. 2A must accept non-text inherited values (direction, writing-mode).
- 2.5C vertical writing modes (vertical-rl/lr): vertical shaping + glyph rotation, axis-swapped layout, vertical caret/selection. Planner design doc `docs/architecture/writing-modes.md` in parallel with 2.5A; build after 2.5A merges (shares layout files). Risky → slice: layout axis swap, then text, then editing.

**E-D** single ptah.dll (two-track-plan.md §E-D), user approved 2026-11-13, after E-R + E-A1.

**Framework early start (user 2026-11-13):** FW-C after FW-B approved + E-L; FW-E after FW-B + E-A design. No
engine files touched.

## Gates
G-F / G-W: windows-framework-gate.md. Sign-off: ROADMAP.md §Sign-off.

## Open calls (defaults taken)

- C1 stdx vendored copy.
- C2 smallvec deferred.
- C3 resolved (user 2026-11-13): implement LAYOUT-09/RENDER-09 incl. vertical writing modes → W2.5; no rescope. RTL/vertical postponed by user 2026-11-13 (K10); blend 2.5B kept.
- C4 memory budget after 4B A/B.
- C5 port portable gesture recognizer; Windows producer only if pinned has one.
- C6 platform-boundary refactor = engine LATER (second OS); a11y seam in E-A11Y1 (changed 2026-11-13, plan C12).
- C7 keep 64-object capacities; no lease adoption.
- C8 stdx LICENSE missing: same-owner private vendoring proceeds; provenance records "no license file yet (stdx D5)".
- C9-C20: two-track-plan.md §Open calls.

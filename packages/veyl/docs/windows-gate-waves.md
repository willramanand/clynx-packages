# Windows gate closure waves

Status: plan 2026-11-13 (planner, lead-accepted). Base `4129461` + takeover checkpoint.
Pinned GPUI `f0d896f2` partially vendored at `.local/gpui-pinned/crates/gpui`
(`gpui_windows` not local → fetched in 0C). 48h target not achievable with honest evidence.

**Direction (user 2026-11-13): fork, own direction.** Pin f0d896f2 = fork point. Goal = full native UI foundation on
GPUI's core for the framework; upstream parity is not a goal.
- Gate redefined: "features the framework vertical slice + proof apps (Lumen, Ember & Ash) need, qualified on
  Windows". `windows-framework-gate.md` milestones re-triaged KEEP / LATER / DROP by that test; parity-only items DROP.
- Upstream after pin = idea source only; adopt on merit (kept: 1.5P path renderer, 1.5V Levien shadow, #66811 depth
  overdraw → W4B). No drift tracking.
- API parity audit stopped (remaining ~2,000 items not reviewed). API gaps ranked by foundation need.
- Redesign allowed with reason + design doc. Apache-2.0 attribution + notices on ported code stay mandatory.

## Gap per unearned milestone (source-checked)

CODE = implementation, QUAL = user-run qualification, OOS = not pinned behavior, REVIEW = criterion review.

| Milestone | Gap → class |
|---|---|
| CORE-09 | Host never publishes native bounds/activation (`desktop_properties.c3:70-95`; workbench calls `bounds_changed` manually `app.c3:637`) → CODE 1A |
| CORE-10 | Missing App facade: restart, window_stack, keyboard_layout(+change), set_quit_mode, refresh_windows, should_auto_hide_scrollbars, url schemes/on_open_urls, add_recent_document, cursor_hide_mode, thermal_state → CODE 2B (Windows-real subset), rest OOS |
| ELEMENT-08 | Variable lists uncached; cache key byte compare incl. padding (`cache_key.c3:5-16`) → 0B fix; range reuse Phase B |
| ELEMENT-10 | No with_element_state/use_keyed_state/use_state (`window.rs:4587-4705`) → CODE 1B |
| LAYOUT-07 | No automatic text-style cascade (`docs/styles.md:16-20`) → CODE 2A |
| LAYOUT-08 | Local grid ≥ pinned GridTemplate; container queries done → REVIEW |
| LAYOUT-09 | Pinned has no direction/writing mode → CODE W2.5 (user 2026-11-13: RTL + vertical writing modes, beyond pinned) |
| LAYOUT-10 | Retained Taffy tree already beyond pinned → REVIEW (+optional perf) |
| INPUT-07 | Buttons/cursors done; touch gestures (pinch/long-press/touch-drag/back) missing → CODE 3A + QUAL |
| INPUT-09 | Word/visual/paragraph/LF editing pass → REVIEW + QUAL Q5 |
| INPUT-10 | Plumbing exists; real IME/clipboard unrun → QUAL Q2 |
| TEXT-09 | Services closed T224-T227 → REVIEW + 4A integration |
| TEXT-10 | QUAL Q5 |
| RENDER-05 | PathBuilder matches pinned verb-for-verb → REVIEW + 4A coverage |
| RENDER-07 | PatternSlash/Checkerboard backgrounds missing → CODE 1C |
| RENDER-09 | Opacity multiplicative = pinned; paint_surface macOS-only; no blend modes → CODE W2.5 (user 2026-11-13: full CSS blend set + offscreen groups, beyond pinned) |
| RENDER-10 | No ImageCache; point-sampled images (`quad.wgsl:275`); renderer failure latches (`renderer.c3:159,167,584,612`); readback unmap after failed map (`readback.c3:119`) → CODE 0A, 1C, 3B |
| ASYNC-08/09 | No AnimationElement/with_animation; workbench drives Timeline by hand → CODE 1B |
| ASYNC-10 | No spawn_when_idle, idle_time_remaining, block_with_timeout, num_cpus, RealtimeAudio → CODE 2C |
| WINDOW-04 | Menus stored only; no Win32 menu/jump list → verify pinned Windows, CODE 2B + QUAL Q6 |
| WINDOW-05 | QUAL Q1 + hidden checks |
| A11Y-02 | Bridge maps Focus/SetValue/SetTextSelection/Scroll; only Read/SetValue/Select/Invoke executed via real UIA → CODE 5A + QUAL Q3 |
| A11Y-04 | Other-OS phase → OOS for Windows gate |
| A11Y-05 | QUAL Q3 |
| TOOLS-03 | No inspector/profiling → stdx profile (0C/4B); inspector Phase B |
| TOOLS-04 | Internal-test package only; wgpu notices incomplete; ~430 MiB idle private → CODE 4B, 5C + QUAL Q7 |
| TOOLS-05 | 104/5,177 items reviewed → Phase B |

## Rules

- 4 lanes: 3 build lanes (one active agent each: builder → reviewer → fixes → verifier) + 1 research lane (audit/planning, read-only on src/); disjoint file ownership.
- Lead-only shared files: `config/targets.json`, `config/upstream-api-sources.json`,
  `tests/unit/runner.c3`, `ROADMAP.md`, `docs/port-progress.json`,
  `docs/third-party-notices.md`, `docs/validation-*`. Workbench (`examples/windows-prototype/**`) → 4A only.
- Focused check: `pwsh tools/check-focused-runtime.ps1 -Entry tests/focused/<x>.c3 -Include tests/unit/<x>.c3 -Fast`, then without `-Fast`.
  Portable: `pwsh tools/check-portable.ps1 -Entry tests/focused/<x>.c3 -Fast`.
- Full suites: freeze wave → `check-runtime -Wave <manifest>`, `check-portable -Unchecked -Wave`,
  `build-prototype -Wave` + `--headless` + `--hidden-verify`, `check-native-close-callback -Wave`.
- New regression guards shown failing on old code.

## stdx consumption

Vendored copy `third_party/stdx/stdx.c3l` + `provenance.json` (commit + sha256),
added to `commonDirectories`/`portableCheckDirectories`. Path dependency rejected:
frozen waves only hash workspace inputs. `-D STDX_PROFILE` behind `-Profile` switch.
No stdx lease (2.7x slower than registry when few live).

## Waves

**W0 fixes/infra**
- 0A renderer failure latches: per-frame error scopes, acquire backoff, unmap only after map. Owns `src/render/wgpu/{renderer,readback}.c3` + new test.
- 0B small bugs: `| Out-Host` at `tools/build/windows.ps1:55` (stray arg into c3c), field-wise cache key, `globals.c3:77` flag restore. Also non-wave check scripts exceed Windows command-line limit (`check-runtime.ps1:32` absolute paths).
- 0C vendor stdx + fetch pinned `gpui_windows` sources; `-Profile` switch.

**W1** 1A native bounds/activation producers (CORE-09) · 1B keyed element state + with_animation (ELEMENT-10, ASYNC-08/09) · 1C pattern backgrounds + linear image sampler (RENDER-07/10).

**W1.5 API-audit gaps (from `docs/api-audit/missing-batch1.md`, 2026-11-13)** — window/app methods audited (528 reviewed); missing core items get own steps.
- 1.5A hit-testing core: Hitbox/insert_hitbox/is_hovered/should_handle_scroll, capture_pointer/release_pointer, set_tooltip + tooltip element (tier 1). Merged 2026-11-13. Deviation: tooltip builders confined to own subtree; lists, CachedView, container queries, Frame.layout refused (TOOLTIP_UNSUPPORTED). Backlog: tooltip as own layout root (upstream `layout_as_root`) lifts these limits; cursor/drag occlusion gaps.
- 1.5B input state queries: mouse_position, modifiers, capslock, is_window_hovered (tier 5 subset) + content-mask/element-offset stacks (tier 4). Text-style + rem-size stacks moved to 2A (`text-style-cascade.md` D4).
- 1.5C async bridge: to_async (Window/App/ApplicationHandle), spawn/spawn_with_priority (tier 2; merge with 2C executor gaps).
- Tier 3 chrome/window actions (window_controls, decorations, insets, start_window_move/resize, show_window_menu, request_attention) → fold into 2B. Tiers 6-10 → re-rank after audit batch 2; tier 11 macOS → OOS.
- Batch 2 (`docs/api-audit/missing-batch2.md`, div/styled/geometry/platform, 1235 mappings total) folds in:
  1.5A += div hover/tooltip family, on_mouse_down_out/up_out/exit, `.id()`/Stateful + occlusion;
  1.5B += group/group_hover/group_active/group_drag_over, in_focus/focus_visible, scroll anchors + restrict_scroll_to_axis;
  1.5D (new) IME handler gaps: set_selected_text_range, text_length_utf16, text_input_editable_range, paste;
  2B += toasts, restart, set_app_identity (AUMID), on_open_urls/register_url_scheme, jump list, request_attention, system bell, prevent_idle_sleep, power_mode/thermal_state, native Win32 menu bar, BUTTON_LAYOUT emit;
  geometry missing (73) → batch with 2A as helper sweep.
- Batch 3 (`missing-batch3.md`, elements/input/keymap/text_system, 1502 mappings total) folds in:
  1.5B += click/mouse first_focus + is_focusing, ClickEvent button helpers;
  1.5D += EntityInputHandler gaps (same four IME items);
  1.5E (new) text element API: InteractiveText (per-range click/hover/tooltip, after 1.5A), TextLayout accessors, StyledText font-family overrides + range highlights;
  1.5F (new) keymap: KeyContext extend/clear/primary/secondary/new_with_defaults, KeyBinding meta + action_input, Action::name_for_type, KeyBinding::load parse trace;
  3A += touch_event/kind_name; 3B += image_cache (12), Img fallback/loading + ObjectFit ScaleDown/None, Svg element data/external path/transformation.
- Batch 4 (`missing-batch4.md`, async/app/executor/keystroke/scene/color/style, 1854 mappings total) folds in:
  1.5B += OngoingScroll::filter (dominant-axis lock);
  1.5F += Modifiers secondary/secondary_key/is_subset_of/number_of_modifiers, KeybindingKeystroke, Keystroke is_modifier_key/with_simulated_ime;
  1.5G (new) Hsla color type + conversions/blend/fade/opacity helpers (19 missing), colors partials, Style::has_opaque_background;
  2B += PromptHandle::with_view, Context::on_app_restart; 2C += executor scoped/scoped_priority/Scope, ForegroundExecutor::to_send, Subscription::join/new;
  3B += ObjectFit ScaleDown/None (dup of batch 3).
  1.5F merged 2026-11-13. Follow-ups: new_with_mapper should fall back to from_keystroke on INVALID_MAPPING (or mark partial); unify load CAPACITY fault family; accept test at 4 keystrokes; NamedKeymap.add_key_binding so meta/action_input reach BindingInfo; port-map section.
  1.5H (new, after 1.5A merges; owns tree.c3) element tree capacity: `tree.c3:227-238` caps a frame at 64 nodes, depth 16, 4 KiB text — too small for real apps and blocks framework FW-D/FW-F (100k mounted nodes target). Heap-backed growable node/text storage with configurable hard caps + capacity faults tested; keep committed-snapshot semantics; measure per-frame alloc (4B).
  1.5H2 (after 1.5H) NodeData slimming: measured 53,136 B/node post-1.5H (DEPTH 256 grows Path/CacheKey ×15) → 6.4–8.4 GB per 100k nodes incl. side stores. Design `docs/architecture/node-storage.md` (7 steps: baseline harness → lists by count → text run pools → CacheRecord out of line → PathTable → path consumers → NodeStyle split; target NodeData ≤ 1,920 B, 100k W2 ≤ 768 MiB). Follow-up 1.5H2b backlog in doc.
  1.5H3 Scene caps: `ui::Scene` quads capped 8192 (SCENE_FULL) → growable. Design `docs/architecture/scene-capacity.md` (7 steps: baseline → shared stable buffer → scene core + glyph tail staging (kills 1 MiB/line staging alloc) → tree/view cache → renderer pow2 GPU growth + 100k DX12 pixels → trim → gate; QUAD_LIMIT 1M). After 1.5H merge; one lane at a time with 1.5H2.
  Audit STOPPED (fork direction 2026-11-13): remaining 254 test/bench, 77 profiler, 1981 non-method items not reviewed. Queued gaps (1.5B/C/D/E/G) re-ranked KEEP/LATER/DROP by foundation need (`docs/architecture/api-gaps-w15.md`).

**W2** 2A text-style cascade (LAYOUT-07; doc `docs/architecture/text-style-cascade.md`, 7 steps, carries inherited context for 2.5A/C) · 2B App facade per pinned Windows table (CORE-10, WINDOW-04; security: bound OS-supplied URL/jump-list args) · 2C executor gaps (ASYNC-10).
  2B part 1 merged 2026-11-13 (`app-facade.md`: toasts, jump list, restart, bell, power/idle, AUMID). Part 2 = window chrome (tier 3, window bell forwarder, menu bar, BUTTON_LAYOUT). Follow-ups: M1 `facade_users` global counter races if Apps live on two threads (shutdown only on owner thread or per-thread count); M2 document second Runtime on same thread reuses first notifier identity; shared native response queue across two Runtimes drops other Runtime's responses (documented).

**W2.5 beyond-pinned (user 2026-11-13)** — no upstream to port/compare; own design doc + tests each.
- 2.5A RTL layout direction: `direction` style resolved in C3, passed to Taffy 0.15 native `direction` (no post-mirror; D1), logical edges, scroll origin, DWrite reading direction, RTL editor nav, opt-in icon mirroring (cursors not mirrored; D2). 8 steps, needs 2A cascade. Doc `docs/architecture/layout-direction.md`. 2A must accept non-text inherited values (direction, writing-mode).
- 2.5B (doc `docs/architecture/blend-layers.md`, 7 steps; fast path = multiply/screen/plus only, darken/lighten on layers D2) blend modes: fixed-function set via pipeline variants + full CSS set (overlay, soft-light, dodge/burn, difference, hue/sat/color/luminosity) via offscreen layer groups; groups also fix group opacity. Doc `docs/architecture/blend-layers.md`. Backdrop blur/filters = later follow-up on same layers.
- 2.5C vertical writing modes (vertical-rl/lr): vertical shaping + glyph rotation, axis-swapped layout, vertical caret/selection. Planner design doc `docs/architecture/writing-modes.md` in parallel with 2.5A; build after 2.5A merges (shares layout files). Risky → slice: layout axis swap, then text, then editing.
- New human check Q10: RTL + vertical text visible review.

**W3** 3A touch/gestures (INPUT-07; security: bound contact count) · 3B ImageCache (RENDER-10) · 3C stdx ShelfCursor (11 copies) + FlatMap glyph staging, byte-identical pixels.

**W4** 4A workbench integration of all closure features · 4B memory/frame cost (per-poll 379 KB alloc, per-row layout tree, atlas re-upload) + profile scopes, A/B vs wave 12 · 4C PNG/QOI via stdx ByteCursor (security) + guarded allocator for test builds.

**W5** 5A real-UIA Focus/SetTextSelection/ScrollIntoView · 5B stdx notify dedupe · 5C packaging notices · lead freezes `gate1`.

**User qualification:** Q1 visible two-window resize/DPI/monitor move · Q2 real IME (JP/CN), emoji panel, clipboard ↔ Notepad/Word · Q3 Narrator/NVDA · Q4 touch/pen if hardware · Q5 bidi/Devanagari/CJK/emoji at 100/150/200% · Q6 dialogs/prompts/open_url/jump list · Q7 clean-VM package launch · Q8 optional visible driver loss.

**Text stack (user 2026-11-13, F15 Chromium model):** design doc `docs/architecture/text-stack.md` (research lane) → HarfBuzz-class shaping on Windows replacing DirectWrite shaping, DirectWrite kept for rasterization, bundled fonts + engine fallback chain then system fonts for uncovered scripts (F15 revised), byte-compare shaping vs current DWrite on test corpus; then glyph-position/line-break golden tests also on Linux CI. Build before second-OS work; not a Windows-gate blocker.

**1.5L Linux portable lane (user 2026-11-13: WSL2 Ubuntu + Docker available):** not OS parity — window/renderer/input stay Windows-only. Pinned Linux c3c + Rust toolchain in WSL (script `tools/linux/bootstrap.sh`, mirrors Windows bootstrap pins; later a Dockerfile for reproducible CI); `tools/check-portable-linux.sh` builds native kernels (layout/path/svg/image/text) + runs the portable suite with `--safe=yes`. Catches LP64 vs LLP64 struct/ABI drift (`long`, `wchar_t`), Windows assumptions in portable code (separators, CRLF, stdlib), kernel build breaks. Later hosts the F15 Linux shaping golden tests. Exit: portable suite passes on Linux or each failure filed with cause. Next free build lane.

**1.5S AccessKit SetValue hardening (security, port today):** pinned `accesskit_windows` 0.34.0 `node.rs:1350` `value.to_string().unwrap()` in a UIA COM method, outside our `catch_unwind` → any same-desktop process can abort the app with an unpaired-surrogate BSTR; full BSTR allocated before our 2048 cap. Fix: vendored `[patch.crates-io]` crate with provenance (E_INVALIDARG on bad UTF-16, length check before conversion) + upstream PR draft (not sent without user OK). Check: native-smoke probe sends unpaired surrogate + 1 MiB BSTR → process alive, unsupported counter +1, nothing queued; shown failing on unpatched crate. Security review. See `docs/architecture/accessibility.md` §Security.
Merged d999d87 (vendored at `native/accessibility/vendor/accesskit_windows-0.34.0`; foreign ITextRangeProvider → E_INVALIDARG via `cast_object_ref`). Open: `accesskit_consumer` not swept (RangeFromPoint NaN, move helpers); poisoned-lock `unwrap`s; COM still marshals full string before cap; vendored LICENSE-* blobs CRLF vs LF hashes in provenance.json (add `.gitattributes -text` for vendor tree); upstream PR: not sent (user decision 2026-11-13); fix stays vendored.

**1.5S2 AccessKit consumer guards (security, next free build lane):** sweep `docs/reviews/accesskit-consumer-sweep-2026-11-13.md` → 2 client-triggerable aborts (D stale range root, A valueless TextRun), infinite hang B1 (empty run before paragraph nav, holds tree lock → UI freeze), count-bounded hangs B2-B4/C (≤2^31 steps). Fix plan §Fix plan items 1-5 at bridge `model.rs validate` + vendored W `upgrade_range`/`move_position`; no consumer vendoring. Check: harness cases D/A/B1/C as model rejects + W unit tests (timeouts), shown failing on old code; vendor + bridge cargo tests, provider smoke, check-native-accessibility. Reviewer high; verifier if fixes. User 2026-11-13: C3 semantics projection omits non-trailing empty text runs (editor stays exposed) so legit forms never fail publish.

**1.5T Complex-script line breaks:** `native/text/src/lib.rs:20` uses `LineSegmenter::new_for_non_complex_scripts` (same as upstream `line_wrapper.rs:546`) → Thai/Lao/Khmer/Myanmar break only at spaces. Switch to `new_dictionary` (text-stack T4); record DLL size delta; port-map divergence entry. Check: Thai sentence without spaces wraps inside words; existing wrapper tests green; test shown failing on old code. Add Thai to human check Q5.

**1.5M No-copy in-memory fonts:** `font_file.c3` passes null owner to `CreateInMemoryFontFileReference` → DWrite copies every bundled font (resident twice). Pass owner COM object (text-stack T9; landed as libc-buffer owner, not a C3 lease, see notes). Check: private bytes A/B after loading test fonts; font lifetime tests (lease released only after DWrite releases owner).
Impl notes (w15/15m): owner = C3-implemented IUnknown in `platform/windows/font_file.c3` (atomic refcount; final Release frees only a libc buffer → safe on any thread, no C3 lease/allocator touched; worker-thread release tested). `font_bytes` keeps its copy contract (one owner copy replaces DWrite's copy → neutral); new `font_static_bytes` borrows process-lifetime bytes (`$embed`) → zero copies. DWrite drops the owner when the last face/collection/loader user goes (shared factory keeps no ref). Private-bytes A/B (-O1, 8× segoeui.ttf 960,076 B): old `font_bytes` 7,786,496-7,892,992 B; new `font_bytes` 7,786,496-7,790,592 B; new `font_static_bytes` 61,440-163,840 B (≈ -7.6 MB). 11 test fonts (11,240 B total) below heap/page noise (-69,632..241,664 B both builds). Tests `tests/platform/windows/font_owner.c3` (focused `tests/focused/font_owner_native.c3`); lifetime check fails with null owner. Borrow path then gained a VirtualQuery guard (committed MEM_IMAGE, READONLY/EXECUTE_READ, whole range) → heap/stack bytes reject with INVALID_FONT_FILE (A/B above predates it: harness borrowed a heap buffer); test fails with guard removed.

**1.5W tooling (blocks every lane):** (a) `tools/check-runtime.ps1` compile line ≈32.8K chars > 32,767 Windows limit → pass source/test directories to c3c `compile` instead of expanded file lists (c3c accepts dirs; scratch proof `runtime-dirs.ps1`); same sweep for other check scripts near limit. (b) Pin `--fp-math=strict` in every compile line (`tools/build/windows.ps1:144` CompilerOptions, `build-project.ps1:25,32`, `check-portable.ps1:49`, `check-taffy.ps1:15`); c3c -O4/-O5 silently switch to relaxed/fast. Check: stock check-runtime passes on master + with 1 KB of extra dummy file names; IR of a probe module has no `fmuladd|contract|reassoc`.

**Upstream drift (audit `docs/reviews/upstream-drift-2026-11-13.md`):**
- 1.5U attribution cleanup (rescoped 2026-11-13, fork direction: drift tooling DROPPED): stamp missing attributions with full `crates/…/src/` paths (audit list); fix shorthand/ambiguous refs; port-inventory.md:83,86,87 stale rows; port-map: record fork point + divergences (renderer source, path AA, display-change defer, window placement). Check: attribution lint script (no upstream fetch) clean on master. [S]
- 1.5P path renderer per upstream #66809 (winding coverage, drop Lyon tessellation/MSAA). Design `docs/architecture/path-coverage.md` (7 steps; security review steps 2, 3, 5; partial pin ffe0fa29); closes path edge AA. Renderer steps after 1.5H3 or coordinate Scene ownership.
- 1.5V Levien shadow (#66812) + window placement on active display (#61459). Small slices.
- Renderer perf PRs #66806/07/10/11/98 → fold into W4B after measurement.

**Text stack S1-S8:** `docs/architecture/text-stack.md` (HarfRust shaper + read-fonts/skrifa + ICU4X, DWrite raster only). S1 (corpus + DWrite oracle) can start anytime; S2/S3/S7 security review.

**Accessibility NOW hooks (F16 phased):** `accessibility.md` steps N1 (dump/goldens), N3 (EXPAND/COLLAPSE/SCROLL_INTO_VIEW + element-addressed click), N4 (row set position, focused-row pin) touch only GPUI-core → queue as build steps; N2 after 1.5H; N5-N8 ride FW-D/FW-F.

**Framework early start (user 2026-11-13):** after FW-B spec lands → FW-C compiler front end + FW-E binding generator in parallel with gate (no GPUI core files). Research lane next items: `accessibility.md` (F16), `text-stack.md`, upstream-drift audit (record pinned upstream commit per ported module in port-progress).

**Phase B (post-gate):** ELEMENT-08 range reuse, inspector, TOOLS-05 audit, REVIEW items, platform boundary (renderer owns window `renderer.c3:29`; input polled via renderer `runtime/poll.c3:13`) = A11Y-04 seam.

## Gate checklist → framework vertical slice

1. Phase A merged; frozen `gate1` passes all suites + 128 compile_fail + tooling tests + Vulkan/D3D12 pixels.
2. Workbench exercises every closure feature.
3. Q1-Q3, Q5-Q6 run by user and recorded.
4. Startup/idle/CPU/memory/frame p50/p95 recorded; budget set.
5. Ledger updated by criterion review; v2 rescope approved by user.
6. Unqualified items listed explicitly.
7. Platform-boundary decision recorded.

## Open calls (defaults taken)

- C1 stdx vendored copy.
- C2 smallvec deferred.
- C3 resolved (user 2026-11-13): implement LAYOUT-09/RENDER-09 incl. vertical writing modes → W2.5; no rescope.
- C4 memory budget after 4B A/B.
- C5 port portable gesture recognizer; Windows producer only if pinned has one.
- C6 platform-boundary refactor = first framework step, not gate blocker.
- C7 keep 64-object capacities; no lease adoption.
- C8 stdx LICENSE missing: same-owner private vendoring proceeds; provenance records "no license file yet (stdx D5)".

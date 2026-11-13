# Engine gates and triage

Plan: [two-track-plan.md](architecture/two-track-plan.md). Boxes, progress, sign-off: [ROADMAP.md](../ROADMAP.md).
Test: serves FW-F slice or FW-I proof apps (Lumen = VeryaOS, Ember & Ash = Vortex) or mandatory (legal, security,
user decision) → KEEP; real need, no consumer yet → LATER + trigger; parity-only → DROP.

## Gates
- **G-F** → unlocks FW-D. Tree/Scene capacity for 100k nodes, state styles, text cascade, a11y hooks, engine ABI,
  layer check, rename, memory/frame baseline, real IME (Q2).
- **G-W** → unlocks FW-I + public release (with FW-A11Y). G-F + images, chrome, blend layers, materials, transitions,
  shadows, paths, UIA provider, packaging/notices, Q1-Q13.
- No gate = "Windows port complete". Other OS after G-W + FW-F. Unexecuted qualification listed, never passed.
- Engine resources keep explicit lifetimes; runtime checks stay on in optimized builds.

## Stages (old table)
| Stage | Call | Reason |
|---|---|---|
| Windows core feature closure | KEEP → G-F + G-W item lists | parity wording ("remaining core behaviors") dropped |
| Working-prototype gate | KEEP → G-W sign-off | FW-F budgets gate-blocking (framework-direction.md FW-F) |
| First framework vertical slice | KEEP = FW-F | no script engine at all (F1) |
| Authoring + design proofs | KEEP → FW-G + FW-I; scripting DROP | F1 |
| Other OS parity | LATER | after G-W + FW-F; text stack + 1.5L keep portability |
| Hour-count target (ended 2026-11-14) | DROP | expired; time not a planning input |

## Ledger milestones (port-progress.json, frozen baseline 1)
| Id | Call | Reason / where |
|---|---|---|
| CORE-09 | KEEP | code done (1A); Q1 G-W |
| CORE-10 | KEEP part | 2B-1 done; tier-3 chrome 2B-2 G-W (F15 custom chrome); residue LATER |
| ELEMENT-08 | LATER | partly shipped; range reuse on FW-F list profile |
| ELEMENT-10 | KEEP done | 1B |
| LAYOUT-07 | KEEP G-F | 2A; cross-component text inheritance (FW-B CSS table) |
| LAYOUT-08 | DROP | criterion review only; named areas in Backlog |
| LAYOUT-09 | LATER | user postponed 2026-11-13 (K10); 2.5A/2.5C in Backlog |
| LAYOUT-10 | DROP | review only; perf → 4B |
| INPUT-07 | LATER | 3A touch; buttons/cursors done |
| INPUT-09 | KEEP | Q5 G-W |
| INPUT-10 | KEEP G-F | Q2; F17 IME hard requirement in FW-F |
| TEXT-09 | DROP | review only; integration in 4A |
| TEXT-10 | KEEP | Q5 G-W |
| RENDER-05 | KEEP G-W | 1.5P path AA (icons); review part DROP |
| RENDER-07 | KEEP done | 1C; multi-stop/radial → E-CSS |
| RENDER-09 | KEEP G-W | 2.5B; layers base for E-M materials (Lumen) |
| RENDER-10 | KEEP | 0A/1C done; 3B-3 G-W; Q8 LATER |
| ASYNC-08/09 | KEEP done | 1B; CSS transitions → E-T G-W |
| ASYNC-10 | KEEP done | w1/async; residue LATER |
| WINDOW-04 | KEEP part | Q6 dialogs/prompts (F15 native dialogs); Win32 menu bar LATER |
| WINDOW-05 | KEEP | Q1 + Q9 G-W |
| A11Y-02 | KEEP G-W | E-A11Y1 (F16) |
| A11Y-04 | LATER | other-OS adapter; seam in E-A11Y1 |
| A11Y-05 | KEEP | Q3 G-W; slice Q14-Q16 FW-A11Y |
| TOOLS-03 | KEEP | profile scopes 4B G-F; inspector FW-G over engine dumps |
| TOOLS-04 | KEEP G-W | 5C notices + Q7; budgets 4B; E-D proposed |
| TOOLS-05 | DROP | audit stopped 2026-11-13 |
| MAC-01..05, LINUX-01..05 | LATER | other-OS phase |

## Wave items W1.5-W5
| Item | Call | Reason |
|---|---|---|
| 1.5B/C/D/E/G | per api-gaps-w15.md §Re-rank | KEEP G1, S1-S4, W1, T1-T3; rest DONE/LATER/DROP there |
| 1.5S2 | KEEP G-F | client-triggerable abort/hang (security) |
| 1.5H/H2/H3 | KEEP G-F | FW-D/FW-F 100k nodes |
| A11Y-N1..N4 | KEEP G-F | F16 hooks; FW-F a11y golden; 10k row semantics |
| 2A | KEEP G-F | text cascade; carries direction for 2.5A |
| 1.5M | KEEP G-F | FW-F memory budget; bundled fonts F15 |
| 4B | KEEP G-F | FW-F budgets need baseline + profile scopes |
| E-L/E-R/E-A | KEEP G-F | layer rule; name; engine-owned ABI |
| 2B-2 tier-3 chrome | KEEP G-W | F15 custom chrome; Lumen shell |
| 2B-2 menu bar | LATER | F15 opt-in, no consumer |
| 2B-2 BUTTON_LAYOUT, window bell forwarder | DROP | Linux decoration layout / app bell done (C20) |
| 2B residue (urls, recent docs, window_stack, on_app_restart) | LATER | no FW/proof consumer |
| 2C residue | LATER | trigger FW-D background work |
| 2.5A, 2.5C | LATER | user postponed (K10) |
| 2.5B | KEEP G-W | user C3; base of E-M |
| E-M, E-T, E-CSS | KEEP G-W | Lumen materials/motion tokens; CSS table ◐ rows |
| 3A | LATER | no touch target yet |
| 3B-3 | KEEP G-W | proof-app images |
| 3C | LATER | ShelfCursor dedupe; FlatMap staging folds into 1.5H3 step 3 if same path |
| 4A | KEEP G-W | integration harness |
| 4C | KEEP G-W | untrusted image bytes (security) |
| 5A | KEEP G-W | → E-A11Y1 |
| 5B | LATER | maintenance |
| 5C | KEEP G-W | Apache/wgpu notices mandatory |
| gate1 freeze | replaced | gate-f / gate-w freezes |
| 1.5P, 1.5V, 1.5T | KEEP G-W | path AA, material shadows, Thai/Lao breaks (F15) |
| 1.5U | KEEP G-W | attribution mandatory |
| 1.5L, text stack | KEEP non-gate | LP64 drift, F15 goldens; before second OS |
| Phase B: inspector | → FW-G | framework dev tool over engine dumps |
| Phase B: TOOLS-05, REVIEW items | DROP | parity bookkeeping |
| Phase B: platform boundary | LATER | second OS (C12) |

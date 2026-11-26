# accesskit_consumer sweep (2026-11-13)

Research lane, read-only. `accesskit_consumer` 0.38.0 (C) reached from vendored `accesskit_windows` 0.34.0 (W)
COM entry points. Harness (scratch, pinned crates, offline) reproduced every row in debug + release.
Release build (`tools/build/accessibility.ps1:15`, no `[profile]`) → overflow-checks off; panic = unwind → abort in COM.

## Reachable sites

| # | Site | Chain | Trigger | Severity |
|---|---|---|---|---|
| D | C/node.rs:980 `parent_and_index().unwrap()` | any upgraded range → `comparable()` (GetText, Move*, CompareEndpoints, Expand, GetAttributeValue, GetBoundingRectangles) | client holds range; app update moves same-id TextRun out of range root. `WeakRange::upgrade` (C/text.rs:924) no root check | abort, release + debug |
| A | C/text.rs:696, :72 `value().unwrap()` | GetText; Move/Expand Paragraph/Word | TextRun without value mid text root; bridge `model.rs validate` + C3 `properties.c3:24` accept it | abort |
| B1 | C/text.rs:543-551 `backward_to_paragraph_start` | Expand(Paragraph), Move(Paragraph, <0) | run preceded by empty run | infinite hang holding tree read lock → app update blocks on write lock (W/adapter.rs:499) → UI freeze; benign Narrator nav triggers |
| B2 | C/text.rs:337 `character_index - 1` | Move*(Character, <0) | start of run after empty run | release: usize::MAX + loop ≤ \|count\| (2^31); debug abort |
| B3 | C/text.rs:308-318 | Move*(Character, >0) | end of run before non-final empty run | loop ≤ \|count\|, stores invalid index |
| B4 | `backward_to_line_start` no progress | Move(Line, <0) | empty-run shape | loop ≤ \|count\| |
| C | C/text.rs:343-360 `forward_to_format_end` | MoveEndpointByUnit(End, Format, i32::MAX) → W/text.rs:195 | ≥2 runs differing language/font | no progress, ~16 min/call, read lock held |

Latent (model never sets today; validate before adding): `next_on_line`/`previous_on_line` unwrap + cycles,
`character_positions`/`widths` length, `word_starts` `as u8` truncation + order.

Safe under current invariants: NaN/inf points, slicing, GetSelection, hit_test, FindText/RangeFromChild, recursion
(explicit stacks), bounded work under 256 nodes / 8192 chars / 64 KiB caps. `GetText` ignores `maxLength` (correctness).

## Fix plan (step 1.5S2; guard at choke points, do not vendor consumer)

1. D: W/text.rs `upgrade_range` → reject when start/end node not descendant of range root → UIA_E_ELEMENTNOTAVAILABLE.
2. A: `model.rs validate` → TextRun ⇒ characters present.
3. B: `model.rs validate` → empty TextRun allowed only as last TextRun in preorder within every text-root ancestor
   (Label, Document, Terminal, text inputs per C/node.rs:545). O(n·depth).
4. C + defense: W/text.rs `move_position` → stop on no progress or index > len; cap steps at
   `min(|count|, MAX_TEXT_MOVE_STEPS)`, const-assert ≥ CHARACTERS + NODES + 1.
5. PROVENANCE changes 9-10 + "consumer swept"; regressions fail on old code; B1/C tests under timeout.
6. Optional: mirror A/B in C3 `properties.c3`; `GetText` honours `maxLength`; `[profile.release] overflow-checks = true`.

Later: vendor consumer + fix empty-run navigation (lifts rule 3). Poisoned tree lock residual unchanged.

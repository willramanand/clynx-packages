# Ptah status (Crux rewrite, 2026-11-25)

## NOW
- **Step 0 DONE:** Tagged C3 `master` (`0bbe9c4`) as `c3-final`, pushed `master`, `c3-final`, `perf/15h3`, and `a11y/n3` to `origin`, pruned stale `C:/repos/ptah-wt` entries, and archived C3 tree into `reference/c3/` (`9b428dd`).
- **Step 1 (P0.1) READY FOR USER REVIEW:** Drafted G0 design doc [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) (decisions D1–D10), initialized [docs/crux-friction.md](docs/crux-friction.md) (`P-001..P-006`), and updated [ROADMAP.md](ROADMAP.md) (P0–P8) and [AGENTS.md](AGENTS.md).

## NEXT
- **Gate:** Walk through `docs/architecture/ptah-design.md` (D1–D10) with the user. **No Crux engine code until user approves G0.**
- After G0 approval: start **P1** (headless engine vertical slice: `crux.toml` skeleton, `core`, retained SoA `NodeStore`, Crux-native flex+grid layout, DirectWrite/mock text + F17 editing, input, a11y hooks, `NullRenderer`, `.uib` bundle validator + VM + store + keyed patches).

## Toolchain & Dependencies
- Crux compiler (Windows, user-refreshed; never edit `cairn`): `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (`cruxc 0.4.1-prototype`).
- Rhift (`C:/repos/rhift`, read-only): G1 complete, entering G2. Ptah P3 integrates Rhift once G2 lands.
- Friction log: 6 pre-tracked in-flight items (`P-001..P-006`) in `docs/crux-friction.md`.

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`.
- Never link or port `reference/c3/` line-by-line (reference only).
- Push only with user OK. Focused conventional commits, no attribution trailers.
- Keep `STATE.md` <= 40 lines.

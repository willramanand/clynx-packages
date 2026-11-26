# Ptah status (Crux rewrite, 2026-11-25)

## NOW
- **P0 DONE (pushed):** C3 archived to `reference/c3/` (`c3-final` + `perf/15h3` + `a11y/n3` pushed); G0 design doc [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved by user (D1–D10; D3 drops C3 veneer — C11 + C++17 + Crux first).
- **Starting P1 (Headless Engine Vertical Slice):** P1.0 Crux package skeleton (`crux.toml`, `src/`, `tools/check.ps1`) -> P1.1 core app/loop/timers + retained SoA `NodeStore` -> P1.2 Crux-native flex+grid layout -> P1.3 text/edit -> P1.4 input/a11y/`NullRenderer` -> P1.5 `.uib` bundle validator/VM/store/keyed patches -> P1.6 headless vertical slice gate.

## NEXT
- Land P1.0 package skeleton + P1.1 core & retained SoA `NodeStore` with `crux test` green (dev + release).

## Toolchain & Dependencies
- Crux compiler (Windows, user-refreshed; never edit `cairn`): `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (+ `crux.exe`, `0.4.1-prototype`).
- Rhift (`C:/repos/rhift`, read-only): G1 complete, entering G2. Ptah P3 integrates Rhift once G2 lands.
- Friction log: `P-001..P-006` pre-tracked in [docs/crux-friction.md](docs/crux-friction.md).

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`. Never link or port `reference/c3/` line-by-line.
- Push only with user OK. Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.

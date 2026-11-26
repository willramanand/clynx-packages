# Ptah status (Crux rewrite, 2026-11-25)

## NOW
- **P0 DONE (pushed `e6bd530`):** C3 archived to `reference/c3/` (`c3-final` + `perf/15h3` + `a11y/n3` pushed); G0 design doc [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved by user (D1–D10; C3 veneer dropped).
- **P1.0 + P1.1 DONE (local commit):** Crux package skeleton (`crux.toml`, `crux.lock`, `tools/check.ps1`), `core::{scale, clock, timers, app}`, and retained SoA `tree::node_store` (`TreeLink` 24 B, `LayoutBox` 48 B, `ExtHandles` 32 B, `NodeStyle` <= 168 B; generational handles, keyed moves, iterative subtree destroy, 4-level dirty propagation with layout-boundary containment).
- **Gate:** `tools/check.ps1` + `tools/check.ps1 -Release` **11/11 tests PASS** on `crux 0.4.1-prototype`.

## NEXT
- **P1.2:** Crux-native Flex + Grid layout engine (`src/layout/`) with 2-slot cache, real text baselines, dirty subtree pruning, and CSS/Taffy conformance tests.
- Then P1.3 (text/DirectWrite/F17 edit controller) -> P1.4 (input/a11y/`NullRenderer`) -> P1.5 (`.uib` bundle validator/VM/store/keyed patches) -> P1.6 (headless vertical slice gate).

## Toolchain & Friction
- Crux compiler (Windows, user-refreshed; never edit `cairn`): `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (+ `crux.exe`, `0.4.1-prototype`).
- Rhift (`C:/repos/rhift`, read-only): G1 complete, entering G2.
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-007` (added `P-007`: struct field defaults reject composite array literals `[0.0; 4]`).

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`. Never link or port `reference/c3/` line-by-line.
- Push only with user OK. Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.

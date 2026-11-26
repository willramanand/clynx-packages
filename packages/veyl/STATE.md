# Ptah status (Crux rewrite, 2026-11-25)

## NOW
- **P0 DONE (pushed `e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10; C3 veneer dropped).
- **P1.0–P1.3 DONE (local commits):** Crux package skeleton, `core::{scale, clock, timers, app}`, retained SoA `tree::node_store`, Crux-native Flex+Grid `layout::engine` (multi-slot cache, real baselines), and `text::{backend, atlas, edit}` (`TextBackend`, `MockTextBackend`, growable `GlyphAtlas`, F17 `EditController` + IME + F12 `@bind` queue/reject/echo suppression).
- **Gate:** `tools/check.ps1` + `-Release` **21/21 tests PASS** on `crux 0.4.1-prototype`.

## NEXT
- **P1.4:** Input (hit-test, pointer capture, focus scopes, keymap chords/actions), A11y (`A11yNode`/`A11ySnapshot`/`a11y-dump/1` + semantic actions), and `render::{paint_list, backend}` (`NullRenderer` with clip/damage validation).
- Then P1.5 (`.uib` bundle validator/VM/store/keyed patches) -> P1.6 (headless vertical slice gate) -> P2 (C ABI + veneers).

## Toolchain & Friction
- Crux compiler (Windows, user-refreshed; never edit `cairn`): `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (+ `crux.exe`, `0.4.1-prototype`).
- Rhift (`C:/repos/rhift`, read-only): G1 complete, entering G2.
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-008`.

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`. Never link or port `reference/c3/` line-by-line.
- Push only with user OK. Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.

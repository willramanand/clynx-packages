# Ptah status (Crux rewrite, 2026-11-25)

## NOW
- **P0 DONE (pushed `e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10; C3 veneer dropped).
- **P1.0–P1.4 DONE (local commits):** Package skeleton, `core::{scale, clock, timers, app}`, retained SoA `tree::node_store`, Flex+Grid `layout::engine`, `text::{backend, atlas, edit}`, `input::router` (hit-test, pointer capture, focus traps, keymap chords, `InputQueue`), `a11y::tree` (`a11y-dump/1`, UI5301 overflow policy), and `render::backend` (64 B `QuadInstance`, `PaintList`, `NullRenderer`).
- **Gate:** `tools/check.ps1` + `-Release` **25/25 tests PASS** on `crux 0.4.1-prototype`.

## NEXT
- **P1.5:** `.uib` container/format validator & writer (`bundle::format`, `bundle::writer`), Expression ISA v1 VM (`framework::vm`), reactive store with `linear BatchTxn`, keyed `list<R>`, virtual `model<R>`, and hot reload (`framework::store`).
- Then P1.6 (headless vertical slice gate) -> P2 (C ABI + generated C/C++17/Crux veneers).

## Toolchain & Friction
- Crux compiler (Windows, user-refreshed; never edit `cairn`): `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (+ `crux.exe`, `0.4.1-prototype`).
- Rhift (`C:/repos/rhift`, read-only): G1 complete, entering G2.
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-009`.

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`. Never link or port `reference/c3/` line-by-line.
- Push only with user OK. Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.

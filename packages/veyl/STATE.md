# Ptah status (Crux rewrite, 2026-11-25)

## NOW
- **P0 DONE (pushed `e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10; C3 veneer dropped).
- **P1.0–P1.5 DONE (local commits):** Package skeleton, `core::{scale, clock, timers, app}`, `tree::node_store`, Flex+Grid `layout::engine`, `text::{backend, atlas, edit}`, `input::router`, `a11y::tree`, `render::backend`, `bundle::{format, writer}` (zero-trust `.uib` loader, ISA v1 verifier, Kahn DAG, B12 hash), `framework::{vm, store}` (`linear BatchTxn`, keyed list, 10k `VirtualModel` window, hot reload).
- **Gate:** `tools/check.ps1` + `-Release` **31/31 tests PASS** on `crux 0.4.1-prototype`.

## NEXT
- **P1.6:** End-to-end headless vertical slice gate (Counter + `@bind` IME text input + `@if` conditional + 10k virtual list + theme-token switch + `a11y-dump/1` + bundle mutation fuzz).
- Then **P2:** C ABI core (`ptah_get_api`, handles, `PtahDiag`) + generated C11, C++17, and Crux veneers.

## Toolchain & Friction
- Crux compiler (Windows, user-refreshed; never edit `cairn`): `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (+ `crux.exe`, `0.4.1-prototype`).
- Rhift (`C:/repos/rhift`, read-only): G1 complete, entering G2.
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-009`.

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`. Never link or port `reference/c3/` line-by-line.
- Push only with user OK. Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.

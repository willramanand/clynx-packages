# Ptah status (Crux rewrite, 2026-11-25)

## NOW
- **P0 DONE (pushed `e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10; C3 veneer dropped).
- **P1 COMPLETE (P1.0–P1.6):** Full headless Crux engine + reactive framework runtime (`core`, `tree::node_store`, `layout::engine`, `text::{backend, atlas, edit}`, `input::router`, `a11y::tree`, `render::backend`, `bundle::{format, writer}`, `framework::{vm, store, slice_test}`).
- **P2.1 DONE:** C11 ABI ground truth (`include/ptah/{ptah.h, ptah_framework.h}`, `*.abi.json`), `ptah_get_api`, generational `HandleTable`, `DiagRing`, poster MPSC, `PtahEngineApi`/`PtahFrameworkApi`/`PtahDebugApi`, `tests/abi/ptah_facts.c` (`clang -std=c11 -Wall -Wextra -Werror` OK).
- **Gate:** `tools/check.ps1` + `-Release` **33/33 tests PASS** on `crux 0.4.1-prototype`.

## NEXT
- **P2.2:** Metadata-driven generator (`tools/bindgen/`) emitting **C11**, **C++17**, and **Crux** veneers (`bindings/{cpp,crux}/`, no C3 veneer).
- **P2.3:** Multi-host & DLL gate (full DLL link once Cairn `RF2.a`/`RF2.b` lands).

## Toolchain & Friction
- Crux compiler (Windows, user-refreshed; never edit `cairn`): `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (+ `crux.exe`, `0.4.1-prototype`).
- Rhift (`C:/repos/rhift`, read-only): G1 complete, entering G2.
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-009`.

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`. Never link or port `reference/c3/` line-by-line.
- Push only with user OK. Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.

# Ptah status (Crux rewrite, 2026-11-25)

## NOW
- **P0 DONE (pushed `e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10; C3 veneer dropped).
- **P1 COMPLETE (P1.0–P1.6):** Full headless Crux engine + reactive framework runtime (`core`, `tree::node_store`, `layout::engine`, `text::{backend, atlas, edit}`, `input::router`, `a11y::tree`, `render::backend`, `bundle::{format, writer}`, `framework::{vm, store, slice_test}`).
- **P2.1 DONE (`448b4f8`):** C11 ABI headers (`include/ptah/*.h`, `*.abi.json`), `ptah_get_api`, `HandleTable`, `DiagRing`, poster MPSC, `PtahEngineApi`/`PtahFrameworkApi`/`PtahDebugApi`, `ptah_facts.c`.
- **P2.2 DONE:** Metadata-driven generator (`tools/bindgen/`), C++17 RAII header (`bindings/cpp/ptah.hpp`), external Crux C-ABI veneer (`bindings/crux/ptah.cx`), zero C3 veneer, smoke & schema tests.
- **Gate:** `tests/tools` **6/6 OK** (C11, C++17 compile+run, Crux `cruxc check`); `tools/check.ps1` + `-Release` **33/33 PASS**.

## NEXT
- **P2.3:** Multi-host & DLL gate (activates full DLL link once Cairn `RF2.a`/`RF2.b` lands; prepare host-loop wait-source, forged-handle fuzz & no-abort gate tests).
- **P3:** Rhift renderer (blocked on Rhift G2 landing).

## Toolchain & Friction
- Crux compiler (Windows, user-refreshed; never edit `cairn`): `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (+ `crux.exe`, `0.4.1-prototype`).
- Rhift (`C:/repos/rhift`, read-only): G1 complete, waiting user go-ahead for G2.
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-009`.

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`. Never link or port `reference/c3/` line-by-line.
- Push only with user OK. Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.

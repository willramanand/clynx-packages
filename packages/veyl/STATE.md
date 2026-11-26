# Ptah status (Crux rewrite, 2026-11-25)

## NOW
- **P0 DONE (pushed `e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10; C3 veneer dropped).
- **P1 COMPLETE (P1.0–P1.6):** Full headless Crux engine + reactive framework runtime (`core`, `tree::node_store`, `layout::engine`, `text::{backend, atlas, edit}`, `input::router`, `a11y::tree`, `render::backend`, `bundle::{format, writer}`, `framework::{vm, store, slice_test}`).
- **P2 COMPLETE (P2.1–P2.3):** C11 ABI (`include/ptah/*.h`, `ptah_get_api`, `HandleTable`, `DiagRing`, poster MPSC), `tools/bindgen/` (`c`, `cpp`, `crux`, no C3 veneer), `bindings/{cpp/ptah.hpp, crux/ptah.cx}`, panic-free `ptah_get_api` (`--deny-panic-from=ptah_get_api`), 1M ABI fuzz, and real linked C11 / C++17 / external Crux / Win32 `host_loop.c` Counter executables (full DLL link activates once Cairn `RF2.a`/`RF2.b` lands).
- **Gate:** `tests/tools` **11/11 OK**; `tools/check.ps1` + `-Release` **34/34 PASS**.

## NEXT
- **P4 headless track (while P3 awaits Rhift G2):** `.uix` compiler (`P4.2`) / F11 headless behavior primitives (`P4.1`) in Crux.
- **P3:** Rhift renderer (blocked on Rhift G2 landing).

## Toolchain & Friction
- Crux compiler (Windows, user-refreshed; never edit `cairn`): `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (+ `crux.exe`, `0.4.1-prototype`).
- Rhift (`C:/repos/rhift`, read-only): G1 complete, waiting user go-ahead for G2.
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-009`.

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`. Never link or port `reference/c3/` line-by-line.
- Push only with user OK. Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.

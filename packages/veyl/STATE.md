# Ptah status (Crux rewrite, 2026-11-25)

## NOW
- **P0 DONE (pushed `e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10; C3 veneer dropped).
- **P1 COMPLETE (P1.0–P1.6):** Full headless Crux engine + reactive framework runtime (`core`, `tree::node_store`, `layout::engine`, `text::{backend, atlas, edit}`, `input::router`, `a11y::tree`, `render::backend`, `bundle::{format, writer}`, `framework::{vm, store, slice_test}`).
- **P2 COMPLETE (P2.1–P2.3):** C11 ABI (`include/ptah/*.h`, `ptah_get_api`, `HandleTable`, `DiagRing`, poster MPSC), `tools/bindgen/` (`c`, `cpp`, `crux`), `bindings/{cpp/ptah.hpp, crux/ptah.cx}`, panic-free `ptah_get_api`, 1M ABI fuzz, linked C11 / C++17 / external Crux / Win32 `host_loop.c` Counter executables.
- **P4.2a DONE:** Crux `.uix` compiler (`src/uix/{diag, ast, parser, compiler, uix_test}.cx`): Pratt expr parser, scalar/opt/builtin typechecker, static derived DAG + cycle rejection (`UI2401`), handler state-only writes (`UI2201`), `@bind` checks (`UI2301`), F16 a11y checks (`UI3301`/`UI3303`), CSS subset (`UI4101`/`UI4102`), `.uib` + `.meta.json` emission, E2E bindgen -> C11/C++17/Crux check.
- **Gate:** `tools/check.ps1` + `-Release` **37/37 PASS**; `tests/tools` **12/12 OK**.

## NEXT
- **P4 headless track (while P3 awaits Rhift G2):** `P4.2b` native Crux `ptah` CLI (`check`, `build`, `inspect`, `watch`, `bindgen`, `lsp`) -> `P4.1` F11 behavior primitives -> Win32/DirectWrite/`DisplayList` CPU foundation + `P5` desktop/UIA.
- **P3:** Rhift renderer (blocked on Rhift G2 landing).

## Toolchain & Friction
- Crux compiler (`0.4.1-prototype`, Windows, read-only): `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (+ `crux.exe`).
- Rhift (`C:/repos/rhift`, read-only): G1 complete, waiting user go-ahead for G2.
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-009`.

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`. Never link or port `reference/c3/` line-by-line.
- Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.

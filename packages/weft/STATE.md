# Weft state

Current: M0 + M1 complete (D7/D1/D2/D3: eager route validation, Host/lifecycle, DI container, typed layered config; 29 weft host tests + 6x2 target checks + 3 reject fixtures green). Starting M2 (D4/D5/D6/D8/D9: Filters, Error advice, Binding v2, Content negotiation, Test kit, `samples/todo_api`) → M3.

Key paths:
- Design: `docs/architecture/weft.md`
- cairn std http: `C:/repos/cairn/stdlib/std/http/` (router.cx sections a–f mapped in design §3.1)
- cairn tests: `tests/test_compiler.py` (inline http programs), `tests/std_os/http/*.cx` (18)
- cairn main ahead 58 + local edits: never touch; work in worktrees only.

Decisions: name `weft`, annotations `@weft::X`, manifest `clynx.toml`. Pure move; new designs additive.

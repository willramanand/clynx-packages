# Weft state

Current: M0 + M1 + M2 complete (D4 Filters, D5 Error advice / RFC 9457, D6 Binding v2 + validation + bounded multipart, D8 Content negotiation, D9 Test kit in-memory + live HTTP, `samples/todo_api`; all weft + todo_api tests + 6x2 target checks green). Starting M3 (D10 OpenAPI 3.1, D11 Auth, D12 Ops w/ std::diag & /health, WebSocket route helpers).

Key paths:
- Design: `docs/architecture/weft.md`
- cairn std http: `C:/repos/cairn/stdlib/std/http/` (router.cx sections a–f mapped in design §3.1)
- cairn tests: `tests/test_compiler.py` (inline http programs), `tests/std_os/http/*.cx` (18)
- cairn main ahead 58 + local edits: never touch; work in worktrees only.

Decisions: name `weft`, annotations `@weft::X`, manifest `clynx.toml`. Pure move; new designs additive.

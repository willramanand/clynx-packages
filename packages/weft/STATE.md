# Weft state

Current: M0 extraction complete (cairn `87e8a2307`, 27 weft tests + 6x2 target checks green). Starting M1 (D7/D1/D2/D3: Host, DI, Typed Layered Config) → M2 → M3.

Key paths:
- Design: `docs/architecture/weft.md`
- cairn std http: `C:/repos/cairn/stdlib/std/http/` (router.cx sections a–f mapped in design §3.1)
- cairn tests: `tests/test_compiler.py` (inline http programs), `tests/std_os/http/*.cx` (18)
- cairn main ahead 58 + local edits: never touch; work in worktrees only.

Decisions: name `weft`, annotations `@weft::X`, manifest `clynx.toml`. Pure move; new designs additive.

# Weft state

Current: M0 extraction. E0 + E1 + E2 merged.
Next: E3 cairn std::http cleanup (delete moved framework code, relocate mime_for_path to std::http::types, migrate cairn transport tests, regen std-index) → E4 sign-off → M1–M3.

Key paths:
- Design: `docs/architecture/weft.md`
- cairn std http: `C:/repos/cairn/stdlib/std/http/` (router.cx sections a–f mapped in design §3.1)
- cairn tests: `tests/test_compiler.py` (inline http programs), `tests/std_os/http/*.cx` (18)
- cairn main ahead 58 + local edits: never touch; work in worktrees only.

Decisions: name `weft`, annotations `@weft::X`, manifest `clynx.toml`. Pure move; new designs additive.

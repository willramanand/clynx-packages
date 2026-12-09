# Weft state

Current: M0 extraction. E0 + E1 merged (cairn 7406c576b). Paused (user 2026-12-09) until std G1–G4 sweep lands
(root ROADMAP Order step 3).
Next (on resume): E2 weft skeleton + move (design §2, §5.2), on post-sweep std (context-ready http).

Key paths:
- Design: `docs/architecture/weft.md`
- cairn std http: `C:/repos/cairn/stdlib/std/http/` (router.cx sections a–f mapped in design §3.1)
- cairn tests: `tests/test_compiler.py` (inline http programs), `tests/std_os/http/*.cx` (18)
- cairn main ahead 58 + local edits: never touch; work in worktrees only.

Decisions: name `weft`, annotations `@weft::X`, manifest `clynx.toml`. Pure move; new designs additive.

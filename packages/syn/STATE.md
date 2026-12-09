# Syn state

Current: design approved 2026-12-08 (doc §12 Q1–Q3, Q5 resolved per recommendation; Q4 waits for macOS host).
SP done: S-P1..S-P4 merged to cairn main (4b4af9f5b, local, unpushed). Windows + Linux (WSL) run, macOS checked.
Windows `create_new` on existing dir now → already_exists (documented contract).
Next: S0 skeleton → S1–S3 → M1.

Key paths:
- Design: `docs/architecture/syn.md` (API §3, names/sizes §5, backends §6, std primitives §10, open Qs §12)
- Roadmap: `ROADMAP.md` (M0 std + core, M1 Windows + directory = v0.1, M2 Linux, M3 macOS blocked, M4 later)
- Precedent secret type: `C:/repos/cairn/stdlib/std/sql/wire/secret.cx`
- Wipe pattern to lift: `C:/repos/cairn/stdlib/std/memory/cleansing.cx:53-63`
- Dynamic-load pattern: `../veyl/src/platform/linux/text_f15.cx:224`; link libs: cairn `docs/manual/17-c-interop.md:556`

Decisions (doc §8): 2560 B portable value cap; lowercase names; `Interaction.never` default; `get` → `T?`,
`require` only on DirectorySource; no fallback; no provider interface (`Provider.memory` test double);
libsecret + Security via `std::dylib`, advapi32 linked; macOS file keychain default.

Gotchas:
- cairn read-only for this package; std changes go through a separate cairn worktree step with user OK.
- macOS: cairn links host target only → M3 needs a macOS host build.
- Unverified vendor claims listed in doc §12; each mapped to the step that must check it.

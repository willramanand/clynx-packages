# Syn state

Current: M0 done + review fixes merged (cd8ea89c, 2026-12-08): capacity wipe, device-name reject, v1 API trimmed.
S4 + S5 in parallel builders. Package builds on cairn main (stdlib with S-P1..S-P4).
Landed: `SecretBytes`, `Error` / `ErrorKind`, name validation, `Provider.memory` store. `.native` → `unavailable`
until S4. Implementation notes + deviations: design doc §14.
Next: M1 S4 Windows Credential Manager backend (`src/backend/win32/credman.cx`, doc §6.2, §5.2, §5.5), then S5
`DirectorySource` (§5.4, §6.5).

Gate: `python tools/check.py --clynx C:/repos/cairn/build-release/clynx.exe` = 6 targets × (`check`, `check --test`)
+ `tests/reject` compile-fail fixtures + `clynx test` (11 inline tests + 4 programs).

Key paths:
- Design: `docs/architecture/syn.md` (API §3, names/sizes §5, backends §6, std primitives §10, impl notes §14)
- Roadmap: `ROADMAP.md` (M0 done, M1 Windows + directory = v0.1, M2 Linux, M3 macOS blocked, M4 later)
- Code: `src/{lib,secret,error,name,store}.cx`, `src/backend/memory.cx`; tests `tests/*.cx`, `tests/reject/*.cx`
- Dynamic-load pattern: `../veyl/src/platform/linux/text_f15.cx:224`; link libs: cairn `docs/manual/17-c-interop.md:556`

Decisions (doc §8): 2560 B portable value cap; lowercase names; `Interaction.never` default; `get` → `T?`,
`require` only on DirectorySource; no fallback; no provider interface (`Provider.memory` test double);
libsecret + Security via `std::dylib`, advapi32 linked; macOS file keychain default.

Gotchas:
- Entry module is `module lib;` (toolchain convention); callers `import syn;`.
- `test` blocks that use `@build::test` helpers must be `@build::test` too (tests/*.cx builds the package
  without test-only items).
- Enum `==` needs `impl ops::Eq` + hand-written `eq`; `for (x in arr)` yields `&T`; array literals need `T[N]`.
- Optional non-Copy out of `ok(found)`: use `if let v = &found` (bare `found` hit compiler E9000, doc §14).
- cairn read-only for this package; std changes go through a separate cairn worktree step with user OK.
- macOS: cairn links host target only → M3 needs a macOS host build.
- Unverified vendor claims listed in doc §12; each mapped to the step that must check it.

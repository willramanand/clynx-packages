# Syn state

Current: M0 done (cd8ea89c). M1 S4 Windows Credential Manager backend done (2026-12-08): `.native` on Windows =
Credential Manager; Linux / macOS `.native` → `unavailable` until M2 / M3. S5 `DirectorySource` in a parallel
builder. Implementation notes + deviations: design doc §14 (S4 block).
Open from S4: `ERROR_NO_SUCH_LOGON_SESSION` live check needs an elevated S4U task / service run (ROADMAP S4
line 2, §12).
Next: S5 `DirectorySource` (§5.4, §6.5), then S6 Windows service ACL check.

Gate: `python tools/check.py --clynx C:/repos/cairn/build-release/clynx.exe` = 6 targets × (`check`, `check --test`)
+ `tests/reject` compile-fail fixtures + `clynx test` (20 inline tests + 5 programs; `native_store` writes to the
real Credential Manager in a random `dev.clynx.syn-test.r<hex>` namespace and removes it).

Key paths:
- Design: `docs/architecture/syn.md` (API §3, names/sizes §5, backends §6, std primitives §10, impl notes §14)
- Roadmap: `ROADMAP.md` (M0 done, M1 Windows + directory = v0.1, M2 Linux, M3 macOS blocked, M4 later)
- Code: `src/{lib,secret,error,name,store}.cx`, `src/backend/memory.cx`, `src/backend/win32/credman.cx`;
  tests `tests/*.cx`, `tests/reject/*.cx`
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
- `fails` is a keyword (not a variable name); `match` arms take literals, not named consts; no `T fails E`
  locals; `StringView` arrays cannot be globals or returned from a no-arg fn (E0207 / E0204).
- Per-OS code: `@target::os("windows") { .. }` blocks inside a fn; `Store` dispatches on its `provider` field.
- cairn read-only for this package; std changes go through a separate cairn worktree step with user OK.
- macOS: cairn links host target only → M3 needs a macOS host build.
- Unverified vendor claims listed in doc §12; each mapped to the step that must check it.

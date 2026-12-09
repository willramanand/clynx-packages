# Syn roadmap

Design: `docs/architecture/syn.md` (§ refs below). Step gate: build + touched tests (< 5 min).
Security review (doc §11 checklist) at every step that touches native calls, name validation or file reads;
reviewer effort high for those steps.

## M0 — std prerequisites (cairn worktree, user-approved) + core types
- [x] SP cairn std (merged to cairn main 4b4af9f5b, 2026-12-08): S-P1 `memory::secure_zero`, S-P2 `OpenOptions.regular_only`, S-P3 `File.final_path`,
  S-P4 `File.metadata` (doc §10)
  - accept: `secure_zero` O2 disassembly keeps the stores (test fails when the loop is made non-volatile);
    `regular_only` on a FIFO returns `invalid_input` without blocking (1 s watchdog), on a dir `is_a_directory`;
    `final_path` of a file opened through a relative symlink = target's canonical path, equals `fs::canonical` form
    on Windows; `metadata` size/kind match `fs::metadata`; std tests green on windows-x64 + linux-x64
- [x] S0 (2026-12-08) Package skeleton: `clynx.toml`, `src/lib.cx`, `README.md`, CI `clynx check` for all 6 target profiles (§7)
  - accept: `clynx check --target {windows,linux,macos}-{x64,arm64}` clean; empty test passes
- [x] S1 (2026-12-08) `SecretBytes` on `memory::secure_zero` (§4.4, §4.5)
  - accept: not `Copy` (compile-fail test, E0102/E0205); `$"{s}"` prints `SecretBytes(redacted)`; `meta::fields`
    from another module sees 0 fields; `strip_final_newline` wipes removed bytes; embedded `0x00` survives
    `from_slice` → `expose`; drop / `wipe` zero the buffer (test reads it through a raw pointer before free)
- [x] S2 (2026-12-08) `Error` / `ErrorKind` + `Describe`; name validation (namespace, key, leaf) (§4.6, §5.1, §5.4)
  - accept: table-driven tests: every rejected class (empty, uppercase, `..`, `/` edges, NUL, > max len, non-ASCII)
    → `invalid_name`; accepted examples from §5.1 round-trip; fuzz 10k random names never panic
- [x] S3 (2026-12-08) `Provider.memory` store (in-process, test double) (§4.2)
  - accept: put/get/remove/replace semantics identical to §5.5 table; `remove` twice → `false` second time

## M1 — Windows + directory source (first shippable: v0.1)
- [x] S4 (2026-12-08) Windows Credential Manager backend: `CredWriteW` / `CredReadW` / `CredDeleteW`, `advapi32` (§6.2)
  - accept: round trip 0, 1, 2560 bytes; 2561 → `too_large` before any native call; value with embedded zeros
    and all 256 byte values; replace keeps newest; failed write (forced `ERROR_INVALID_PARAMETER`) leaves old
    value readable; `get` missing → `null`; `remove` missing → `ok(false)`; `CredRead` buffer wiped before `CredFree`
  - accept: run under a service with no logon session (`ERROR_NO_SUCH_LOGON_SESSION`) → `unavailable`, no hang
    — **manual, open**: needs elevation (S4U task / service); mapping unit-tested, live run pending (§14 S4)
  - [ ] follow-up: move the replace test (`credman.cx` inline, raw `CreateThread`) back to `std::thread` once the
    cairn thread E0102 bug is fixed (F3 builder has it; §14 S4)
- [x] S5 (2026-12-08) `DirectorySource` (portable, on SP): leaf grammar, `regular_only` open, `final_path` containment, bounded read (§5.4, §6.5)
  - accept (linux-x64 + windows-x64): exact bytes (embedded NUL, no trailing newline, CRLF kept); `get` missing →
    `null`, `require` → `missing`; > cap → `too_large`; FIFO / dir → `untrusted`, no hang; absolute symlink out of
    dir → `untrusted`; k8s-style `name -> ..data/name`, `..data -> ..ts` layout accepted; `..data` swap + old dir
    delete during 10k reads → every read equals old or new value, never mixed, no spurious error;
    `..data` / `.x` / `a/b` as lookup names → `invalid_name`; `strip_final_newline` on `"tok\r\n"` → `"tok"`
  - accept (windows-x64): `get("CON")` / `get("nul.txt")` / `get("token.")` → `invalid_name` at once, never block
    (no open of the console / NUL device)
- [ ] S6 Windows service ACL check: dir with inheritance off, read for `NT SERVICE\<svc>` only (§6.5)
  - accept: test service (virtual account) reads the token; another local user gets `access_denied`
- [ ] S7 Examples + headless start: `examples/launcher`, `examples/cli`, `examples/server` (§3)
  - accept: server example starts from systemd `LoadCredential=` (VM test), Docker `/run/secrets`, k8s mount
    (kind cluster), systemd unit with `--credentials-dir=%d` in `ExecStart=`, Windows service with ACL'd dir; missing required token → exit code ≠ 0 + one log line naming
    the credential, within 1 s
- [ ] S8 Sign-off v0.1 (Windows store + directory source on Windows/Linux)
  - auto: `clynx test` on windows-x64, linux-x64; `clynx check` all profiles
  - manual: Credential Manager UI shows `com.vortex.launcher/...` entry; sign-out removes it

- [ ] SP-L POSIX run of std primitives. Linux done 2026-12-08 (WSL, throwaway cruxc + 2 local compiler patches,
  see weft ROADMAP F2). macOS left (F_GETPATH, stat layout): required before M3.

## M2 — Linux Secret Service
- [ ] S9 libsecret backend via `std::dylib` (`libsecret-1.so.0`, `libglib-2.0.so.0`) (§6.4)
  - accept: library absent → `unavailable` (code names the library); no session bus → `unavailable` < 1 s;
    round trip incl. embedded zeros via `secret_value_new` / binary lookup; replace via `replace=true`
- [ ] S10 Interaction policy on Linux: `.never` never issues a call that can prompt (§6.4)
  - accept: locked default collection + `.never` → `locked` with no prompt object created (dbus-monitor log);
    no default collection + `.never` → `locked`; `.allow` + unlock prompt dismissed → `canceled`
  - accept: CI container (dbus-run-session + gnome-keyring-daemon --unlock) runs full store suite
- [ ] S11 Sign-off v0.2: launcher example on GNOME + KDE (KWallet Secret Service), CLI in headless CI container

## M3 — macOS Keychain (blocked: cairn macOS host link + run, spec §2 M7)
- [ ] S12 Security.framework backend via `std::dylib` (Security + CoreFoundation) (§6.3)
  - accept: file keychain round trip unsigned CLI; data-protection round trip signed app with
    `keychain-access-groups`; missing entitlement → `unavailable` (code -34018); duplicate add race → update
- [ ] S13 `.never` on macOS: SSH session with locked login keychain → `locked`, no dialog; ACL dialog for a
  rebuilt unsigned binary → `locked` under `.never`
- [ ] S14 Sign-off v0.3: all three workflows on all three desktop OSes

## M4 — Later (not v1)
- [ ] S15 Server identity key (`syn::identity`), needs std S-P5 `OpenOptions.mode` + S-P6 `fs::rename_noreplace` (§9, §10)
  - accept: two processes racing first start → both end with the same key; crash mid-create → next start sees
    no key or a complete key; `must_exist` + missing key → `missing`, never regenerates
- [ ] S16 Key enumeration (`Store.keys()`), if a caller needs account pickers
- [ ] S17 std S-P7 (`SecretBytes` in std, merged with sql `Secret`) → Syn re-exports it

# Clynx ecosystem roadmap (std gaps + first-party packages)

Gap scan 2026-12-08 against Go / .NET standard libraries plus ecosystem. Rule: **std** gets unopinionated building blocks
(batteries included, no forced route); **packages** get app-shaping frameworks, big protocol clients, codegen stacks.
Per-package detail lives in `packages/<name>/ROADMAP.md`. Each item needs a design doc before it is built.

Verified absent in std (grep 2026-12-08): time zones, general cancellation context, public x509, archive (tar/zip),
csv / xml / toml / yaml, websocket, big integers, templating, terminal API, metrics / tracing, smtp, jwt / oauth,
protobuf / msgpack / cbor. `Uuid` + `Decimal` exist only inside `std::sql::types`. Toolchain: local-path deps only, no
registry (`cairn/docs/manual/02-toolchain.md:214`).

## G0 — Toolchain (cairn) — biggest unlock

- [x] G0.1 Git deps, CPM-style (user 2026-12-08: "like CMake CPM — name the git package + commit / tag / revision in
      clynx.toml, it pulls + links"). **Exists today** (`cairn/docs/manual/10-modules.md:291`, `src/git_source.cpp`):
      `{ git, rev = <full 40-hex> }`, shared cache, checksum in lock, `--offline` / `--locked`, hardened fetch (no
      hooks / filters / global config), lock `subdir` rows. **Add:**
      - `tag = "v1.2.0"`, `branch = "main"`, short `rev` → manifest keeps the human ref; lock pins resolved full
        commit + checksum. `--locked` refuses if a tag now points elsewhere; `clynx update` re-resolves + warns on a
        moved tag. Branch = always re-resolved by `update` only, never by a plain build.
      - Monorepo pick: `package = "weft"` (find member by name in the repo's workspace) or `subdir = "packages/weft"`
        → `weft = { git = "https://github.com/willramanand/clynx-packages", tag = "weft-v0.1.0" }`.
      - `version = "^1.2"` with `git` → highest semver tag matching (CPM `VERSION`); conflicts across the graph →
        one resolution or a clear error naming both requirers.
      - `clynx add weft --git URL --tag T` / `--branch` / `--rev`.
      - Docs + manual §10 rewritten; tests incl. moved-tag, offline, monorepo member, private ssh.
      Registry (G0.2) reuses the same resolver later.
- [ ] G0.2 Registry service + `clynx publish` (index, checksums, yank). **Hosting decided (user 2026-12-08): Cloudflare
      — Worker (API, TypeScript) + R2 (immutable package archives, content-addressed, served via custom domain / CDN,
      Worker off the download path) + D1 (SQLite: packages, versions, checksums, owners, yanks, hashed API tokens).**
      Sparse index (Cargo-style, one file per package) generated into R2 on publish. Auth: GitHub OAuth → scoped
      tokens. Publish checks: manifest + name rules, size caps, checksum, immutable versions, rate limit. Lock stores
      checksum → registry compromise can't swap a pinned version. Reuses G0.1 resolver. Domain (user 2026-12-08): subdomain
      of `willram.dev` for now (default `pkg.willram.dev`; index + archives `static.pkg.willram.dev` or path split
      decided in design). Registry URL configurable in clynx (default registry = config value, not hardcoded) →
      later move to own domain = config change + redirect. Needs from user at build time: `wrangler login`
      (interactive); deploy = confirm first. Design doc before build.

- [ ] G0.4 Linux (+ later macOS) CI for cairn: no `.github/workflows` today → F2-class breaks go unseen. Also loosen
      the exact clang `23.1.1` pin to an accepted patch range (or a documented override); write the Linux build doc.
- [ ] G0.6 Borrowck (found weft M3 S3, 2026-12-11): `&mut` method call straight through a `&mut` field of a `&mut Self`
      ref struct fails `E0902: reference liveness could not be established`; explicit reborrow compiles. Repro:
      `ref struct Session { conn: &mut Conn; }` + `fn Session.bump(self: &mut Self): i32 { let v = self.conn.bump(); return v; }`
      → E0902; `let c = &mut *self.conn; return c.bump();` OK; field write `self.conn.n += 1` OK. Workaround in
      `packages/weft/src/ws.cx` (`WsSession`).
- [ ] G0.7 StringView `==` (user 2026-12-11: weft grew ~16 private `eq_sv` copies, 201 call sites → std gap).
      `StringView impl Eq, Order, Hash`; `==` across String / StringView. Then weft sweep deletes the copies.
- [ ] G0.8 Needless-`discard` lint: warn when `discard` wraps a non-fallible, non-linear value. Samples gate on
      `--lint --deny-warnings`.
- [ ] G0.9 Deref (user 2026-12-11: `.get()` on every `AtomicShared` / `di::Options` = redundant noise). Slot: after
      G0.7 + cairn baseline green, before G5.A. Design doc first (cairn `docs/architecture/deref.md`). Clynx
      interfaces, no super-interfaces today → two std interfaces:
      `pub interface Deref { type Target; fn deref(self: &Self): &Self.Target from self; }`
      `pub interface DerefMut { type Target; fn deref_mut(self: &mut Self): &mut Self.Target from self; }`
      (design doc decides: shared `Target` check across both, or super-interface support). Rules, no black box:
      auto-deref only on method-call receiver + field access (`self.svc.list(..)`); never argument coercion,
      never operators; own methods win + shadow lint when both sides define a name; LSP hover shows the step.
      Impls: `AtomicShared`, `Shared`, `Box`, `di::Options`, lock guards; `DerefMut` only for unique owners +
      guards. Migrate std / weft / samples, then remove `.get()` (row in `docs/std-migration.md`).
- [x] G0.10 (catch-up done 2026-12-11: cairn `6bed21aa1`, packages `951e39aa`; rule stays) Migrate-on-change (user 2026-12-11, standing rule): every change that sets a new style / API ships with a
      sweep of clynx-packages + cairn main (std, tests, examples, manual) for old-style usage; brief lists the grep,
      reviewer checks it is empty. Catch-up sweep first (next free lane): private copies of std StringView helpers
      (`eq_sv`, `eq_ascii_icase`, `trim_sv`, `to_lower_ascii`) → `eq_ignore_ascii_case` / `trim_ascii` /
      `starts_with_ignore_ascii_case`; hand-rolled percent-decode → std `percent_decode`; needless `discard` on
      non-fallible calls; unused params not `_`-prefixed. Later rows (G0.7–G0.9) carry their own sweep.
- [ ] G0.11 Borrowing boxed closures (found A0 verify 2026-12-11): no lifetime-bounded `own FnOnce` → std service
      needs `unsafe erase_borrowed_once` to hand a borrowing closure to the SCM dispatcher. Language design.
- [ ] G0.12 fmt-cx can't parse a pointer type argument (`Slot<*mut T>`) → `MainSlotPtr` aliases in service.cx.
- [ ] G0.13 Linux vendored libs (found baseline-green 2026-12-11): sqlite recipe symbol allow-list Windows-only
      (~31 POSIX refs refused) → every Linux conformance shard fails; c-ares has no Linux config. Plus: no script
      stages `vendor-stage` in a fresh build dir.
- [ ] G0.14 `Duration` ops (found A0 verify): `saturating_add`, `min` / `max`, integer divide / multiply → weft
      watchdog + service `duration_ms_u32` hand-roll today. Sweep both repos after.
- [ ] G0.15 Borrowck E0902 on temporaries (found G0.10 sweep): `temp().view() == "x"` and `xs[0].0 != "a"` (slice
      of tuples) fail; binding a local first works. Same family as G0.6. Compiler fix + tests.
- [ ] G0.16 ASCII / slice std gaps (G0.10 sweep kept private copies for these): `Slice<u8>` ASCII-icase eq,
      `contains_ignore_ascii_case`, `Slice.contains` / `ArrayList.contains`, `String.push_byte`, public
      `ascii::hex_value(u8): u8?`, u8 `is_ascii_upper` / `is_ascii_lower`; OWS trim (space / tab only, RFC 9110)
      beside `trim_ascii`. Then delete the kept copies (cairn std ~11 `hex_val` copies, weft / syn keeps).
- [ ] G0.17 Toolchain papercuts (G0.10 sweep): `slice::eq` needs explicit `<u8>` (E0100 "unknown type 'slice'");
      `.compare` needs `import std::ops`; u8 `is_ascii_*` need `import std::string::ascii` under `cruxc doc` only
      (packages compile without) → one rule; `check --lint` skips `tests/`; `check --target T --test` never
      compiles `tests/*.cx` programs → target-gated test code (e.g. posix-only fns) unchecked off-host (G0.10
      sweep shipped an E0301 there, caught by verifier) → fix = blocker-class; `discard name;` silencers hide W0924
      → warn on them; `crux fmt` leaves long lines; gate runs rewrite `clynx.lock` with LF on a CRLF checkout
      (content same) → every worktree shows dirty lockfiles → write lockfiles with stable line endings or
      `.gitattributes eol=lf`; manual discard style inconsistent.
- [ ] G0.19 Contextual closure typing (found todo_api review 2026-12-11): closure literal must annotate every
      param + return (`fn [move s](_ctx: &Context): HealthCheckResult { .. }`) even when passed straight to a
      param whose fn type / `Fn` bound fixes them. Infer params + return from the expected type at the call
      site only (Rust / C# / Kotlin / Swift norm); `let` closures with no expected type stay annotated; LSP
      inlay hints show inferred types. Design doc + manual ch18.
- [ ] G0.18 cairn std call-form `discard` sweep (863 left, mostly FFI status returns) → audit each: deliberate
      ignore stays, needless goes; all 6 targets checked.

## G1 — std: cross-cutting foundations

- [x] G1.0 Vocabulary audit (first, before any lane designs): list every concept std models more than once
      (cancel / stop tokens, raw `*_ns` integers vs `Duration`, cert / key types, uuid / decimal, byte sinks not on
      `io::Writer`, ...). Output = one canonical type per concept + migration list. Every lane design uses it.
- [x] G1.1 `std::context`: ONE cancellation + deadline type for all of std, the way `io::Reader` / `io::Writer` are
      shared. It replaces `http::ShutdownToken`, `sql::SqlCancel`, `os::windows::ServiceStopToken` (and the timeout
      knobs) everywhere; nothing keeps a private token. (Go `context`, .NET `CancellationToken`.) (Phases 1–3 landed `aa2e0e121`; sql Phase 4 waits for sql split.)
- [x] G1.2 `std::time::zone`: IANA tzdata (embedded snapshot + system db), `ZonedDateTime`, offsets, RFC 3339 / 9557
      parse + format, DST-correct arithmetic. (`c1a1f298d`)
- [x] G1.3 Lift `Uuid` (v4 / v7 generate, parse) → `std::uuid`, `Decimal` (arithmetic, rounding) → `std::math::decimal`;
      sql re-exports. Do before the sql split. (`1df480a1a`)
- [x] G1.4 `std::math::big`: `BigInt` / `BigUint` (+ rational later). Also serves rsa, sql numeric. (`53e9f5712`)
- [x] G1.5 `std::diag`: vendor-neutral metrics (counter / gauge / histogram) + tracing spans / activity, no-op default,
      listener interface (.NET `System.Diagnostics` model). Exporters = package. (`c3bec060b`)

## G2 — std: formats + data

- [x] G2.1 `std::encoding::csv` (RFC 4180 streaming reader / writer, typed rows via `meta`). (`aeb5a7aee`)
- [x] G2.2 `std::encoding::xml` (streaming pull reader, writer, escaping; no DTD fetch, entity bound = trust boundary). (`0aa9ff22b`)
- [x] G2.3 `std::encoding::toml` (the manifest format; typed decode like `json::typed`). (`5646664c9`)
- [x] G2.4 `std::encoding::{base32, pem}`; html / xml escape primitives. (`17719fe2d`)
- [x] G2.5 `std::archive::{tar, zip}` (reader / writer, zip-slip + bomb bounds, uses compress). (`836d7249b`)
- [ ] G2.6 `std::encoding::escape::escape_js_string` (found weft M3 S4): JS string-literal escape safe inside an inline
      HTML `<script>` (`\`, quotes, `<` `>` `&`, C0 + DEL, U+2028 / U+2029 -> `\uXXXX`; UTF-8 kept). weft carries
      `openapi::js_string_escape` until then; swap it for the std call + drop the local copy.
- [ ] G2.7 Data-format pass — design done: cairn `docs/architecture/data-formats.md` (10 steps phase a, §10;
      follow-ups phase b, §13). Step 2 (P1 compiler: deferred `static_assert` + generic const fn) in progress.
      (user 2026-12-11: json top-level, toml / xml / csv under `encoding` = history accident —
      json landed 11-28, `encoding` made 12-06 for byte codecs, later formats copied it). Design doc first (cairn
      `docs/architecture/data-formats.md`). Decided (user OK 2026-12-11, shared annotations included). Slot: right
      after G0.10 catch-up sweep, before warp / loom grow more format users:
      1. Layout: structured formats top-level peers → `std::json`, `std::toml`, `std::xml`, `std::csv`.
         `std::encoding` = byte / text codecs only (base64, base32, hex, pem, escape / percent).
      2. One typed-mapping vocabulary: shared `@serial::{Skip, Default, Rename, DenyUnknown}` across formats;
         format-only annotations stay per format (`@json::SkipIfNull`, `@csv::Column`, `@xml::Attribute`).
         Today `Skip` / `Default` / `DenyUnknown` exist 3× (`@json::`, `@toml::`, `@csv::`). New format (std or
         pkg: yaml, msgpack, shuttle protobuf) = read shared set via `meta` + add own. Rules: format-specific beats
         shared (`@serial::Rename("a")` + `@json::Rename("b")` → json `b`, rest `a`); each format declares the
         shared ones it supports → unsupported use = compile error, never silently ignored.
      3. Same API shape per format: `Reader` / `Writer` / DOM (`Document` or `Value`, one name) / `decode<T>` /
         `encode<T>`, one error shape (kind + line / col), one `Limits` struct for untrusted input (depth, size,
         count). Gap: xml has no typed mapping → add.
      4. Sweep both repos (~24 files import `encoding::{toml,xml,csv}`, 37 import `std::json`) + migration rows;
         no aliases left behind (no consumers frozen).

## G3 — std: net + security

- [x] G3.1 `std::crypto::x509`: parse, chain verify, CSR, self-signed generate (aws-lc). Unblocks mTLS, ACME, dev certs. (`b724568d2`)
- [x] G3.2 `std::http::websocket` (RFC 6455 client + server upgrade on `std::http::server` Exchange; RFC 8441 over h2). (`d546cf216`)
- [x] G3.3 `std::net::dns`: resolver for SRV / TXT / MX / CAA, system config, timeouts (beyond `resolve_host`). (`e8d6495a0`)
- [x] G3.4 `std::net::smtp` client (STARTTLS, AUTH) + MIME message builder. (`9c636dbd9`)
- [ ] G3.5 WebSocket graceful close after cancel (found weft M3 S3): H1 read-timeout / cancel kills socket; needs
      half-close + cancel-safe reads (G5.1). On HTTP/1.1 (TCP + TLS) a cancelled read fires
      `stream_abort_hook` (`std/net/tcp.cx`: `CancelIoEx` + `shutdown(SD_BOTH)` / `SHUT_RDWR`) → write half gone, server
      can't send Close(1001) on shutdown; peer sees EOF. H2 upgraded streams only wake waiters → fine. Fix: keep the
      write half of an upgraded stream open after a cancelled read, or std server sends Close(1001) itself. Then flip
      `STD_H1_CANCEL_KEEPS_WRITE_HALF` in `packages/weft/tests/m3_ws.cx`. Blocks weft todo_api server-push feed (pull
      until then).
- [ ] G3.6 `std::http::message::Request` exposes scheme / is-secure (found weft M3 S3): std drops `:scheme` and has no
      TLS flag, so weft's WS same-origin check can't tell `http` from `https` per request (falls back to
      "every listener TLS" → https/wss Origins only). Per-request flag → exact RFC 6454 tuple compare, mixed hosts too.

## G4 — std: terminal

- [x] G4.1 `std::term`: is_terminal, size, raw mode, ANSI / VT styles, Windows console VT enable. TUI framework = pkg. (`78f7ea2ef`)

## G5 — std: async serving (user 2026-12-11: real std fix right after weft M3, no stopgap)

- [ ] G5.0 G0.5 first: std snapshot accepts async units (build-time A/B).
- [ ] G5.A Async v2 (user 2026-12-11; language still infant → fix model before the server builds on it). Core kept
      (stackless poll state machines, drop = cancel, borrowing ops). Design doc first: cairn
      `docs/architecture/async.md` (manual ch26 cites it; missing). Items, each w/ compiler tests + manual:
      1. Structured concurrency: scoped task groups, join, select; children can't outlive parent → borrow parent
         data, no `Send` / owned-only bound.
      2. Ambient cancel: task carries `std::context::Context`, checked at every await; explicit `&Context` stays for
         sync code. Rename `task::Context` (poll cx) → kill name clash.
      3. Async cleanup: `async defer` / async drop for linear resources (TLS close_notify, sql cancel, ws close);
         Context cancel = graceful, drop = abort.
      4. Lift E0209 (frame borrow across await): op immovable after first poll, compiler-tracked, no `Pin` in API.
         Measure frequency in weft / async_sql first.
      5. Fill not-yets: async fn in interfaces, async generators (streams), recursive async (boxed), async
         closures, `async fn main`.
      6. Reactor: per-reactor timer heap (drop Windows ~63-handle cap per pending deadline); completion IO later.
      Supersedes cairn `http-design-review.md` R3 (sync handler pool + opt-in async) → record why there.
- [ ] G5.1 `std::http` server rework → ONE async-native server (user 2026-12-11: no consumers yet → replace, never two
      impls). Design doc first (cairn `docs/architecture/http-async-server.md`). Every transport (h1 plain + TLS, h2,
      h3, websocket) runs on per-core shards: one `LocalExecutor` per shard over its reactor (futures need no `Send`).
      One handler interface (async); a plain fn handler = ready future. Blocking work → `task::spawn_blocking`; the
      existing slow-runner handoff stays as safety net (shard core moves to a spare thread if a poll blocks).
      Async body read / write, `task::spawn_local`, `std::context` at every await, Exchange keeps ctx (supersedes A0
      #1). Old thread / sync transport deleted. Work-stealing MT executor only if benches show idle cores. Gate:
      quiet-window bench new vs current server (plaintext, json, ~50 ms DB-bound @ ~10k conns: threads, RSS, p99) →
      no regression on CPU-bound paths, win on IO-bound; full http test suite ported; Linux + Windows. Weft D14 ports
      onto it (weft = only user). Server = one impl (industry norm: Kestrel, hyper, Go net/http). Client = keep BOTH
      blocking `Client` + new async client (industry-expected pair: scripts / CLIs vs servers), sharing one
      sans-IO protocol core.

## H — repo housekeeping

- [ ] H1 Remove archived C3 trees (user 2026-12-11): `packages/veyl/reference/c3` (2315 files) +
      `packages/rhift/reference/c3` (216 files, 6.4 MB). History kept: tag `c3-final` (b29d893d, in master
      history; pushed to origin 2026-12-11). First move what live code still reads into the package proper:
      rhift `tools/compile-shaders.py` (Slang / DXC / SPIRV-Tools hash pins from `dependencies.json`), veyl
      `tools/bench_baselines.py` (`prototype-idle-baseline.json`), goldens / baselines any test loads. Then repoint
      docs (README, ROADMAP, STATE, AGENTS, design docs) to "tag `c3-final`", drop "never port reference/c3"
      rules. Gate: rhift + veyl check scripts + shader compile + bench_baselines run green; `git grep reference/c3`
      empty.

## P — first-party packages (this repo)

| Pkg | Scope | Status |
| --- | --- | --- |
| weft | web framework (MVC, DI, config, auth, OpenAPI) | M0 in progress |
| syn | secret storage | M1 in progress |
| warp + pg / mysql / mssql | sql framework (Typed SQL Toolkit + Micro-ORM + Migrations: Dapper+ `meta` mapping, dialect query builder, migrations, `with_tx` + `std::diag`) + drivers split from std::sql | design pass (locked 2026-12-10) |
| shuttle | gRPC + protobuf: `protoc` plugin / `meta` codegen, h2 transport | — |
| skein | templating (text + auto-escaped html), feeds weft D13 views | — |
| knot | auth tokens: JOSE / JWT, OAuth2 + OIDC client, feeds weft D11 | — |
| spool | background jobs: queues, retries, cron schedules, durable store | — |
| loom | DI + config + host (extracted from weft, weft A9; user 2026-12-11) | after weft A5 |
| cord | CLI framework (subcommands, completion, help) + TUI widgets on `std::term` (named user 2026-12-11) | — |
| tally | OpenTelemetry exporters for `std::diag` (OTLP over http / grpc) | after G1.5 |
| clients | redis, nats, kafka, amqp, s3-compatible object store (sigv4) — one pkg each | — |
| i18n | locale data (CLDR), number / date / plural formatting, message catalogs | — |
| image | png / jpeg / webp / gif codecs (lift veyl png / qoi) | — |

## Order (user 2026-12-08; reordered 2026-12-09)

1. ~~Finish weft M0 + syn M1~~ → **paused (user 2026-12-09): rest of weft + syn moves after the std sweep (step 3).**
   Done so far: weft E1, syn M0 + S4 + S5 (merged, pushed). Compiler bug fixes found along the way continue anytime.
2. **std gap sweep: all of G1–G4, max 2 parallel lanes (user 2026-12-09; was 4).** Each lane = own cairn worktree +
   branch, crew pipeline per item (design doc → builder → reviewer → verifier where net / security / file format).
   Lanes rebase on cairn main before each merge; `docs/std-index.md` regenerated, never hand-merged.
   - **Lane 1 — runtime + net / security** (everything that touches net / IO signatures, so `std::context` threading
     never races another lane): G1.1 context → G2.4 pem → G3.1 x509 → G3.2 websocket → G3.3 dns → G3.4 smtp →
     G1.5 diag → G1.4 big → G4.1 term.
   - **Lane 2 — formats + types + toolchain** (no net, disjoint files): G2.4 base32 / escapes → G1.3 uuid / decimal →
     G2.1 csv → G1.2 time zones → G2.3 toml → G0.1 versioned git deps + semver + lock (user 2026-12-08: in the sweep;
     cairn toolchain code) → G2.2 xml → G2.5 archive.
   - G1.1 lands the token type first, then threads through std net / http in the sweep (weft E2–E4 paused → no
     http conflict; weft moves the context-ready code later). std::sql threading waits for the sql split (step 4).
   - **Before lane 2 forks:** cairn F2 (Linux build) + F3 (E9000 ICE) fixed; cairn main pushed. G1.0 audit +
     G1.1 context *type* (phase 1) landed. Lane 2 formats need no context and may start once those hold.
   - **Merges serialized** (one lane at a time, rebase first, regenerate std-index). **Perf A/B serialized** in a quiet
     window, never during parallel lane builds; only quiet-window numbers count.
   - Consumers (vortex-crux, ProjectThoth, veyl, rhift) migrate via `docs/std-migration.md`; breaking changes fine
     (user 2026-12-08: language + std in infancy).
   - **G0.3 cross-package inlining (user: must not regress):** measure whether non-generic hot fns (e.g. sql
     `ColReader`) inline across package boundaries. If not → compiler change (e.g. cross-package inline summaries /
     `@inline` bodies exported in package metadata). Constraint: no language-feature break, no build-time slowdown
     (measure clean + incremental build times A/B). Must land before sql split phase B.
     Measured: dep callees >192 B not inlined (std gets 700 B) → 793 B loop helper 1.34x slower cross-unit;
     `--lto=thin` is really full LTO (3.4x clean). Plan = copy model v2, cairn `docs/architecture/xpkg-inline.md`
     (A1-A7). A1-A3 merged (dep budget parked 192); quiet-host perf window running → C1 / C3 decisions.
   - **G0.5 std snapshot covers async std (found 2026-12-08):** `serialize_std_snapshot` refuses any std unit with
     async fns → programs using `std::net::async_tcp` etc. never get the warm std snapshot (slower builds). Lift
     refusal; drop audit (`CRUX_INTERNAL_STD_SNAPSHOT_STRICT`) then guards async op env instances. Build-time A/B.
3. **Resume weft + syn on the post-sweep std:** weft M0 E2–E4 (skeleton + move, E3, E4) → rest of weft; syn S6–S8
   (v0.1) → M2+. Built against new std types from the start (context, diag, x509, toml, ...) → less to migrate.
4. sql split (warp + drivers), incl. `std::context` threading through sql. G0 toolchain separately.
   - **Then knot (user 2026-12-11):** once warp completes, build `knot` next and move weft `auth.cx` JWT / JOSE into
     it (weft depends on knot).
5. **M — consumer migration (user 2026-12-09): after the G1–G4 sweep + std reworks (vocabulary, context, sql split)
   land, bring every consumer to the new designs + standards.** One crew step per repo / package, own worktree.
   - Scope: vortex-crux, veyl, rhift, and every package in this repo (weft, syn, warp + drivers, any later pkg).
     ProjectThoth not in scope unless the user adds it.
   - Each step: apply every `docs/std-migration.md` row that touches the repo; swap module-local stand-ins for the
     canonical std type (shared vocabulary rule: context, reader / writer, duration, uuid, decimal, certificate, term,
     diag, ...); adopt new std modules where the repo hand-rolls them (csv / toml / base32 / pem / x509 / dns / term);
     deps via G0.1 git deps + lock; design-bar check (fails / try, linear + drop, `ref struct`, `meta` decode).
   - Gate per repo: its own build + test gate green on Windows + Linux; perf A/B vs pre-migration on its hot paths
     (no regression; vortex-crux frame time, veyl render / text, rhift + sql benches); user-visible repos get a live
     run (vortex-crux game boot, veyl sample app).
   - Order: packages in this repo first (closest to std), then veyl → rhift → vortex-crux (biggest, last).
   - Done = migration doc rows each marked applied per consumer; leftover gaps found → new G rows, not local
     workarounds.
6. New packages (skein, knot, shuttle, ...).

**Shared vocabulary rule (user 2026-12-08):** one common concept = one std type used everywhere (context, reader /
writer, duration, uuid, certificate, ...). No module-local stand-ins; packages (weft, syn, sql drivers) take the std
type too.

**Design bar, every item:** idiomatic Clynx (fails / try, linear + drop for resources, `ref struct` borrows,
`meta`-driven typed decode where it fits), easy default path in a few lines, cross-platform (Windows + Linux tested;
macOS designed + coded behind cfg, tested once user has a Mac), measured perf (bench vs baseline / reference impl in
design doc).

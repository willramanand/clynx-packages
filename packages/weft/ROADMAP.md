# Weft roadmap

Design: `docs/architecture/weft.md`. Steps gate on build + touched tests; network code → reviewer high.

## M0 — Extraction from std::http (pure move, no behaviour change)
- [x] E0 Baseline: cairn http test pass list + bench numbers on cairn `main` (doc §4, §8)
- [x] E1 cairn: `std::http::server` (Exchange, Server, transport from router.cx §a), `std::http::conditional`, h3 handler API; `App` runs on top; no public change (doc §3)
- [x] E2 weft skeleton + move router b–f, controller, middleware, static_files, h3 wrappers; port tests + bench; green vs E1 cairn (doc §2, §5.2)
- [x] E3 cairn: delete moved code + facade lines, split/duplicate tests, regen std-index, docs (doc §4, §5.3) (cairn `87e8a2307`)
- [x] E4 Sign-off: pass list parity (42 cairn + 27 weft + 6x2 check), `clynx check` clean

## std follow-ups (found during M0, cairn)
- [ ] F1 503-on-saturation path closes with unread request → Windows RST, client loses 503 (pre-existing; flakes
  `test_http_concurrent_shutdown_wildcard_stream` exit 22, base 2/120). Fix: shutdown(write) + bounded drain
  (≤4 KiB / ≤50 ms) off accept thread before close (server.cx ~2539).
- [ ] F2 cairn `main` doesn't build on Linux (`src/daemon.cpp:1865` waitpid, `src/codegen/pool.cpp:137` parse_count)
  → blocks Linux runs for weft + syn.
- [ ] F3 compiler ICE E9000 "unchecked resource copy reached lowering": `if let v = found` (found: non-Copy `T?` from
  `ok(found)` match) nested in `for` over arrays; plain fn gives E0205 correctly. Repro
  `C:/repos/tmp/syn-ice/names_e9000_repro.cx` (found by syn S3).

## M1 — App model
- [x] D7 eager route validation via Host
- [x] D1 Host builder + lifecycle
- [x] D2 Services / DI (startup graph check)
- [x] D3 Typed layered config

## M2 — MVC ergonomics
- [ ] D4 Filters / interceptors
- [ ] D5 Error advice
- [ ] D6 Binding v2
- [ ] D8 Content negotiation
- [ ] D9 Test kit
- [ ] Sample `samples/todo_api` (D1–D9)

## M3 — Platform
- [ ] D10 OpenAPI
- [ ] D11 Auth (std crypto check first)
- [ ] D12 Ops: health, request log, metrics

## M4 — Later
- [ ] D13 Views
- [ ] D14 Async handlers (blocked on async std http)

# ProjectThoth: library requirements (input, not spec)

Source: ProjectThoth session, 2026-12-09. On-prem CRM + work tracker. Windows x64 service, terminates TLS itself (h2 +
http/1.1, no IIS / proxy), serves a Svelte SPA. Login is Entra ID OIDC (BFF). SQL Server 2022 Standard, RCSI on.
Load: ~100 staff, 1M accounts, 3M contacts. p95 < 2 s list / search, < 1 s CRUD. Thoth implementation pauses until
these libraries land; the app is built on them from day one. Thoth invites alternative API shapes, and gaps reported
instead of worked around.

Package map (this repo): SQL → warp + mssql driver; HTTP server → std::http + weft; OIDC + JWK / JWT → knot;
secrets → syn. Landing order = ROADMAP.md "Order".

## SQL (SQL Server, TDS) → warp + mssql
1. Parameterized only, typed binds: bigint, int, bit, decimal(38,s) lossless, nvarchar incl. MAX, date, time(0),
   datetime2(3), varbinary / rowversion (8 bytes, ETag concurrency token). Typed row decode by name + position.
2. Transaction scope API: always rolls back on error / early return. Audit rows commit in the same tx. RCSI default,
   snapshot on request.
3. Two pools, separate caps + per-pool statement timeouts: OLTP, Reporting (long chunked reads).
4. Session settings fixed at connect + restored after pool reset: ANSI_NULLS, QUOTED_IDENTIFIER, ANSI_PADDING,
   ANSI_WARNINGS, ARITHABORT, CONCAT_NULL_YIELDS_NULL ON; NUMERIC_ROUNDABORT OFF (else error 1934 on filtered
   indexes). Per-statement / per-tx SET LOCK_TIMEOUT.
5. Errors carry number, state, severity. App branches on 1205, 1222, 2601 / 2627, 547, 3960. Optional retry helper
   for deadlock + lock timeout.
6. Streaming reads (no full buffering) for exports + keyset pages. Multiple result sets: nice to have.
7. Id lists up to ~1000 per call (TVP or OPENJSON; library's call).
8. TLS with cert validation; SQL login + Windows integrated auth (service account). Connection secrets from syn.
9. Per-query timing hooks (callback or tracing spans) → Server-Timing, slow-query log. Never log parameter values by
   default.
- Thoth measured: 1M-row ALTER under load convoys readers on schema locks → no runtime DDL. Standard edition lacks
  online / parallel index builds.

## HTTP server → std::http + weft
1. Direct TLS, h2 + http/1.1 via ALPN; cert from Windows cert store or PFX. Hot cert reload: nice to have.
2. Router with enumerable route metadata (method, path, req / resp types, required capability) → OpenAPI →
   TypeScript → Zod, with a drift gate. Other contract-from-types routes welcome.
3. Trust-boundary bounds: header size, body per route, JSON depth + element counts, request timeouts, slowloris,
   max connections + streams.
4. SSE: ~300 long-lived streams over h2 + h1, heartbeats, backpressure (drop / close slow client, never unbounded
   buffer), per-user connection caps, clean shutdown.
5. Conditional requests: ETag / If-Match / If-None-Match helpers, 304 / 409 / 412.
6. Cookies: `__Host-`, Secure, HttpOnly, SameSite; signed / encrypted session cookies if sessions provided. CSRF for
   same-origin SPA: header check or double-submit (library recommends).
7. SPA static files: precompressed br / gzip, immutable cache for hashed files, SPA fallback. Security headers: strict
   CSP, nosniff, frame-ancestors, HSTS, Referrer-Policy. Uploads served attachment + CSP sandbox.
8. Streaming request bodies (bounded, abortable) + streaming responses (exports).
9. Problem+json (RFC 9457) helpers. Request ids, structured access logs, no PII by default.
10. Windows service: start / stop / graceful drain; event log or file logging.

## OIDC client (Entra ID, BFF) → knot
1. Auth code + PKCE, confidential client: secret now, cert credential later. State + nonce. Discovery doc cached with
   refresh policy.
2. ID token validation: JWKS signature, iss, aud, exp / nbf / iat with clock skew, nonce, tid pinned (single tenant);
   `oid` exposed as stable user key.
3. Server-side session store (cookie holds session id; tokens never reach the browser). Sliding + absolute lifetime;
   logout incl. Entra front-channel / RP-initiated.
4. Token refresh (Graph) later, not required first.
5. Typed failure reasons (expired, wrong tenant, bad nonce, key not found) for audit. Never log raw tokens.

## JWK / JWT → knot
1. JWKS cache keyed by kid; refresh on unknown kid, rate-limited; serve cached keys when endpoint down.
2. RS256 required; ES256, PS256 nice. Reject `alg=none` + algorithm confusion; alg pinned per key, never from header.
3. JWT validation API usable outside OIDC (webhooks, service tokens).

## Secrets → syn
1. Named secrets on a Windows server (SQL password, OIDC client secret, PFX password, webhook keys). DPAPI (machine or
   service-account scope) vs Credential Manager / cert store: library recommends.
2. Admin CLI set / rotate without shell history or process args exposure.
3. Rotation without restart (re-read on change or explicit reload); old + new values during an overlap window.
4. Zeroize after use; never in Debug / Display / logs; distinct type that can't be serialized by accident.
5. Backup / restore guidance for machine rebuild (DPAPI machine keys don't move).

## Cross-cutting
- A panic in library code must not take down the service; per-request failure stays per-request.
- Bounded, deterministic memory: ~100 users, 300 SSE streams, 1M-row streamed exports.
- Test fakes: in-memory HTTP transport, SQL test-container recipe, fake IdP for OIDC.
- Docs per library: threat model + out of scope.

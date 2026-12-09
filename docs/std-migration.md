# std API migration log

Every std API change from the weft / sql split / std gap sweep work, with what replaces it. Consumers to migrate:
vortex-crux, ProjectThoth, veyl, rhift (and anything else on cairn std). Non-blocking: consumers migrate on their own
schedule.

Status: **planned** = designed, not built · **branch** = built on an unmerged branch · **main** = on cairn main
(no tag yet). Additive changes (new APIs, nothing to migrate) are not listed.

Rule for builders: any commit that removes / renames / changes a public std API adds a row here in the same change.

## 1. HTTP framework → `weft` package (weft M0, design `packages/weft/docs/architecture/weft.md` §2)

Add dep `weft = { path = ".../clynx-packages/packages/weft" }` in `clynx.toml`. Same names and signatures unless noted.

| Old | New | Status |
|---|---|---|
| `std::http::App`, `RouteTemplate`, `RouteMeta`, `Next`, `MiddlewareFn`, `PipelineStage`, `PipelineOutcome`, `ConfigError`, `ConfigErrorKind` | `weft::App`, `weft::RouteTemplate`, … (same names) | planned (E2/E3) |
| `std::http::RequestContext` | `weft::RequestContext` | planned (E2/E3) |
| `RequestContext` is a plain struct | now a `ref struct`: use as local / `&mut` param only; cannot store in a struct field, static, or boxed closure | branch (E1) |
| `std::http::controller` (annotations `@controller::Get{..}` etc., `Json`, `Created`, `NoContent`, `HttpProblem`, `IntoResponse`, `ControllerGroup`, `register*`) | `weft::controller` (annotation form unchanged, `controller` now = `weft::controller`) | planned |
| `std::http::middleware::{CorsConfig, apply_cors, SecurityHeadersConfig, apply_security_headers}` | `weft::middleware::*` | planned |
| `std::http::static_files::{StaticConfig, StaticDir, StaticAssets}` | `weft::static_files::*` | planned |
| `std::http::static_files::mime_for_path` | `std::http::types::mime_for_path` (stays in std, module moves) | planned |
| `App.serve*`, `try_serve*`, `serve_tls*`, `serve_tls_reloadable`, `serve_listener` | same methods on `weft::App` | planned |
| `std::http::h3::serve(app, …)`, `serve_with_drain`, `serve_endpoint*` taking `AtomicShared<App>` | `weft::h3::serve*` (same signatures); std h3 keeps closure-handler `serve_handler*` | branch (E1) / planned |
| `std::http::ShutdownToken` | `std::http::server::ShutdownToken` (re-exported from `std::http`); later replaced by `std::context` (§4) | branch (E1) |
| `std::http::is_valid_header_name` / `_value` were `pub(std)` | now `pub` (additive) | branch (E1) |

Low-level users with no framework: `std::http::server::Server.new(|ex: &mut Exchange| -> Response { .. })` gives the
transport (keep-alive, TLS, h2, limits, shutdown) without `App`.

## 2. SQL drivers → packages (design `docs/architecture/sql-split.md` §3.4a, §2)

Add deps as needed: `pg`, `mysql`, `mssql` (drivers), `sqlnative` (URL preset), `warp` (table helpers).

| Old | New | Status |
|---|---|---|
| `sql::Connection.connect_pg(&cfg)` / `connect_mysql` / `connect_tds` | `sql::Connection.connect(&cfg)` (config implements `sql::Connect`) | planned |
| `AsyncConnection.connect_pg/mysql/tds(&cfg)` | `sql::AsyncConnection.connect(&cfg)` | planned |
| `Pool.connect_mysql(&cfg, p)`, `Pool.connect_{pg,mysql,tds}_async(&cfg, p)` | `sql::Pool.connect(&cfg, p)` / `sql::Pool.connect_async(&cfg, p)` | planned |
| `conn.as_pg()` / `as_mysql()` / `as_tds()` | `conn.driver_mut<pg::PgConn>()` (`MySqlConn`, `TdsConn`) | planned |
| `Connection.connect(url)`, `AsyncConnection.connect(url)`, `Pool.connect(url, p)`, `Pool.connect_async(url, p)` | `Connection.connect_url(url, &sqlnative::drivers())` (+ async / pool forms) | planned |
| `std::sql::pg::X`, `std::sql::async_sql::pg` | `pg::X`, `pg::async_pg` | planned |
| `std::sql::mysql::X`, `std::sql::async_sql::mysql` | `mysql::X`, `mysql::async_mysql` | planned |
| `std::sql::tds::X`, `std::sql::async_sql::tds` (`TdsConn`, `TdsConfig` names kept) | `mssql::X`, `mssql::async_tds` | planned |
| `std::sql::table` (`select`, …) | `warp::table` / `warp::select` | planned |
| `@sql::Table`, `PrimaryKey`, `AutoIncrement`, `DenyExtraColumns`, `Connection.find`, `insert_many*` | unchanged (stay in std) | — |
| `net::tls::ClientContext.new_sql`, `connect_sql`, `new_session_sql` (were `pub(std)`) | `with_trust`, `connect_verify`, `new_session_verify` (pub) | planned |
| SQLite, ODBC, `Connection`/`Tx`/`Pool` core API | unchanged | — |

## 3. Std additions with no migration (FYI)

`memory::secure_zero`, `OpenOptions.regular_only`, `File.final_path`, `File.metadata`, `std::http::conditional`,
`std::http::server` — main / branch. New modules from the gap sweep (G1–G4) land here as they ship.

## 4. Shared-vocabulary changes (G1.0 audit in progress — rows added when the audit lands)

| Old | New | Status |
|---|---|---|
| `http::ShutdownToken`, `sql::SqlCancel`, `os::windows::ServiceStopToken` | one `std::context` type | planned (G1.1) |
| raw `*_ns` timeout ints (e.g. `sql` `set_timeout_ns`) | `time::Duration` | planned (G1.0) |
| `sql::types::Uuid` | `std::uuid::Uuid` (sql re-exports during transition) | planned (G1.3) |
| `sql::types::Decimal` | `std::math::decimal::Decimal` | planned (G1.3) |
| `sql` `Secret` | std `SecretBytes` (syn S17) | planned |

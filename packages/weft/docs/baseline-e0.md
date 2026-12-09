# E0 baseline: http tests on unmodified cairn

- cairn commit: `8de990dd9ce56514c697d93978246f854fcca3f8` (`main` HEAD, worktree `.claude/worktrees/weft-e1`, branch `weft/e1-std-server` before any edit)
- Date: 2026-12-08
- Host: Windows 11 x64, compiler `build-release/cruxc.exe` built from the worktree (Ninja Release, clang++)
- Env: `CRUX_INTERNAL_VENDOR_ROOT=C:/repos/cairn/build-release/vendor-stage` (worktree build has no vendor stage of its own)
- Runner: `python tests/test_compiler.py <cruxc> <workdir> CompilerTests.<name>` per test, `CRUX_TEST_NO_FAILFAST=1`
- Selection: every `CompilerTests` method whose body mentions `std::http`, `std/http`, `std_os/http` or `run_std_os_http_program` (33), plus 3 that build http apps indirectly: `test_std_os_windows_service_api`, `test_std_sql_prepared_cursor_pool_savepoint`, `test_std_sources_check_as_root`. 36 total.
- Also: `python -I scripts/gen_std_index.py --check` → exit 0.

Result: 35 pass, 1 fail, 0 skip.

| test | result |
|---|---|
| test_embed_dir_basic_and_static_assets | pass |
| test_http2_reset_and_shutdown_drain | pass |
| test_http2_tls_alpn_and_multiplex | pass |
| test_http3_frame_limits | pass |
| test_http3_goaway_first_unprocessed_id | pass |
| test_http3_quic_qpack_and_multiplex | pass |
| test_http3_shards | pass |
| test_http3_trailers_not_merged | pass |
| test_http3_truncated_frame_rejected | pass |
| test_http_concurrent_shutdown_wildcard_stream | pass |
| test_http_controller_auto_register | pass |
| test_http_h1_shards | pass |
| test_http_path_normalization_and_encoded_slash | pass |
| test_http_poller_readiness_and_waker | pass |
| test_http_qpack_huffman_vectors_fuzz | pass |
| test_http_slowloris_header_timeout | pass |
| test_http_stream_pending_producer | pass |
| test_http_tls_input_ready_probe | pass |
| test_http_tls_slowloris_header_timeout | pass |
| test_phase2_reachability_pruning_stats | pass |
| test_std_compress_pay_for_what_you_use_http | pass |
| test_std_http_and_controller | pass |
| test_std_http_client_h1_and_h2 | pass |
| test_std_http_controller_ergonomics | pass |
| test_std_http_cookies | pass |
| test_std_http_direct_https_hardening | pass |
| test_std_http_middleware_and_extensions | pass |
| test_std_http_percent_and_form_encode | pass |
| test_std_http_server_events_and_json_logger | pass |
| test_std_http_static_spa_and_compress | pass |
| test_std_http_streaming_multipart_and_100_continue | pass |
| test_std_os_windows_service_api | pass |
| test_std_sources_check_as_root | pass |
| test_std_sql_prepared_cursor_pool_savepoint | pass |
| test_std_validate_and_controller_groups | pass |
| test_stdlib_vendored_noop_lto_and_verify_incremental | **fail (pre-existing)** |

## Pre-existing failure

`test_stdlib_vendored_noop_lto_and_verify_incremental`: the low-limit build step fails with
`E0002 imported module 'std::string::unicode_tables' exceeds the per-file source limit of 262144 bytes`.
Not http related (string tables vs a per-file size limit). Same result with main's own
`build-release/cruxc.exe`. Recorded, not fixed.

Note: with main's compiler (stdlib root compiled in = main tree) `test_std_sources_check_as_root` also
fails (E0111, worktree std files outside the compiled-in std root). That is a setup artifact, which is
why the baseline uses a worktree-built compiler.

## Bench (benchmarks/http, crux only, smoke)

`python benchmarks/http/run.py --impls crux --protos h1,h2,h3 --endpoints plaintext,json --duration 3 --warmup 1 --repeats 1`
(1 repeat x 3 s: smoke numbers, not an A/B; noise is likely ±10%).

| proto | endpoint | req/s | p99 | server CPU us/req | peak RSS MiB |
|---|---|---|---|---|---|
| h1 | plaintext | 139.6k | 1.95 ms | 12.8 | 7.0 |
| h1 | json | 154.3k | 1.74 ms | 12.3 | 6.8 |
| h2 | plaintext | 273.2k | 2.34 ms | 11.5 | 8.4 |
| h2 | json | 290.0k | 2.28 ms | 12.1 | 8.4 |
| h3 | plaintext | 183.4k | 1.67 ms | 12.7 | 7.8 |
| h3 | json | 187.2k | 1.49 ms | 12.5 | 7.7 |

Server binary: 3094 KiB, clean build 3.58 s.

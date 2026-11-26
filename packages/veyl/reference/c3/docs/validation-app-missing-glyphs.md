# App missing-glyph delivery and focused checks

T226/V270 integrates pinned App::on_missing_glyphs from Zed GPUI
f0d896f2c18a543335eb155f729d36b624695591. Explicit checked C3 binding/captures
adapt implicit source ownership; a detached foreground task owns the exclusive
receiver. Notifications schedule delivery after producer return. No periodic
poll is scheduled; five empty App updates preserve the task poll generation
and report no work after redraw acknowledgement.

Frozen1112-input app-missing-glyphs-20261112b passes complete Windows native
checked and portable unchecked O1 suites, focused checked O1 and Fast O0 entries.
Explicit lifetime/thread guards remain enabled. All70 tooling tests pass,
including3 new fake-compiler/argument/cwd tests. All112 distinct canonical
ownership rejection fixtures pass, including both new disposable-capture guards.

Checks cover batch/history deduplication and font-reset generations; replacement
and stale unsubscribe; self-cancel/replacement while captures remain executing;
expired views; callback faults without worker loss; queue/global-mutation wake
retry; binding/observer/task/receiver admission; parent/worker closure; delivery
counter exhaustion and receiver CLOSED reclamation without idle wake loops.
B573 has real red/green proof for atomic bulk unsubscribe: prepare every fallible
hook before retiring any observer or capture. B571/B572 were fixture grammar and
established reentrant-shutdown assumptions. B570/B574 were local helper path
issues; corrected immutable-input checks pass.

T227/V271 adds an explicit tests/focused entry option. The complete default
remains O1; -Fast requires a focused entry and selects O0 in a separate output
case. Optimized live focused checks took5.5s, Fast5.1s; previous full live draft
was approximately103s by log timestamps. Frozen full portable took123.3s;
focused O1/O0 took31.3s/30.1s including manifest/kernel checks. These compare
different scopes/settings and do not establish an overall implementation-speed
or token-cost reduction percentage. Full optimized qualification stays at
milestone boundaries.

All recorded binaries retain1MiB stack reserve. Selected snapshot and current
source hashes match; binary/manifest/compiler and live-table/helper identities
are in [results](app-missing-glyphs-results.json). Compiler-rejection production
and fixtures are frozen; the canonical table/runner and tooling tests are live,
separately hashed. External OS/SDK/compiler/registry dependencies remain
environmental.

Windows set_missing_glyph_sink remains the pinned no-op. Tests inject reports;
this proves delivery plumbing, not Windows fallback-exhaustion detection.
Automatic UI Window/Frame text-cache integration, wider glyph formats and
broader native/IME/accessibility/performance qualification remain open. Fixed
planning stays61%overall/68%Windows; API inventory has84 reviewed mappings and
semantic coverage remains unset. Kit excluded from new work.

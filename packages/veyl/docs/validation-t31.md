# T31: responsive intrinsic size propagation

Executed on Windows x64, 2026-11-09.

`tools/check-portable.ps1` in checked and unchecked configurations passes the
shared checks. New regressions cover wrapped heights through nonwrapping content
columns, wrapped widths through nonwrapping rows, narrow/wide/narrow rebuilds,
twelve intervening ancestors, final committed paint/hit positions and root scroll
range. A grow/percentage case checks that allocated space does not become an
intrinsic content contribution.

`tools/check.ps1` passes generators, tooling, native ordered input, focused
safe/unchecked suites, ownership compile-fail checks and three presented GPU
frames with zero reported GPU errors. Final native binaries use checked mode.

The layout pass reconciles natural sizes after assigned-main wrapper measurement,
then recomputes geometry until intrinsic values stabilize. It reuses prepared
text runs, preserves the zero intrinsic percentage policy, and keeps all interim
geometry in staging. At most the fixed node limit of attempts runs; an unresolved
dependency returns `LAYOUT_UNSTABLE` without publishing. The nonconvergence branch
is an explicit guard, not a claim of complete CSS cyclic-sizing support or broad
performance qualification. Existing failed-layout/abort regressions also pass.

This closes T30's intervening-content-ancestor limitation for the checked cases.
Reverse flow, per-item alignment, positioning, margins/grid and wider layout
parity remain open. No new OS/IME/accessibility qualification is claimed.

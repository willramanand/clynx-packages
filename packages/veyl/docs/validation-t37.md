# T37: per-item cross alignment

Executed on Windows x64, 2026-11-09.

Portable checked/unchecked suites pass inherited and explicit cross alignment
checks for rows, columns and wrapped lines. The Windows checked/unchecked suites
run the same checks. `tools/check.ps1` also passes offline generated-file identity,
five tooling tests, native input, compile-fail ownership fixtures and three
presented GPU frames with zero reported GPU errors. Final Windows binaries use
checked compilation.

Focused geometry covers natural label height/width, start/center/end positioning,
explicit stretch under a nonstretching parent, inherited stretch, fixed sizes,
content min/max constraints, oversized cross dimensions and both wrapped axes.
Wrapped stretch uses each line's measured natural extent. A label/icon control
group retains its natural width inside a stretching column, with matching final
pointer bounds. An aborted alignment change preserves committed keyed identity,
focus, paint and hit authority.

The change does not add baseline alignment, reverse flow, margins, grid, full
flexbox/CSS sizing or custom element contracts. Native smoke renders the existing
demo; no separate live visual claim is made for every new alignment arrangement.
Broad platform, performance, IME and accessibility qualification remain deferred.

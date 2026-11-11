# GPUI core progress estimate

Baseline 1, 2026-11-10. Kit excluded.

**Overall estimate: 47%** (47/100 capability milestones).
**Windows-core estimate: 52%** (47/90 milestones).

These are planning estimates from a fixed scope-grouped checklist, not audited
exported-symbol coverage, engineering-hours completion or release readiness.
The weights are a reporting convention. Full completion still requires the
transitive API/scope closure audit and all required execution/qualification.

The future C API/bundle compiler/VM/QuickJS/backdrop-blur product work is tracked
separately and does not inflate this GPUI-port percentage.

| Capability area | Earned / planned |
|---|---|
| Entities, state and effects | 7 / 10 |
| Elements, views and invalidation | 6 / 10 |
| Layout and style | 6 / 10 |
| Input, focus, editing and IME | 6 / 10 |
| Text and typography | 3 / 10 |
| Rendering, assets and effects | 4 / 10 |
| Tasks and execution | 7 / 10 |
| Scrolling and virtualization | 4 / 5 |
| Windows native lifecycle/services | 2 / 5 |
| macOS native adapter | 0 / 5 |
| Linux native adapter | 0 / 5 |
| Accessibility | 0 / 5 |
| Inspection, closure and release | 2 / 5 |

Live multi-window/DPI/IME/clipboard, accessibility, performance/release and non-Windows execution remain unqualified; focused evidence does not imply broad qualification.

Details and evidence: [ledger](port-progress.json). Latest product scope:
[product direction](product-direction.md). Baseline changes require an explicit
version/rescore; completion must not be manufactured by dropping missing work.

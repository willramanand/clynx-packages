# Ptah

Independent of Helios and Vortex. Use SPEC.md and ROADMAP.md directly. No GSD.
Ptah (renamed from gpui-c3, user 2026-11-13) = one repo, two layers:
- Engine (`src/`, `native/`): fork of Zed GPUI at pin f0d896f2, own direction,
  using GPU features for a full native UI foundation. Upstream = reference and
  idea source, not a parity target; port only what serves the engine, adopt
  later upstream changes only on merit. GPUI core only, no component library.
- Framework (`framework/`, planned): Razor-flavored markup, expression language,
  CSS subset, host code-behind over the C ABI. Uses only the engine's public
  API, never engine internals; the engine never depends on the framework.
Engine requirements come from what the framework and proof apps need. Keep
Apache-2.0 attribution on ported code and notices. Finish the Windows engine
first, then the framework vertical slice. Defer other OS parity; retain clean
platform interfaces.
Keep raw platform/wgpu ABI private; public APIs use C3 values, slices, optionals,
typed handles and scoped macros. C3 has no implicit destructors or copy hooks:
never claim assignment retains or that moves are compiler-enforced.
Prefer explicit clone, take, release and checked weak upgrades. Keep runtime
lifetime checks enabled in optimized builds. Do not claim memory safety or OS
sandboxing from these conventions. Main-thread ownership first; no Arc claim.
Fast iteration: build/run + small ownership regression checks; broad platform,
performance, IME and accessibility qualification deferred, never reported passed.
Preserve upstream attribution when adapting source.
Run two lanes while actionable roadmap work remains (user 2026-11-13: usage
budget). Either lane may carry a build slice or research (API audit, planning,
investigation; read-only on src/). Each build slice goes builder -> reviewer ->
fixes -> verifier, one active agent per lane; at most two active sub-agents
total. Replace finished agents with fresh agents for the next independent slices.
Heavy gates (full tests/tools, optimized/-Mutation checks, pixel checks) run
through `tools/with-gate-lock.ps1 -Run '<cmd>'`; -Fast edit-loop checks do not.
Builders run docs/builder-checklist.md before reporting; briefs cite it.
Fully written-down steps go to builder-sonnet.
Token economy (user 2026-11-13):
- One brief per group of adjacent steps that share files. Cite doc headings; don't paste doc text.
- The reviewer reads the diff + checklist. The verifier checks only the fix commits + gates.
- 1e6 fuzz and -Mutation run at merge, not in fix loops.
- Merges run the gates scoped to the diff. The full suite + tests/tools run at milestones.
- Gate output = a summary line + failures.
- After each merge+push, the lead rewrites STATE.md and tells the user "clear-ready".
Give each agent narrow context and non-overlapping file ownership. Preserve
existing work; integrate and finish verification in the main thread.

Efficiency: Windows behavior first; retain cross-platform boundaries/backlog.
Port cohesive slices from pinned source when they serve the foundation;
redesign allowed with a reason and a design doc, not speculatively.
Read narrow file ranges and short logs; reuse verified findings.
Use focused fast checks while editing, full optimized frozen checks at milestones.
Batch related API reviews/documentation; keep progress reports brief.
Use established tools directly: `pwsh` (PowerShell 7),
`.local/toolchain/c3/c3c.exe`, and
`C:/Users/willr/AppData/Local/Programs/Python/Python313/python.exe`.
Avoid repeated tool discovery, global installs and full-history worker context.

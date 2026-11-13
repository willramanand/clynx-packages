# GPUI C3 experiment

Independent of Helios and Vortex. Use SPEC.md and ROADMAP.md directly. No GSD.
Scope: GPUI core only, without component-library work or reuse. Finish the
feature-complete Windows prototype first, then the native framework vertical
slice. Defer other OS parity; retain clean platform interfaces throughout.
Keep raw platform/wgpu ABI private; public APIs use C3 values, slices, optionals,
typed handles and scoped macros. C3 has no implicit destructors or copy hooks:
never claim assignment retains or that moves are compiler-enforced.
Prefer explicit clone, take, release and checked weak upgrades. Keep runtime
lifetime checks enabled in optimized builds. Do not claim memory safety or OS
sandboxing from these conventions. Main-thread ownership first; no Arc claim.
Fast iteration: build/run + small ownership regression checks; broad platform,
performance, IME and accessibility qualification deferred, never reported passed.
Preserve upstream attribution when adapting source.
Run four lanes while actionable roadmap work remains: three build lanes plus one
research lane (API audit, planning, investigation; read-only on src/). Each build
lane carries one slice through builder -> reviewer -> fixes -> verifier, one
active agent per lane; at most four active sub-agents total. Replace finished
agents with fresh agents for the next independent slices.
Give each agent narrow context and non-overlapping file ownership. Preserve
existing work; integrate and finish verification in the main thread.

Efficiency: Windows behavior first; retain cross-platform boundaries/backlog.
Port cohesive slices from pinned source; avoid speculative redesign.
Read narrow file ranges and short logs; reuse verified findings.
Use focused fast checks while editing, full optimized frozen checks at milestones.
Batch related API reviews/documentation; keep progress reports brief.
Use established tools directly: `pwsh` (PowerShell 7),
`.local/toolchain/c3/c3c.exe`, and
`C:/Users/willr/AppData/Local/Programs/Python/Python313/python.exe`.
Avoid repeated tool discovery, global installs and full-history worker context.

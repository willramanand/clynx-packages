# GPUI C3 experiment

Independent of Helios and Vortex. Use SPEC.md and ROADMAP.md directly. No GSD.
Keep raw platform/wgpu ABI private; public APIs use C3 values, slices, optionals,
typed handles and scoped macros. C3 has no implicit destructors or copy hooks:
never claim assignment retains or that moves are compiler-enforced.
Prefer explicit clone, take, release and checked weak upgrades. Keep runtime
lifetime checks enabled in optimized builds. Do not claim memory safety or OS
sandboxing from these conventions. Main-thread ownership first; no Arc claim.
Fast iteration: build/run + small ownership regression checks; broad platform,
performance, IME and accessibility qualification deferred, never reported passed.
Sub-agents allowed: up to five workers when runtime capacity permits, with the
primary agent coordinating disjoint ownership, shared contracts and integration.
Do not exceed the available runtime slots. Workers must preserve others' edits
and must not spawn additional agents. Keep available workers assigned to useful
independent ready work where possible; promptly reassign completed or blocked
lanes while the primary agent integrates and verifies. Do not create busywork
just to occupy slots. Preserve upstream attribution when adapting source.

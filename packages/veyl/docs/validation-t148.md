# T148 scoped visual-context evidence

V181 adds registration-resolved non-owning VisualOrigin and five scoped visual
operations. Target-entity update uses the target's current window. Construction,
root replacement and focus use the origin's associated window. A live Window
Context grants scoped reuse; copied origins enter fresh scopes and reject busy
windows. A closed/freed/reused associated registry cannot redirect lookup.

Final focused checked/optimized O1 runs passed from identical
`build/t148-inputs/manifest.json` (252 compiler inputs, 264 file hashes, committed
553-input baseline plus four new files). Root's 572-input frozen
`visual-glyph-borrow-20261111a` wave passed complete Windows and portable suites
in both modes. All 64 tooling tests and all 61 compiler-rejection fixtures passed.

Cases cover A-associated/B-target and closed-A/live-B routing, missing/busy/stale/
foreign/thread guards, scoped reuse versus copied-origin authority, nested route
restoration, new-model construction, fault/normal-return/capacity cleanup and
caller-candidate preservation. Root replacement stages reserved entity/View/
erasure owners before transfer, revalidates old-root authority after builder
effects and preserves independent installed/returned owners. Focus upgrades a
projected weak owner while the model read pin is live, then focuses the associated
Tree without accidentally releasing a model-owned alias. Registration free/reuse,
focus trap/capacity and final-model-pin cases execute.

B409/B410 record mechanical declaration/import and shared-lease fixture fixes;
the only first runtime failure was the fixture's per-object lease assumption.
No core/Tree edits or native windows/input/GPU execution were needed by this lane.
Common durable-origin creation fallback and queued creation effects remain
separate. Fixed progress remains 52% overall / 58% Windows; API coverage unset.

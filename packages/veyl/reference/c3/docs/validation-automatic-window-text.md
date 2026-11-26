# Automatic text-cache integration validation

T228-T232 implement V272-V276. Complete Windows checked and portable unchecked
O1 suites pass `automatic-window-text-20261112c` (1,123 selected project inputs).
Runtime lifetime/thread guards remain enabled in both modes.
All 112 canonical ownership-rejection fixtures pass their intended diagnostics.
The live rejection table/helper hashes remain unchanged; selected production and
fixture inputs come from the frozen wave. All frozen/current input hashes match.
Binary, manifest and separately hashed tool identities are in
[recorded results](automatic-window-text-results.json).

Focused checked O0 Windows execution passes actual retained paragraph masks and
physical row/clamp geometry, fractional density/alignment, empty rows, rich
decoration and color layers, pixel-cache usage admission and retained identity.
Per-glyph emoji classification is compared with an independent DirectWrite
singleton oracle and authored mixed monochrome/color glyphs within one run.
Clone, forced/original views and stored splits preserve classification.

Frame tests exercise real built-in shaping/paint, lazy binding, separate Tree
services, repeated nested cache replay, exact owner/use/scene rollback, font reset
and retry. Low-level checks cover two cache generations, wrapped owners, checked
transaction identity/nesting/capacity, epoch/generation exhaustion, attachment
ownership, parent close and App unbind. Empty services still pin the parent.

Final listener/list-owner disposal observes the published visual/semantic frame
and completed text rotation. Rebuild/close remains busy, including variable-only
Trees. Precommit font reset rejects and restores the old scene/cache; a reset
during retirement refreshes the next frame. Masks already copied into the scene
remain independently valid; no prior pixel corruption was demonstrated.

B582 has failing-before/passing-after evidence: omitted FontRuns incorrectly
rejected nonempty uniform-font paragraphs and all-empty LF paragraphs. The helper
now preserves the uniform base-font path, with explicit-run coverage still
validated. B578/B581 record the retirement boundary and variable-only busy guard.
B575/B577/B579 were fixture mistakes. The first snapshot rejected concurrent
edits; the second found B582 and is superseded by the corrected final wave.

All 71 tooling tests pass. The live native build-path test uses a fake compiler
to check relative explicit C3 inputs, absolute link/output paths, unchanged
optimized checked policy and caller-location restoration on success/failure.
The ordinary checked Windows application also compiles successfully with the
real compiler through `tools/build.ps1`; no executable is launched. Native and
portable runtime binaries and the ordinary application retain the default 1 MiB
stack reserve.
API inventory remains 96 pinned sources, 5,177 lexical items and 84 reviewed
mappings; semantic global coverage is unset.

Only selected project inputs are frozen. Validation scripts, compiler, OS/SDK,
registry caches and drivers remain environmental or separately hashed. Headless
Tree/native-font checks do not qualify visible multi-window/DPI/IME, accessibility,
performance or non-Windows adapters. Wider glyph formats and retained wrapped
paint-width/independent GPU coverage remain open. Kit is excluded from port scope.
Planning remains 61% overall / 68% Windows; no additional full checklist item is
earned by this batch.

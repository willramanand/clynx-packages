# Implementation and API parity workflow

This run applies the six acceleration changes authorized on 2026-11-11. GPUI Kit
remains excluded and the existing explicit C3 ownership/private ABI rules apply.
No GSD workflow is introduced.

The later user steering makes a broad runnable Windows prototype the next
delivery. Reuse working engines, parallelize major app/platform/service batches
and verify them together. Keep detailed method-by-method audit and polish off
that delivery's critical path. Full GPUI implementation/API parity remains the
final objective; prototype breadth is reported separately from the fixed score.

1. **Method-level inventory.** Pin source bytes and Git identities, inventory
   declarations/methods/reexports, and map reviewed behavior to C3 implementation
   and evidence. Keep unreviewed, conditional, macro and external reachability
   visible. Lexical item counts are not API-completion percentages.
2. **Independent workers.** The user reinstated delegation and updated AGENTS.md
   to allow up to five workers when runtime capacity permits. The current session
   supports three workers alongside the primary agent. Assign disjoint files and
   shared integration contracts; workers preserve other edits and never spawn
   additional agents. Independent checks run against frozen inputs.
3. **Frozen contracts.** Record public values, ownership, scope validation, errors,
   bounds and acceptance tests in SPEC before implementation. Update shared
   interfaces before dependent code changes.
4. **Batched verification.** Run focused checks, then integrate ready changes and
   freeze a verification wave for checked/optimized runtime
   and portable checks. Rendering changes receive appropriate offscreen pixel
   checks. Failures receive cause analysis and regression coverage. Next-lane edits
   cannot change a frozen wave's project code inputs.
5. **Generate repetition.** Use pinned SDK generators and small declarative facade
   manifests with deterministic no-write checks. Keep lifetime, callbacks,
   cancellation, native-error handling and scope validation handwritten.
6. **Close behavior contracts.** Assign a coherent missing capability and test its
   observable behavior. Aliases, renamed APIs and implementation counts do not earn
   a full milestone. Retain original/native reference cases and source attribution.

The primary agent owns shared contracts, runner/config integration, final checks,
reviewed evidence, commits and pushes. Workers preserve other edits and report
changed files, executed checks and remaining limitations. Only verified milestone
scope is committed as complete. Fixed planning percentages stay in
[the progress tracker](port-progress.md); audited API coverage remains unset until
the full semantic/reexport scope is resolved.

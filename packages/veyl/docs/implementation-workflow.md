# Implementation and API parity workflow

This run applies the six acceleration changes authorized on 2026-11-11. GPUI Kit
remains excluded and the existing explicit C3 ownership/private ABI rules apply.
No GSD workflow is introduced.

1. **Method-level inventory.** Pin source bytes and Git identities, inventory
   declarations/methods/reexports, and map reviewed behavior to C3 implementation
   and evidence. Keep unreviewed, conditional, macro and external reachability
   visible. Lexical item counts are not API-completion percentages.
2. **Independent lanes.** The orchestrator assigns disjoint files and integration
   points. Ready workers rotate into another feature area; they do not create
   further agents. The user's ceiling is five subagents; the current runtime
   permits three alongside the orchestrator.
3. **Frozen contracts.** Record public values, ownership, scope validation, errors,
   bounds and acceptance tests in SPEC before parallel implementation. Interface
   changes are coordinated before dependent code changes.
4. **Batched verification.** Workers run focused checks. The orchestrator integrates
   ready changes and freezes a verification wave for full checked/optimized runtime
   and portable checks. Rendering changes receive appropriate offscreen pixel
   checks. Failures receive cause analysis and regression coverage. Next-lane edits
   cannot change a frozen wave's project code inputs.
5. **Generate repetition.** Use pinned SDK generators and small declarative facade
   manifests with deterministic no-write checks. Keep lifetime, callbacks,
   cancellation, native-error handling and scope validation handwritten.
6. **Close behavior contracts.** Assign a coherent missing capability and test its
   observable behavior. Aliases, renamed APIs and implementation counts do not earn
   a full milestone. Retain original/native reference cases and source attribution.

The orchestrator owns shared contracts, runner/config integration, final checks,
reviewed evidence, commits and pushes. Workers preserve other edits and report
changed files, executed checks and remaining limitations. Only verified milestone
scope is committed as complete. Fixed planning percentages stay in
[the progress tracker](port-progress.md); audited API coverage remains unset until
the full semantic/reexport scope is resolved.

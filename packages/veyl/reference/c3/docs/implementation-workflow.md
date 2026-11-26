# Implementation and API parity workflow

This run applies the six acceleration changes authorized on 2026-11-11. GPUI Kit
remains excluded and the existing explicit C3 ownership/private ABI rules apply.
No GSD workflow is introduced.

The later user steering makes a broad runnable Windows prototype the next
delivery. Reuse working engines and complete coherent app/platform/service
batches sequentially, then verify the resulting changes together. Keep detailed method-by-method audit and polish off
that delivery's critical path. Full GPUI implementation/API parity remains the
final objective; prototype breadth is reported separately from the fixed score.

1. **Method-level inventory.** Pin source bytes and Git identities, inventory
   declarations/methods/reexports, and map reviewed behavior to C3 implementation
   and evidence. Keep unreviewed, conditional, macro and external reachability
   visible. Lexical item counts are not API-completion percentages.
2. **Single-agent implementation.** The user restored the no-subagents rule on
   2026-11-12 to reduce usage. One agent implements and integrates work sequentially.
   Preserve unfinished drafts; do not start or resume delegated agents. Prefer
   focused verification and reuse completed evidence when source and scope match.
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

The agent owns contracts, implementation, runner/config integration, checks,
reviewed evidence, commits and pushes. Preserve existing edits and distinguish
executed checks from remaining limitations. Only verified milestone
scope is committed as complete. Fixed planning percentages stay in
[the progress tracker](port-progress.md); audited API coverage remains unset until
the full semantic/reexport scope is resolved.

# Uniform-list and decoration cache replay

T212/T214 are implemented. The1042-input uniform-decoration-cache-20261112a snapshot passes the complete native Windows checked and portable unchecked O1 runtime entries. Each feature separately passes four focused native/portable compiler-check modes; T212 also passes all four complete1040-input runtime modes. Existing rich native overflow/depth16 tests execute on the default1MiB stack. Runtime lifetime checks remain enabled. No broad desktop/performance qualification was performed.

Fixed and representative-measured uniform lists reuse real layout/pixels while readmitting current rows and tracker bindings. Scroll revision, requests, committed offsets/bounds and dependency changes prevent stale reuse. Row builders remain lexical miss-only work; cache snapshots retain no expired callback borrows.

Decoration builders run scoped candidate/scroll/subtree preparation inside the validated cached composition. Ordinary Frame.layout/prepaint phase rules remain intact. Snapshot-local group/owner indexes remap after current admission. Tests cover changed physical indexes/current listeners/focus/cursor/semantics, reveal offset, flipped/horizontal/empty/measured ranges, nested/deferred pieces, source/capacity/Scene failures and staging cleanup. Scoped reservations preserve unresolved sibling identities while allowing full64-node ordinary-frame replacement; absent siblings retire normally.

Fixed progress remains60%overall/67%Windows, Kit excluded. Variable-list retention and external cache-wrapper gates remain open. Keyboard-consumption and internal-drag drafts are preserved separately; they were not included in this commit or claimed complete. AGENTS.md and workflow now prohibit subagents.

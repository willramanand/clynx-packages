# T14 editing-model validation

Windows host, 2026-11-09. No UI interaction is needed for these model checks.

Portable checks exercise copied UTF8 storage, byte-boundary selection rejection,
directional selection extension, complete scalar deletion, alias-safe insertion,
independent value copies, transactional malformed/capacity/revision errors,
no-op revision behavior, bounded undo/redo, selection restoration, monotonic undo
revisions, redo-branch replacement, divergence rejection and forged-count guards.

Single-line admission is shared by labels and editing buffers. Regressions reject
ASCII controls, Unicode NEL and LS/PS, malformed/overlong encodings, surrogates and
out-of-range scalars. The portable core/UI build has no native backend linkage.

`tools/check.ps1 -Headless` passed with safe/unchecked runtime checks, all three
compile-fail fixtures, five tooling/architecture checks and generated-source/ABI
verification. Portable checks passed with compiler checks enabled and disabled.
The final application/check executables were rebuilt with compiler checks enabled.
Native
text entry, widget caret/selection rendering, clipboard, grapheme/bidi editing,
IME, visual review and broad qualification remain unimplemented or unverified.

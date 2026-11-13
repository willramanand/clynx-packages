# Checked associated visual contexts

`ui::visual_context{Type}` supplies `window_handle`, `@update_window_entity`,
`@new_window_entity`, `@replace_root_view` and `focus`. Origins can be a live
`windows::Context` or a copied non-owning `windows::VisualOrigin`.

Create a VisualOrigin with `windows::visual_origin(app, handle)` or a live
Context's `visual_origin()`. It stores App identity, a registration slot and
WindowId. Window lookup resolves a live App registration before reading registry
storage and checks registry/window generations. Closing, freeing or reusing the
old registry cannot redirect it. `app()` validates App independently, so a closed
associated window does not invalidate unrelated App work. App storage must still
outlive origin use; these checks are not a memory-safety claim.

| Operation | Selected window |
|---|---|
| `window_handle` | Origin's associated window |
| `@update_window_entity` | Target entity's current route |
| `@new_window_entity` | Origin's associated window |
| `@replace_root_view` | Origin's associated window |
| `focus` | Origin's associated window |

Target update supports non-root entities and never falls back to the associated
window; an absent/closed/busy route faults with NO_CURRENT_WINDOW. Associated
operations reuse only a supplied checked Context's existing authority. A copied
VisualOrigin enters a fresh scope and rejects a busy window. Nested construction
temporarily selects the associated creation route, restoring the previous route
on every exit.

Construction takes an explicit Store and candidate pointer. Its private
reservation cancels on an unpublished fault or ordinary early return, preserving
the caller's candidate and intentional callback edits. Replacement stages its
additional entity/View/erasure ownership before publication, checks old-root
authority after the builder and installs without further admission. Returned and
installed entity leases are independent; other callback effects follow existing
engine semantics.

Focus models expose `focus_handle_weak()`. Projection runs under the checked model
read scope and upgrades that weak handle before the model pin is released. The
temporary owner focuses the associated Tree and is released afterward. The helper
does not release an alias returned from model-owned state. Existing trap,
provenance, thread and frame guards remain authoritative.

See [executed evidence](validation-history.md#validation-t148). Durable-origin common AppContext
creation fallback, queued creation effects, native OS focus and accessibility
remain separate work.

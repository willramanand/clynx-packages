# Common checked application contexts

`gpui::app_context{Type}` routes construction, entity and global operations through
an App pointer or an existing checked origin exposing `app()`. Origins can include
entity/global/construction/window scopes. Every operation evaluates its origin
once and checks it again before touching the target store/entity or caller source.
No durable erased context or implicit owner is created.

The facade supplies `new`, `adopt`, `reserve_entity`, `insert_entity`,
`insert_adopt`, `@new`, `@read_entity`, `@update_entity`, `@read_global` and
`@update_global`. Existing checked storage, read-only/borrow rules, explicit
resource adoption, notifications and render dependency capture remain authoritative.
Foreign stores/entities reject before mutation. Copy routes reject disposable
state at compile time; use explicit adoption for owned state.

`@new` combines a private reservation, self-aware construction callback and
publication. On failure or normal early return before publication, it cancels its
remaining private reservation. The unpublished candidate remains with the caller,
including deliberate callback edits. Other callback side effects follow the
existing engine rules. Successful publication consumes the reservation and clears
the explicitly adopted source as usual.

Only three straightforward forwarding macros are generated from
`config/app-context-facade.json`. Origin validation, adoption, callback scopes and
cancellation stay handwritten. `tools/generate-context-facade.py --check` verifies
the generated section without writing.

See [T137 evidence](validation-t137.md). Wider window/background/context APIs keep
CORE-08 partial. These conventions provide runtime checks and explicit cleanup;
they do not establish memory safety or compiler-enforced moves.

# Common checked application contexts

`gpui::app_context{Type}` routes construction, entity and global operations through
an App pointer or an existing checked origin exposing `app()`. Origins can include
entity/global/construction/window scopes. Every operation evaluates its origin
once and checks it again before touching the target store/entity or caller source.
No durable erased context or implicit owner is created.

The facade supplies `new`, `adopt`, `reserve_entity`, `insert_entity`,
`insert_adopt`, `@new`, `@insert_entity`, `@read_entity`, `@update_entity`, `@read_global` and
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

The UI-side extension also supplies `@update_window` with an erased
`ui::windows::AnyWindowHandle` target and a checked `ui::windows::Context` body,
and `@read_window` with a typed `ui::window::WindowHandle{Type}` target and a
checked entity read context. Both accept the same checked origins. Each origin
and target expression is evaluated once; origin validation precedes target scope
entry and the body. A typed read checks the current root type. Cross-window
nesting is allowed; same-window reentry follows the existing busy guard. Normal
returns and faults close temporary scopes/pins through existing cleanup.

`@with_window(origin, entity_id; window)` uses a separate direct
[current-window association](current-window.md). It returns false for an absent,
closed or busy target and propagates callback faults. It does not infer the
association by searching window dependency lists.

`@insert_entity` supplies the same construction view for a caller-owned
reservation and candidate. Success consumes both. A fault or normal early return
preserves the reservation and candidate, including explicit callback edits, for
the caller to retry or cancel. It does not cancel external reservations.

`gpui::app_context_background{InputType,ResultType}` supplies `spawn`, `adopt`,
`spawn_future` and `adopt_future`, with typed tasks and background priorities.
These use the actual background executor. The origin is checked before input
transfer on the App thread; it is not implicitly captured by the worker. Copy
routes reject disposable inputs; adoption remains explicit.

High-level new/adopt/builders now queue [creation observations](creation-observers.md).
Raw Store creation and reserved insertion keep their storage-only semantics.

`ui::window_app_context{Type}` supplies construction operations for a copied
`VisualOrigin`. Each operation attempts fresh associated-window entry. A closed,
stale or busy associated window falls back to App-only construction and preserves
any ambient window route. Invalid App/thread/source origins still fail. Constructor
body and publication faults propagate after one attempt; they never trigger a
second callback. Reservation alone uses the App and does not enter a window.

See [T137](validation-history.md#validation-t137), [T151](validation-history.md#validation-t151) and
[T154](validation-history.md#validation-t154) evidence. These close the scoped common facade (CORE-08); wider application lifecycle and window subscriptions remain separate milestones.
These conventions provide runtime checks and explicit cleanup;
they do not establish memory safety or compiler-enforced moves.

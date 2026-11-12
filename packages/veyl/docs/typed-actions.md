# Typed action values and catalog

T254 adds an App-owned, main-thread foundation for immutable typed action
payloads and dynamic action metadata. Existing Window, Element, Keymap and
App-global dispatch still carry numeric C3 Action IDs. This foundation does not
deliver typed payloads through those handlers.

Declare a concrete payload with `gpui::typed_action::declare{Type}` and an
`ActionDescriptor`. Supply semantic `Type.equals`; a disposable payload must also
supply an explicit `Type.clone`. Use `create` for plain values, `adopt` to transfer
an owned value after successful admission, or `clone_owned` to admit an explicit
copy. Failed adoption leaves the caller's value intact. One-byte marker types
use `gpui::unit_action::declare{Type}`, which supplies unit equality, cloning and
an empty-object JSON builder.
The unit adapter rejects explicit `null`; Rust macro expansion equivalence has
not been established. General builders choose their own null/default policy.

`ActionOwner.clone()` performs the concrete payload's semantic clone into a new
action value. `take()` clears the source; `release()` explicitly releases an
owner. Assignment retains nothing, and C3 does not enforce moves. A checked
`WeakAction.upgrade()` pins the original value rather than cloning its payload.
Keep the App at a stable address and its storage alive through every checked
use, including stale aliases. App/catalog close rejects live action or metadata
owners; thread, identity, generation and scope checks remain enabled in optimized
builds. These conventions do not establish memory safety or OS sandboxing.

Use `gpui::@with_action(owner; ActionView view)` for a scoped view, then
`typed_action::downcast{Type}(view)`. Plain payloads expose a copied `read()`;
disposable payloads expose `clone_owned()`. No mutable payload pointer is public.
Escaped views fail checked access after the scope ends. Concrete payload clone,
equality and disposal implementations remain responsible for their own semantics.

`ActionDescriptor` supplies a canonical name, optional namespace, deprecated
aliases, documentation, deprecation message and explicit JSON schema text.
Declaration copies those strings and checks duplicate types/names/aliases,
capacity and schema syntax before publication. `no_register` permits direct
typed construction while excluding name/type catalog lookup; `no_json` rejects
dynamic JSON construction and omits the schema.

`App.build_action(name, params)` distinguishes `SUCCESS`, `NOT_FOUND` and
`BUILD_ERROR`; a build error retains its cause and requested name. Absent
parameters become `{}`, while explicit `null` stays null. Builders receive a
checked `ActionJson` view and explicitly validate required/optional fields and
value types. Parsing uses strict JSON. Schema text is checked as an object or
boolean at declaration; it is metadata, not a runtime schema validator. This is
an explicit builder/schema adaptation, not serde or generated reflection.
JSON numbers use the local parser's signed 64-bit integer/double limits; full
`serde_json` number-range equivalence is not claimed.
`ActionBuildResult.take_action()` transfers a successful value; dispose the result
to release its remaining owner and requested-name allocation.

`App.all_action_names()` returns an explicit `ActionCatalogSnapshot` with alias
and canonical rows, concrete type, schema and documentation metadata. Row strings
borrow immutable catalog storage: keep a snapshot lease alive while using them.
Snapshot `clone`, `take` and `release` are explicit. `App.action_schema_by_name()`
distinguishes unknown names, known actions without a schema and known schemas;
release the returned schema handle too.

The lazy catalog is bounded to 64 types, 192 names, 128 payload records and 512
payload leases, eight catalog snapshots and 32 snapshot leases. Action-view and
JSON-builder scopes each have 64 slots. Capacity faults are reported; there is
no unbounded fallback. These counts do not bound allocations inside user payloads
or descriptor strings.

Regression coverage is in `tests/unit/action_values.c3` and
`tests/unit/action_registry.c3`, with focused entry
`tests/focused/action_payloads.c3` and compile-failure guards for disposable
payload copying/reading and missing clones. Cases cover semantic clone isolation,
failed-admission cleanup, stale/foreign-thread access, scoped downcasts/JSON,
strict field/default/null handling, aliases, metadata lifetimes and transactional
declaration. Full frozen optimized Windows checked and portable unchecked suites,
three intended compile rejections and all 73 tooling checks pass; see
[combined validation](validation-group-actions.md).

Source: Zed GPUI `action.rs` and selected App catalog helpers at
`f0d896f2c18a543335eb155f729d36b624695591` (Apache-2.0). Explicit startup
declarations replace Rust inventory; checked C3 owners/scopes replace implicit
trait-object and borrow lifetimes. This is a selected foundation, not complete
Action, derive-macro, registry or dispatch parity.

# Committed element accessibility

This adapts selected GPUI Div/Drawable/Window contracts from Zed revision
`f0d896f2c18a543335eb155f729d36b624695591`, Apache-2.0: `elements/div.rs`
1350–1555/2007/3635, `element.rs` prepaint/synthetic children, and `window.rs`
7328–7388. AccessKit role/property identities and attribution remain in the
existing portable `accessibility` facade. This is not live AT qualification.

`Element` contains a 64-byte borrowed `SemanticRef`, not the rich optional
property tables. `role`, `aria_label`, `accessibility_id`,
`aria_active_descendant`, and `accessible_button/text/editor` stay fluent.
Other properties use an explicit caller-provided `ui::accessibility::Semantics`
spec with `text`, `number`, `index`, `flag`, `relate`, and copied optional state
fields. Attach it using `.semantics(&spec)`. `.a11y_handlers(handlers[..])`
borrows a bounded slice. Keep the spec, strings, slice and actual handler owners
alive through frame/dynamic-description admission. These plain descriptions have
no implicit allocation owner; assignment does not retain resources.
Inline common overrides take precedence over the borrowed base spec. Handler
slices replace its handler list; explicit builtin bits are additive. On this
Windows64 build Element grows by64 bytes (2776→2840), while the2128-byte rich
spec is materialized only on the nonempty admission path, outside ordinary
fluent call frames.

Admission deep-copies UTF8/property data and explicitly clones each handler.
Owned dynamic descriptions do the same before delayed attachment. Only an
enabled semantic Tree allocates the two heap staging banks. Inactive frames
track keyed metadata without building an initial Snapshot. Rich tables and
large reader snapshots stay off ordinary Element fluent-call frames.

Use `Tree.enable_accessibility(title)` then `request_accessibility(true)` for
portable callers. Retained Window handles expose the same checked operations.
`copy_accessibility_snapshot(Snapshot*)` copies into caller-provided storage;
allocate large snapshots explicitly. Copied snapshots remain readable after
Tree/Store close; their borrowed strings still require that copied snapshot's
storage. This supplies no cross-thread or memory-safety guarantee.

Properties and callback owners stage with the visual frame. Semantic validation,
capacity and generation checks finish before scene commit; a private prepared
Store frame seals further mutations. Successful scene commit publishes both
outputs under the same Tree guard, then retires old resources. Failed frames
preserve the old scene and snapshot. Activation after frame begin waits for a
fresh full frame; deactivation discards that frame's semantic update. Stable
checked ElementId generations map to monotonic NodeIds; reintroduced nodes
cannot alias removed controls. Requests also require the current committed
revision/epoch. This strict revision policy is the existing C3 adaptation.

Only explicit non-GenericContainer roles produce nodes. Omitted containers
flatten ancestry. There is no implicit Button inference from ordinary `on_click`.
The accessible helpers make explicit role choices; Label uses VALUE as pinned
Text does. Bounds are the full committed logical element rectangle plus its
existing facade's device product, including offscreen/zero-opacity elements;
they are not clipped pointer hitboxes. Real/reported focus and active-descendant
rules use committed checked focus ancestry. The semantic snapshot and focus
observers use registered candidate
focus from the painted frame, including retained offscreen entries. Trap repair
after painting changes public pending focus and invalidates the next frame; it
does not rewrite the current immutable semantic focus. Disabled/stale candidate
ids are filtered out before publication. Relations use explicit copied full
key paths. Invalid/unresolved relations and bounded data overflow reject the
whole candidate. Cached listener/semantic descendants replay pixel/layout work
while rebuilding current listener, focus, and semantic metadata from owned
descriptions on hits. Ordinary anchored descendants and copied internally authored named contexts
also replay with fresh current metadata. Deferred descendants replay distinct
paint pieces through fresh current queues and metadata banks. Settled fixed and
representative-measured uniform descendants reuse row layout/paint while rebuilding
current tracker and input metadata. Their uniform decorations retain owned output
with remapped local links and fresh semantic/listener/cursor banks, skipping lexical
compute builders on hits. Variable lists and external anchored/deferred/root-context
cases retain explicit fallback.

Create `ui::accessibility::Registry` on the owning App thread.
`capture::adopt{Model,Payload}` adopts payload state and a checked weak target;
`bind` accepts non-disposable values and `bind_clone` explicitly clones owned
state. Handler supports `clone/take/release/downgrade/upgrade`. Caller registry
and target Store/App headers outlive their checked owner/weak metadata. There
are 64 resources and 256 simultaneous owner leases per registry, counting frame,
dynamic-description, Store and invocation pins; at most eight handlers and four
relations per element. No implicit destructor, compiler-enforced move, Arc/Send,
or memory-safety claim is made.

Custom matching actions take precedence over builtins, including when a weak
target has expired. They run in checked model updates with expiring Control and
capture scopes. Callback faults unwind those scopes; effects already performed
on models remain effects. Rebuild/close/removal/reentry checks run before live
userdata can be retired. Custom/editor actions are advertised only through bound
handlers. Existing Click/Focus support derives from actual checked controls;
`aria_builtin` can explicitly enable the three real Window fallbacks.

`ui::accessibility::window<Model>::dispatch(typed_window, request, input_handler)`
routes unmatched Click through ordinary primary down/up dispatch, generic
listeners, and the same caller model/default handler. T189's explicit editor
default tokens remain required; no duplicate listener invocation or fabricated
Action is returned. Focus/Blur use checked focus operations. Known unsupported
actions are ignored; stale identities/closed parents reject with checked faults.

Inside a bound editor callback, `Control.edit(controller, buffer)` handles
SetValue, ReplaceSelectedText and SetTextSelection using real bounded History and
Buffer operations. An explicit role-bearing editor projects one synthetic TextRun
after its children, grapheme byte lengths and real selection. Character positions
map through copied committed offsets. SetValue undo preserves the original
selection. Buffer/history changes stage before visible writes; stale text,
read-only/disabled fields, malformed data and aliasing controller storage reject.
The helper supports the existing single-line editor. Applications supply custom
policy for active composition previews or richer cross-run editor operations.

`Host.enable_semantics(window,title)` opts into the existing AT-first native
provider. Generation/demand serial changes request one fresh frame; copied full
snapshots publish after reflow. Repeated polling does not reactivate the Store.
Publication errors preserve held raw batches/tickets for retry without repolling.
Successful native title changes update the next committed root label; portable
callers use `set_accessibility_title`. Native provider publication is a subsequent
fallible boundary: local scene and semantic snapshot stay coherent while a failed
native publication remains pending. Drain returns copied requests for checked
main-thread delivery; no native thread retains/calls a C3 model/Store/App.
Windows active means adapter initialized, not a detected AT attachment/detachment.
Successful `Host.clear_accessibility` immediately retires the automatic Tree
dispatcher and disables its demand before another poll/render; already copied
requests cannot invoke those handlers. Busy/native-clear failures preserve the
prior state. Explicit re-enable installs a fresh provider generation. This does
not revoke or close independently owned portable Store instances or copied
reader snapshots.
No new pump, native ABI, process setting, or OS input injection is introduced.

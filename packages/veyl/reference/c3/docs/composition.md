# Components and typed views

T90 adds eager, uncached subtree construction through two typed C3 APIs. This
adapts the consumed/stateless and entity-backed distinction in pinned GPUI
`RenderOnce`, `Render` and `View`; it is not a complete ViewElement/window facade.

## Stateless components

`ui::component::adopt{Type}` takes a frame, parent, root description, source
pointer and render function. The callback signature is:

```c3
fn void? render(Type* value, el::ComposeContext context);
```

Root admission precedes source transfer. If admission fails, the caller still
owns its source and the callback does not run. After successful admission,
`adopt` clears the source and invokes the callback once. The consumed payload's
explicit `dispose`, when defined, runs after the callback scope closes, on success
or fault. It is disposed before layout; children must copy or explicitly adopt
anything they need later. Plain types without `dispose` may use generic `add`,
which preserves the caller's value copy. Disposable generic copies are rejected.

```c3
alias component=module ui::component;
fn void? render_panel(Panel* value, el::ComposeContext context)
{
    (void)context.add(el::box((el::Key)7,24)
        .label(value.title,1,ui::rgb(0xffffff)))!;
}

el::Node panel=component::adopt{Panel}(
    frame, parent, el::box((el::Key)2,0).height(el::content()).column(4,2),
    &description, &render_panel)!;
```

The supplied description is the subtree root. `context.root()` returns its Node;
`add(description)` appends a direct child, and `child(parent,description)` builds
deeper descendants. `app()` and `is_measurement()` are checked queries. Nested
components/views can use `context.frame` and `context.root()`. Built-in elements,
owned custom leaves and virtual lists can be built through the same frame.

## Entity-backed views

`ui::view::View{Type}` holds an explicit typed entity lease and a render callback:

```c3
fn void? render_model(entity::Context{Model} model, el::ComposeContext context)
{
    Model value=model.read()!;
    (void)context.add(el::box((el::Key)7,value.height)
        .bg(ui::rgb(0x224466)).on_click(action))!;
}

view::View{Model} item=view::adopt{Model}(app,&model_entity,&render_model)!;
el::Node root=item.mount(frame,parent,root_description)!;
```

`adopt` clears the source entity handle after validation; `clone_entity` explicitly
creates another lease from an existing handle. Ordinary View assignment aliases
its lease. `clone`, `take`, `release`, `downgrade` and `WeakView.upgrade` follow the
existing checked entity conventions. `id(app)` returns the copied entity identity.
The View is a disposable resource, so ordinary generic entity reads cannot copy it.

Mount validates App/thread, entity lifetime and an exclusive model borrow before
admitting the root. The callback receives the existing checked Context API, not
an escaping model reference. The scope pins the entity through render, even if
the last external View lease is released inside that callback. Model writes and
notifications retain existing entity semantics; failed UI rendering does not
roll them back. Mounted children own only what they copied/adopted. No retained
window subscription or view-specific dependency cache is created.

## Scope, identity and failure

Build contexts validate active frame, nesting depth and monotonic scope serial.
Every build-time Node operation is confined to the current subtree, including
keyboard-context updates as well as child admission. A nested builder temporarily suspends
the outer context; returning restores the outer context and expires the inner.
All contexts expire when their callback exits, before consumed payload disposal.
Direct frame layout/commit cannot run from a builder. Normal runtime checks remain
enabled in unchecked builds. These conventions do not provide C3 memory safety.

Component type and exact entity identity define namespace boundaries alongside
the existing explicit key path. Rebuilding the same view, including through an
explicit clone, retains child identities and focus. Replacing the model, reusing
an entity slot or changing component type cannot inherit old control state.
Namespaces are staged and published only with successful frame commit; omission
retires them. Tokens never wrap or revive after failed/omitted construction.
`Tree.find(keys)` looks up the current live keyed path; internal identity and
ancestor checks also compare its namespace segments.

The tree admits at most 64 namespace descriptions and 16 nested builder scopes,
subject to the existing 64-node/16-key-depth frame bounds. Capacity/exhaustion
rejects before renderer invocation. A renderer fault poisons staging; subsequent
build/layout/commit returns `COMPOSITION_FAILED`, and old scene/input/focus remain.
Nested failure cannot be suppressed to publish a partially built child. External
callback effects remain the caller's responsibility. Measured-list samples can
invoke component/view builders separately from visible rows; `is_measurement()`
permits selecting sample behavior explicitly.

T91 adds [dynamic AnyView ownership/downcasts](any-views.md). T92 adds
[prepared AnyElement and custom child graphs](dynamic-elements.md). Independent
element phase/root APIs, retained caches/dependency invalidation, EmptyView convenience, Window
contexts, source inspection and accessibility remain open. See
[T90 validation](validation-history.md#validation-t90).

# Anchored elements, deferred overlays and canvas

`Frame.anchored` adds an absolute measured container. `ui::anchored::Options`
selects an edge/corner, an in-place/window/local/attached position, offsets and
fit behavior. Attached placement can flip axes to improve overflow. Snap margins
apply when the original result actually overflows the viewport. The measured
extent includes the container's padding; ordinary flow siblings keep their space.

`Frame.set_anchor` is available during build or layout; changing layout-time
placement requires an already absolute container. Geometry and input stay in
logical pixels. Final Tree output uses the existing display-density boundary.

`Frame.defer_draw(node, options)` keeps layout in place while deferring that
subtree's prepaint and drawing. Nested rounds are bounded to ten. Paint and hit
order follow stable global priority; wheel targets follow the same priority
without changing logical scroll parents. The default mask is the viewport;
an explicit copied clip can restrict an overlay that escapes an ancestor clip.

`ui::canvas` wraps the existing custom-element lifecycle with typed prepaint and
paint callbacks. Use `adopt` for a resource-owning payload, `add` for copied plain
values, or `prepare` for a checked erased element. Prepared state transfers once
to paint and cleanup follows existing frame ownership, including failure paths.

The pure `ui::anchored::fit` helper exposes placement arithmetic independently.
This is a checked C3 adaptation; it does not add a global Window draw queue or
an implicit retained-view cache.

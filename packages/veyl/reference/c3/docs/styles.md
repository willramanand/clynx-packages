# Copied style refinement

`ui::style::Refinement` carries selected style fields with an explicit presence
mask. Unspecified values preserve their base; specified zero, false, transparent
color and clear-background values override it. `merge(later)` gives later
specified values precedence. Margins, insets, borders and corners can be refined
individually. Layout padding edges, gaps, grid placement and paint opacity also
have copied descriptions; typography inheritance stays explicit.

Resolve a patch against a copied Style, or call `Element.refine(patch)` to obtain
a checked modified Element value. `Element.style_values` snapshots presentation
fields while keys, text, actions, owners and rich spans retain their existing
meaning. Unknown masks, invalid numbers/enums and expired font authority reject
before returning a replacement. `has` and `unset` also validate masks.

`inherit(parent)` is explicit typography inheritance supplied by the caller.
It does not add an automatic Tree cascade. Fonts remain borrowed checked values:
their source owners and stable registry headers must stay alive. Shadow slices
continue to use their existing explicit ownership API. Automatic cascade remains
outside this facade.

`Element.display_none()` removes its subtree from layout allocation, paint,
input/focus routes and accessibility publication. `display_none(false)` restores
the authored container mode. Copied styles expose `DISPLAY_NONE` and
`Refinement.with_display_none(bool=true)`; explicit false differs from an absent
field. Description captures still follow ordinary checked frame disposal.
This maps pinned GPUI `Display::None`, rather than visibility that retains layout.
Focused tests cover mixed own content, root suppression, deferred custom cleanup,
listener routing and cache transitions; broad qualification remains separate.

`Element.hidden()` / `.visible()` select `Visibility.HIDDEN` / `VISIBLE`;
`Refinement.with_visibility(...)` carries explicit presence. Hidden retains
layout and custom prepaint, tracked programmatic focus and accessibility
descriptions. It suppresses subtree painting, tab stops and mouse, keyboard,
text/default-action and registered accessibility handlers. This follows pinned
GPUI's phase split; it differs from display-none, which removes allocation and
prepaint publication. A visible child remains suppressed by a hidden ancestor.
The C3 facade does not expose GPUI's hitbox occlusion controls.

Tests exercise real custom-card layout/paint, optional overrides, edge/corner
merging, text inheritance, non-style preservation and ownership failure paths in
optimized native and portable modes.

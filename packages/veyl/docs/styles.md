# Copied style refinement

`ui::style::Refinement` carries 50 selected style fields with an explicit presence
mask. Unspecified values preserve their base; specified zero, false, transparent
color and clear-background values override it. `merge(later)` gives later
specified values precedence. Margins, insets, borders and corners can be refined
individually. Padding retains the existing uniform Element API.

Resolve a patch against a copied Style, or call `Element.refine(patch)` to obtain
a checked modified Element value. `Element.style_values` snapshots presentation
fields while keys, text, actions, owners and rich spans retain their existing
meaning. Unknown masks, invalid numbers/enums and expired font authority reject
before returning a replacement. `has` and `unset` also validate masks.

`inherit(parent)` is explicit typography inheritance supplied by the caller.
It does not add an automatic Tree cascade. Fonts remain borrowed checked values:
their source owners and stable registry headers must stay alive. Shadow slices
continue to use their existing explicit ownership API. Grid, opacity, visibility
and automatic cascade behavior are outside this facade.

Tests exercise real custom-card layout/paint, optional overrides, edge/corner
merging, text inheritance, non-style preservation and ownership failure paths in
optimized native and portable modes.

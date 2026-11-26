# Automatic window text services

Bind a checked `TextSystem` to the `App` with `bind_text_system`. Each UI `Tree`
lazily owns a separate, address-stable `WindowTextSystem`; native windows already
own a Tree. `Frame.text_system()` borrows that frame's service. An unbound App
keeps the existing text path and returns `TEXT_SERVICE_UNBOUND` from this getter.

Frame admission starts a transaction over both line-cache generations. A
successful commit rotates the cache once; abort and later frame faults restore
the original owner leases, usage indices and frame number. Text epoch and cache
generation are checked before publication. Assignment does not retain ownership.
Even an empty attached service prevents parent close and App unbind; close its
Tree first. Runtime ownership checks remain active in optimized builds.

Built-in single and styled labels, wrapped/paragraph/color text and editable
regions consume the retained service. Paragraph helpers preserve the existing UI
physical-row clamp, alignment, styles, density and fractional raster phase.
Omitting font runs selects the uniform base font, including all-empty paragraphs.
`shape_text` retains its separate soft-boundary clamp contract. Overflow source
selection keeps the existing truncation calculation; selected text preparation
uses the retained service.

Cached views capture ordered usage ranges, including custom and deferred phases.
A hit replays them into fresh current-frame indices before restoring packets.
Repeated/nested hits keep native line owners alive. Cache identity and font epoch
changes force rebuilding. Atlas pixel hits still register retained line use.

Final listener and variable-list captures retire after scene and semantic
publication. Their disposal callbacks observe the committed frame and retain the
busy guard against rebuilding or closing the Tree. A font reset there invalidates
the next frame's cache; a reset before commit rejects the staged frame.

The existing finite cache, lease, element and usage capacities remain checked
limits. Transactions explicitly clone cache owners while retaining the committed
generations for rollback. This implementation does not establish a general
memory-safety guarantee or broad performance qualification.

`ShapedGlyph.is_emoji` carries pinned backend classification. Windows tests color
font capability and an independent singleton color translation at 14 em, rather
than advertised image formats. Stored/forced/split copies preserve the bit. This
metadata does not add SVG, bitmap or COLR paint-tree rendering.

Source basis: pinned GPUI `f0d896f2c18a543335eb155f729d36b624695591`,
`window.rs` frame finish/layout reuse and `platform/windows/direct_write.rs`
glyph capture/color probe; Zed Industries, Apache-2.0. Checked C3 ownership and
rollback are explicit adaptations. See [validation](validation-automatic-window-text.md)
and [recorded results](automatic-window-text-results.json).

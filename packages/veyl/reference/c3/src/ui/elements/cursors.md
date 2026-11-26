# Retained cursors

`Element.cursor(style)` and `clear_cursor()` author copied cursor requests.
`ui::style::Refinement` appends `CURSOR` at field58; all previous58 indexes
remain unchanged. Explicit Arrow differs from a cleared request. Cursor is not
part of the facade's explicit text-only inheritance; an unstyled child can
still fall back to its parent's hitbox request.

Each committed frame owns a clipped, paint-ordered POD cursor-region bank.
`Tree.cursor_at(x,y)` accepts logical coordinates and returns the last matching
request. When no authored region matches, the original C3 action/editor-hit
inference supplies a hand/text cursor, then Arrow outside those hits. Explicit
Arrow overrides that inference; clearing a request restores the fallback.
This legacy compatibility extension differs from upstream's plain Arrow
fallback. Cosmetic requests still apply to disabled elements. This uses
the existing rectangular hit/clip model; it adds no new occlusion or gesture
engine. `Tree.current_cursor()` copies the tracked logical pointer selection
and hover flag. Invalid input is rejected before pointer tracking; preventing
the normal default action does not erase pointer geometry.

Normal paint and genuine cached replay both register regions through the same
metadata walk. No saved cursor owner or separate cache capture is needed.
`CustomContext.window_cursor(style)` is paint-only and supplies a frame-wide
override, with the latest such request winning over hitbox requests. It marks
every enclosing render-cache root unsupported, explicitly avoiding loss of this
imperative side effect on pixel replay. Failed frames preserve the previous
committed region bank and override.

Host publishes automatic cursor selection only after guarded committed layout
at `Host.draw`. A failing setter retries drawing rather than repeating an
already-delivered input event. Native publication uses the existing optional
cursor callbacks; no positional service schema changes. Standalone users can
query the Tree and apply `gpu::set_cursor` at their presentation boundary.

`platform::cursor::system()` returns a copied non-owning thread-checked Service.
`hide_until_mouse_moves()` and `is_visible()` refer to one private native
UI-thread driver flag shared by its owned windows, matching the source shared
flag behavior rather than introducing per-window hide state. Multiple Apps on
one driver thread are not isolated. The service retains no window/App/native
allocation and has no close operation. Its flag can remain hidden after the
last window closes until another owned move/leave or thread retirement; it is
not an assertion about the OS-global physical cursor.

Windows uses `SetCursor(NULL)` for a hovered owned window, never `ShowCursor`
or its global counter. Client/nonclient motion restores before duplicate-move
suppression; leave resets the requested flag. Style changes while hidden do
not reveal the cursor. C3 emits an existing MOVE on same-position client
re-entry because it has no separate source-style hovered-status callback.
Existing event/batch ABI sizes are unchanged.

The source is pinned GPUI `window.rs` cursor requests and Windows platform/
events behavior at `f0d896f2`, Zed Industries, Apache-2.0. Frame-wide cache
fallback, driver-thread scope and draw-boundary publication are explicit C3
adaptations. Tests use authored input and fake cursor/window callbacks only;
they never move or change the user's cursor. No broad native cursor, gesture,
outbound drag/drop or platform/performance qualification is claimed.

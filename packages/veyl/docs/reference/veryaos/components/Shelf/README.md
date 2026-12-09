# Shelf

The Shelf is VeryaOS's taskbar-dock: one floating Clear Glass bar, centred, `radius-2xl`.

- **Left:** Launcher and Search. **Centre:** pinned and running apps on 44px tiles. **Right:** the tray (network, volume, battery → Quick Settings) and the clock (→ notifications).
- **The Halo** under an app shows its state: none = pinned only; 6px `ink-muted` = running; 16px `accent` = focused (tile also gets `accent-soft`); 16px pulsing `ember` = wants attention.
- Badges are `ember` with `on-ember` counts, top-right of the tile. Cap at "99+".
- Hover lifts a tile 2px; no magnification.
- Consumer provides: `apps` (`name`, `color`, `state`, `badge`, `glyph`), `time`, `date`, handlers.

# Window

Every app lives in a Window: an opaque `surface-base` body under a Frost title bar, `radius-xl` corners.

- **Focused:** `elevation-2` and the Halo rim — a 1px `accent` line across the top of the title bar at 60%. **Unfocused:** `elevation-1`, title in `ink-muted`.
- **Controls on the right:** minimise, maximise, close, each 44×40. Close fills `danger` on hover. Maximise hover opens snap layouts.
- Title is "App — Place" in sentence case ("Settings — Network & internet").
- Content pads by `space-6`. Apps may extend Frost into a sidebar; the reading area stays opaque.
- Consumer provides: `title`, `appColor`, `focused`, `children`, control handlers.

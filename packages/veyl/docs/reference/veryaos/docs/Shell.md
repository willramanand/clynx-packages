# Desktop shell

The VeryaOS desktop has four pieces. Each takes the convention most people already know.

## Shelf (bottom, floating)

A single Clear Glass bar, `radius-2xl`, floating `space-2` above the bottom edge and centred — the Mac dock's position with the Windows taskbar's information.

- **Left cluster:** the Launcher button (VeryaOS mark), then Search.
- **Centre:** pinned and running apps, 44px tiles, `space-1` apart. The Halo under each shows its state.
- **Right cluster (tray):** network, volume, battery as one button that opens Quick Settings; then the clock (time over `caption` date), which opens notifications.
- No magnification. Hover lifts a tile 2px and shows a `caption` tooltip.

## Launcher

Opens above the Shelf as a Clear Glass panel with a search field on top, a grid of pinned apps, and *All apps* behind one click. Typing anywhere starts a search — like Start and Spotlight in one.

## Windows

- Opaque `surface-base` body, Frost title bar, `radius-xl` corners, `elevation-2` when focused.
- Controls on the **right**: minimise, maximise, close — 32×28 subtle buttons; Close turns `danger` on hover. (Right-aligned because more people come from Windows.)
- Drag to a screen edge to snap halves; drag to the top to maximise. Hovering maximise offers a snap layout chooser.

## Quick Settings

A Frost panel above the tray: a 3-column grid of Quick Tiles (Wi-Fi, Bluetooth, Do not disturb, Night light, Airplane mode, Battery saver), then volume and brightness sliders. Tiles toggle on click and open details from their chevron.

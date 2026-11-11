# Materials

Lumen has three surfaces. Choose by *what the surface is doing*, not by how it looks.

| Material | Tokens | Used for | Cost |
| --- | --- | --- | --- |
| **Tint** (opaque) | `surface-base`, `surface-raised`, `surface-sunken` | Window bodies, cards, fields — anywhere people read | Free |
| **Frost** | `glass-pane` + `blur-pane` + `rim` + `glass-edge` | Window title bars and sidebars, Quick Settings panel | One blur per window |
| **Clear Glass** | `glass-float` + `blur-float` + `rim` + `glass-edge` + `elevation-3` | Shelf, menus, flyouts, toasts | One blur per open flyout |

## Recipe

```css
.frost {
  background: var(--glass-pane);
  backdrop-filter: blur(var(--blur-pane)) saturate(1.5);
  border: 1px solid var(--glass-edge);
  box-shadow: var(--rim), var(--elevation-2);
}
.clear-glass {
  background: var(--glass-float);
  backdrop-filter: blur(var(--blur-float)) saturate(1.8);
  border: 1px solid var(--glass-edge);
  box-shadow: var(--rim), var(--elevation-3);
}
```

The `saturate()` boost is what separates Lumen glass from plain frosted glass: wallpaper colour comes *through* the surface richer than it went in, so the Shelf on a green wallpaper feels green.

## Rules

- **Never stack glass on glass.** A menu opened from the Shelf is Clear Glass; its submenu is too, but they sit side by side, not on top of each other.
- **Never put long text on glass.** A toast can hold two lines. Anything longer belongs in a window.
- **The focused window wears the Halo rim.** Its title bar's top edge gets a 1px `accent` line at 60% — the only place accent appears on chrome. Unfocused windows drop to `glass-edge` only.
- **Lite mode.** `html.vy-lite` (or *Reduce transparency*): blur → 0, `glass-pane`/`glass-float` → `glass-solid`, `rim` stays. The rim keeps the shape language even without transparency.

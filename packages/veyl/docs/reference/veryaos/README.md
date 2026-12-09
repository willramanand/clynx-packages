# VeryaOS

VeryaOS is a lightweight, Linux-based desktop that anyone can pick up in a minute. Its design language, **Lumen**, takes the layered, content-first materials of Windows Fluent and the light-catching depth of Apple's glass, and pares them back to something calmer and cheaper to render: fewer layers, one accent, and glass only where things float.

If you have used Windows, the Shelf, Start-style Launcher and right-hand window controls will feel familiar. If you have used a Mac, the centred app row, Quick Settings panel and soft glass will. Nothing should need a tutorial.

## Principles

1. **Light lands on what floats.** Only transient or shell surfaces are glass (the Shelf, menus, flyouts, Quick Settings). Windows are opaque `surface-base`, so reading never happens over a blurred wallpaper. Glass always carries the `rim` shadow — a 1px top highlight — which is the signature of Lumen.
2. **Two materials, not five.** *Frost* (`glass-pane` + `blur-pane`) for chrome attached to a window; *Clear Glass* (`glass-float` + `blur-float`) for things above everything. Fluent's Mica role is played by an opaque, faintly tinted `surface-base`, which costs nothing to draw.
3. **Concentric corners.** An inner radius is the outer radius minus the padding between them: a `radius-lg` (12px) menu with 6px padding holds `radius-sm` (6px) items. Shell `radius-2xl` → window `radius-xl` → card `radius-lg` → control `radius-md`.
4. **One accent, one spark.** *Lagoon* (`accent`) is every action, selection and focus. *Ember* (`ember`) only ever means "look here" — a badge, a notification, an app asking for attention. If a screen has two Ember things, one is wrong.
5. **Lite by default, rich when it can.** Every glass surface has a solid fallback (`glass-solid`). On low-end hardware, or with *Reduce transparency* on, VeryaOS drops blur entirely and looks deliberate, not broken.
6. **Familiar beats clever.** Close is top-right. Right-click opens a menu. Settings is called Settings. When Windows and macOS disagree, pick the one more people already know.

## The Halo

VeryaOS's own mark in the interface is the **Halo**: a short `radius-pill` bar under a Shelf app, and the accent-tinted top rim of the focused window. Running apps show a 6px Halo in `ink-muted`; the focused app's Halo widens to 16px in `accent`; an app asking for attention pulses its Halo in `ember`. Nothing else in the system uses a pill this small, so the Halo always reads as "state of an app".

## Colour

- Text is `ink` (primary) or `ink-muted` (secondary) on any `surface-*` or `glass-*` token. `ink-faint` is for placeholders and disabled labels only.
- Fills that take action are `accent` with `on-accent` text. Hover is `accent-hover`, pressed is `accent-pressed`.
- Subtle controls (toolbar buttons, menu items) are transparent at rest, `surface-hover` on hover, `surface-pressed` on press.
- Control borders use `line-strong` (≥3:1). Decorative dividers use `line`.
- Status colours (`success`, `warning`, `danger`) always come with an icon or word, never colour alone.
- Every text pairing in this system is checked at 4.5:1 in both Light and Dark.

## Type

One family, **Geist** (SIL OFL, free to ship in an OS image), with **Geist Mono** for the terminal. Fallbacks are Segoe UI Variable and the platform UI face. Seven styles cover everything — from `caption` (12px, the floor) to `display` (40px, once per screen). Sentence case everywhere, including buttons and window titles. Weight does the emphasis: 400 for reading, 600 for labels and titles.

## Space and shape

A 4px grid (`space-1`…`space-12`). Windows pad their content by `space-6`; cards by `space-4`; controls by `space-3` horizontally. Controls are 32px tall (36px for touch-friendly primary actions), Shelf tiles 44px.

## Voice

VeryaOS speaks like a helpful neighbour, not a manual and not a mascot.

- **Do:** short, plain sentences. "Wi-Fi is off." "Update installed. Restart when you're ready."
- **Do:** name the thing, then the action. Buttons are verbs: "Restart now", "Keep changes".
- **Don't:** jargon in the main path ("kernel module", "daemon") — put it behind *Advanced*.
- **Don't:** exclamation marks, emoji, blame ("You entered an invalid…" → "That password didn't match").

## Iconography

Icons are 20px on a 24px grid, 1.75px rounded strokes, no fills except for state (a filled bell = unread). They inherit `currentColor`, so they follow `ink` and `on-accent` automatically. App icons are the one place colour is free: a rounded square (`radius-md` ratio, 22% of the side) with the app's own palette, no glass effect baked in — the Shelf adds the light.

## Motion

Motion explains where something came from. Windows scale up from their Shelf tile (220ms, ease-out `cubic-bezier(0.2, 0.8, 0.2, 1)`); menus fade and drop 4px (140ms); toggles slide (160ms). Nothing bounces. With *Reduce motion* on, everything becomes a 100ms cross-fade.

## Using this system

Load `tokens.css`, then `components/bundle.css` (which also imports Geist from Google Fonts). Set `data-theme="light"` or `"dark"` on `<html>`. React components are on `window.Verya` (React 18). Put shell previews on a `.vy-desktop` element so the glass has something to refract. For Lite mode add the class `vy-lite` to `<html>`: blur turns off and glass becomes `glass-solid`.

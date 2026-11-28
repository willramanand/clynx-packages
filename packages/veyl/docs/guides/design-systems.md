# Design Systems Guide

Veyl includes three reusable, multi-file `.uix` design-system packages under [design_systems/](../../design_systems/README.md):

- **VeryaOS Lumen** ([design_systems/lumen/](../../design_systems/lumen/README.md))
- **Material Design 3** ([design_systems/material/](../../design_systems/material/README.md))
- **Microsoft Fluent 2** ([design_systems/fluent/](../../design_systems/fluent/README.md))

---

## Package Architecture

Every design system follows the same predictable layout:

```text
design_systems/<name>/
  README.md               # Themes, tokens, component props/events
  <Name>Tokens.uix        # Global :root and [data-theme="..."] custom properties
  <Prefix>Button.uix      # Self-contained reusable components (own <style> block)
  ...
  <Name>Showcase.uix      # Interactive gallery importing all components
  veyl.json               # Project manifest for `veyl check` / `veyl build`
```

### Why Tokens Are Separate from Component Styles
1. `compile_uix_project` collects `:root` and `[data-theme="..."]` custom properties from all files in `veyl.json` into a single `ThemeTable`.
2. `transition` declarations and `@container` queries are read from each component's **own** `<style>` block. Keeping component CSS inside each component file ensures hover/active/focus transitions work automatically wherever the component is imported.
3. Distinct prefixes (`lm-` / `--lm-*`, `md-` / `--md-*`, `fl-` / `--fl-*`) let an app or showcase load multiple packages or migrate incrementally without CSS collisions.

---

## Consuming a Package in Your App

1. Add the tokens file, the components you need, and your root `.uix` file to `veyl.json`:

```json
{
  "components": [
    "../../../design_systems/material/MaterialTokens.uix",
    "../../../design_systems/material/MdButton.uix",
    "../../../design_systems/material/MdCard.uix",
    "../../../design_systems/material/MdTextField.uix",
    "TasksApp.uix"
  ]
}
```

2. Import the components in your `.uix` file and project native `<text-input>` / `<textarea>` controls into input wrapper `<slot/>`s:

```uix
@ui 1
@component app.MyScreen
@import "../../../design_systems/material/MdButton.uix" as MdButton
@import "../../../design_systems/material/MdCard.uix" as MdCard
@import "../../../design_systems/material/MdTextField.uix" as MdTextField

@state string title = ""
@state i64 saves = 0

<column class="p-4 gap-3">
  <MdCard title="Task" variant="elevated">
    <MdTextField label="Title" variant="outlined">
      <text-input class="md-input-native" @bind:value="title" placeholder="Write docs" aria-label="Title" />
    </MdTextField>
    <MdButton label="Save" variant="filled" on:press="saves = saves + 1" />
  </MdCard>
</column>
```

---

## Design-System Spec Comparison

| Aspect | Lumen | Material Design 3 | Fluent 2 |
| --- | --- | --- | --- |
| **Themes** | `default`, `dark`, `lite` | `default`, `dark`, `teal`, `teal-dark` | `default`, `dark`, `high-contrast` |
| **Primary Accent** | `#0B7A70` / `#3FD0BC` | `#6750A4` / `#D0BCFF` (or Teal) | `#0F6CBD` / `#479EF5` |
| **Control Height** | `32px` | `40px` (`56px` FAB) | `32px` (`24px` sm / `40px` lg) |
| **Button Radius** | `8px` | `999px` (pill) | `4px` (`6px` lg) |
| **Surface Depth** | Tint + Frost (`24px` blur) + Clear Glass (`36px`) | Tonal surface container steps + soft shadows | Neutral Bg1–Bg4 + bottom hairline bevel + Acrylic/Mica blur |
| **Dialog Radius** | `16px` | `28px` | `8px` |
| **Spec Caveats** | Live DWM Mica behind HWND requires desktop session | Uses uniform M3 hover/active state layers + transitions rather than pointer-origin radial ripples | High-contrast disables blur and uses crisp `2px` strokes |

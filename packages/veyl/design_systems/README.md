# Veyl Reusable Design Systems (`design_systems/`)

This directory contains self-contained, multi-file `.uix` design-system packages that any Veyl application can import and theme:

| Package | Namespace | Themes (`set_theme_by_name`) | Token / Class Prefix | Key Characteristics |
| --- | --- | --- | --- | --- |
| [Lumen](lumen/README.md) | `lumen.*` | `default` (Light), `dark`, `lite` | `--lm-*` / `.lm-*` | VeryaOS Lagoon (`#0B7A70` / `#3FD0BC`), Ember (`#B8431F`), Tint + Frost (`24px` blur) + Clear Glass (`36px` blur), Geist typography |
| [Material Design 3](material/README.md) | `material.*` | `default` (Purple Light), `dark`, `teal`, `teal-dark` | `--md-*` / `.md-*` | M3 tonal surface containers (`lowest`..`highest`), pill actions, 52×32 switches, state-layer overlays, `28px` dialogs |
| [Fluent 2](fluent/README.md) | `fluent.*` | `default` (Light), `dark`, `high-contrast` | `--fl-*` / `.fl-*` | Microsoft Fluent 2 Neutral/Brand ramps (`#0F6CBD` / `#479EF5`), 32px desktop density, hairline bevels, Acrylic/Mica blur, High Contrast |

## Package Convention

Each design system is structured as:

1. **`<System>Tokens.uix`** (`@component <sys>.Tokens`): holds `:root` and `[data-theme="..."]` CSS custom properties. `compile_uix_project` merges theme tokens across every file listed in `veyl.json`.
2. **Self-styled reusable `.uix` components**: each component embeds its own `<style>` block (referencing `var(--<prefix>-*)` tokens so `:hover`, `:active`, `:focus-visible`, `:disabled`, `transition`, and `@container` work in multi-file builds) and defaults all optional `@prop` values.
3. **`<System>Showcase.uix`**: an interactive gallery importing every component in the package.
4. **`veyl.json`**: project manifest compiling the entire package (`veyl check design_systems/<sys>/veyl.json`).

## Using a Design System in Your App

1. List the tokens file, the components you need, and your app root `.uix` in your `veyl.json`:

```json
{
  "components": [
    "../../design_systems/fluent/FluentTokens.uix",
    "../../design_systems/fluent/FlButton.uix",
    "../../design_systems/fluent/FlInput.uix",
    "../../design_systems/fluent/FlCard.uix",
    "MyApp.uix"
  ]
}
```

2. Import the components you use in `MyApp.uix`:

```uix
@ui 1
@component app.MyApp
@import "../../design_systems/fluent/FlButton.uix" as FlButton
@import "../../design_systems/fluent/FlInput.uix" as FlInput
@import "../../design_systems/fluent/FlCard.uix" as FlCard

@state string username = ""
@state i64 saves = 0

<column class="fl-page p-4 gap-3">
  <FlCard title="Profile" subtitle="Fluent 2 reusable card">
    <FlInput label="Display name" hint="Shown in app chrome">
      <text-input class="fl-input-native" @bind:value="username" placeholder="Ada Lovelace" aria-label="Display name" />
    </FlInput>
    <FlButton label="Save" appearance="primary" on:press="saves = saves + 1" />
  </FlCard>
</column>
```

> **Note on `@bind:value`:** Veyl's compiler binds `@bind:value` directly to native `<text-input>`, `<textarea>`, and `<slider>` elements. Input wrapper components (`LmTextField`, `MdTextField`, `FlInput`) expose a `<slot/>` so your native `<text-input>` binds directly to your component's `@state` slot while inheriting the design system's label, `:focus-within` stroke, and validation styling.

## Verify All Packages

```powershell
veyl check design_systems/lumen/veyl.json
veyl check design_systems/material/veyl.json
veyl check design_systems/fluent/veyl.json
```

And in the live GPU showcase (`tools/veyl-showcase`):
- Keys `5` / `6`: Lumen Package Light / Dark
- Keys `7` / `8`: Material 3 Light / Dark (plus `--mode material-teal`)
- Keys `9` / `0`: Fluent 2 Light / Dark (plus `--mode fluent-hc`)

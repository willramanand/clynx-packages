# VeryaOS Lumen Design System (`lumen.*`)

Reusable `.uix` implementation of the **VeryaOS Lumen** specification ([docs/reference/veryaos/](../../docs/reference/veryaos/README.md)), built on Veyl's multi-file component and token system.

## Themes

| Theme Name | Selector | Description |
| --- | --- | --- |
| `default` | `:root` | Lagoon Light (`#0B7A70` accent, `#E3EAE9` desktop, `#FFFFFF` raised Tint, `24px` Frost / `36px` Clear Glass) |
| `dark` | `[data-theme="dark"]` | Lagoon Dark (`#3FD0BC` accent, `#0B1113` desktop, `#1F2729` raised Tint, deep glass edges) |
| `lite` | `[data-theme="lite"]` | Reduced-transparency solid surfaces (`--lm-blur-pane: 0px`, `--lm-blur-float: 0px`) |

Switch themes at runtime via `comp.set_theme_by_name("dark", 0, &mut store)` (and set `renderer.cfg.reduce_transparency = true` for `lite`).

## Components

| Component | `@component` | Key Props & Events |
| --- | --- | --- |
| `LumenTokens.uix` | `lumen.Tokens` | Global `--lm-*` design tokens (`:root`, `dark`, `lite`) |
| `LmButton.uix` | `lumen.LmButton` | `label`, `variant` (`secondary` \| `primary` \| `ghost` \| `danger`), `disabled`, `on:press` |
| `LmToggle.uix` | `lumen.LmToggle` | `label`, `checked`, `disabled`, `on:toggled` |
| `LmCheckbox.uix` | `lumen.LmCheckbox` | `label`, `checked`, `indeterminate`, `disabled`, `on:toggled` |
| `LmTextField.uix` | `lumen.LmTextField` | `label`, `helper`, `error`, `@slot default` (put `<text-input class="lm-input-native" .../>` inside) |
| `LmSlider.uix` | `lumen.LmSlider` | `label`, `value_text`, `fill_px` (`0..200`), `disabled`, `on:step_down`, `on:step_up` |
| `LmProgress.uix` | `lumen.LmProgress` | `label`, `value_text`, `fill_px` (`0..240`), `tone` (`accent` \| `good` \| `warn` \| `danger`) |
| `LmTabs.uix` | `lumen.LmTabs` | `active` (`0..3`), `variant` (`line` \| `pill`), `count` (`2..4`), `tab0..tab3`, `on:select0..3` |
| `LmCard.uix` | `lumen.LmCard` | `title`, `subtitle`, `frost`, `selected`, `@slot default` |
| `LmBadge.uix` | `lumen.LmBadge` | `label`, `tone` (`neutral` \| `accent` \| `good` \| `warn` \| `danger`) |
| `LmBanner.uix` | `lumen.LmBanner` | `title`, `body`, `tone` (`info` \| `good` \| `warn` \| `danger`), `dismissible`, `on:dismiss` |
| `LmDialog.uix` | `lumen.LmDialog` | `open`, `title`, `confirm_label`, `cancel_label`, `danger`, `@slot default`, `on:confirm`, `on:cancel` |
| `LmNavItem.uix` | `lumen.LmNavItem` | `label`, `badge`, `active`, `on:select` |

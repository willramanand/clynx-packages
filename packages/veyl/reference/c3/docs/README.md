# Documentation guide

Start with [Windows feature closure](windows-feature-closure.md) and the
[Windows/framework gate](windows-framework-gate.md). The specification and
roadmap in the repository root are the implementation contract.

| Area | References |
| --- | --- |
| Direction and status | [Product direction](product-direction.md), [roadmap](../ROADMAP.md) + progress ([frozen ledger](port-progress.md)), [framework contract draft](framework-contract-draft.md) |
| Engine structure | [Architecture](architecture.md), [source port map](port-map.md) |
| Windows and host | [Windows](windows.md), [desktop Host](desktop-windows.md), [application lifecycle](application-lifecycle.md), [async prompts](async-prompts.md), [async paths](async-paths.md) |
| Context and ownership | [Context parity review](context-parity-review.md), [fixed window observers](fixed-window-observers.md) |
| Elements and layout | [Styles](styles.md), [layout styles](layout-style.md), [composition](composition.md), [custom elements](custom-elements.md) |
| Text | [Window text service](window-text.md), [remaining work](text-service-next.md), [ClearType](cleartype-text.md) |
| Assets | [Asset sources](asset-sources.md), [SVG](svg-assets.md), [SVG cache](svg-cache.md), [animated images](animated-images.md) |
| Input and semantics | [Density/motion/input](dpi-animation-input.md), [accessibility](accessibility.md), [typed actions](validation-typed-actions.md) |
| Evidence | Current named `validation-*.md` records; earlier numbered milestones in [one historical record](validation-history.md) |

Keep API references next to their implemented capability. Add a milestone's
verification to the current combined evidence record instead of creating a new
file for each small task. Historical results apply to their recorded inputs;
they do not qualify the current tree automatically. Generated captures, binaries
and frozen input copies belong in `build/`, outside tracked documentation.

# Grouped emoji and typed action foundation validation

T253/V295 and T254/V296 pass the combined frozen milestone from 1,201 selected
inputs. Manifest SHA-256:
`7ce7e40add803cf73b76b907cfed935da2910e9584c3ab7a20e1c7e43451543c`.
Staged source matches all 1,199 selected tracked inputs after ordinary newline
normalization; two pinned external wgpu headers are separately hashed. Toolchain,
SDK, driver and dependency caches remain external. This is not a hermetic build.

| Executed check | Result |
| --- | --- |
| Full Windows runtime, optimized checked | Passed |
| Full portable runtime, optimized unchecked | Passed |
| Grouped emoji GPU, optimized checked and unchecked | 16 frames, 327,680 channel comparisons, zero mismatches, maximum ideal error 1/255 |
| New action payload compile guards | All three intended rejections passed |
| Tooling checks | All 73 passed |
| Selected API inventory regeneration/check | 96 sources, 5,177 lexical items, 95 reviewed mappings; semantic coverage unset |

GPU runs use the RTX 5090 through Vulkan. The oracle covers independent SDK
coverage planes, overlap opacity, two palettes/scales, gamma/contrast, black
current color, alpha, plain/styled clipping and source-owner retirement. Runtime
checks include transactional atlas/Scene rollback, cache settings/identity/epoch,
semantic payload clone/drop, stale/thread/scope rejection, strict JSON builders,
catalog aliases/schema states and metadata ownership. Every executable retains
the normal 1 MiB stack reserve. Only the three new compile guards ran in this
milestone; the preceding 121 retain their separately scoped earlier evidence.

[Machine-readable results](group-action-results.json) retain binary/log hashes,
index proofs and script/compiler hashes. Raw project snapshots and execution
logs remain local verification artifacts.

The [TEXT-07 review](text07-closure.md) closes the original color-glyph/expanded
raster-options planning criterion within explicit C3 adaptations. Typed action
values and catalog are a foundation: Window/Element/App payload delivery and
keybinding transport belong to later slices. This gate does not establish broad
font/script/DPI/compositor, visible activation, IME, accessibility, idle CPU/memory,
macOS/Linux or release qualification. Kit remains excluded.

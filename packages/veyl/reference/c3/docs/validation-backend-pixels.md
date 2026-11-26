# Explicit backend GPU pixel matrix

T221 / V265 adds explicit per-suite offscreen backend selection over the real
renderer upload/encode/readback path. `PixelBackend` and its opener remain
private; the original `Offscreen.open(width,height)` keeps automatic selection.
No mutable process-global backend override is introduced. Actual adapter type
must match an explicitly requested backend.

Four existing suites execute unchanged pixel oracles and tolerances:

- General renderer:63 frames, source-alpha quantization envelopes, opaque and
  transparent alpha, fills/borders/gradients/shadows, images/SVG, shaped/rich text,
  path holes, clipping, atlas reset and diagnostic admission/ownership guards.
- Backgrounds:five policy clears and premultiplied RGBA composition,6 frames.
- Color glyphs:14 frames, independent authored components/palettes/current
  foreground and mixed mono/COLR clipping/wrapping/paragraph/opacity cases.
- Retained styled glyphs:12 frames with independent SDK masks/origins and
  authored backgrounds/decorations, fractional/forced/features/fallback/COLR,
  alignment/clip/translation and painting after source closure.

Counters reset per case; any oracle mismatch fails the matrix. Standalone suite
mains remain available through a declaration condition; the matrix provides its
own entrypoint without copying or modifying test logic.

The checked O0 draft passes Auto, DX12Only and VulkanOnly on the local NVIDIA
adapter. Each case reports95 frames,2,704,128 channel comparisons and zero
mismatches. The maximum ideal byte error in the general suite remains6/255 under
its pre-existing, source-alpha-dependent quantization envelope; no blanket
6-byte tolerance or new exception was introduced. Color and retained-styled
suites report maximum ideal error1/255.

The two restricted-instance cases use the same test-only zero-flag native extras
factories as the memory study. C3 runtime lifetime checks stay enabled in the
checked build; unchecked qualification tests explicit diagnostic guards. No
window, native surface, presentation, compositor, input or desktop settings are
involved. These results qualify the stated offscreen paths only. Native visible
transparency, device compatibility/fallback and monitor/snap behavior remain
separate; the production backend default is unchanged.

Run `tools/check-backend-pixels.ps1 [-Unchecked] [-Wave manifest.json]`; `-Fast`
is an explicit O0 development lane. Complete checked and unchecked O1 GPU matrices pass against immutable wave
`backend-pixels-20261112a` (1,096 project inputs). Together they execute570 frames
and16,224,768 channel comparisons with zero mismatches. The complete Windows
checked and portable unchecked O1 entries pass, as do all67 tooling tests and
the API inventory check (76 reviewed mappings; semantic coverage unset).
The unchanged standalone background command also builds/runs its own main
against the same wave and passes6 actual GPU frames.

Every frozen/current project SHA-256 matches; all five executables below retain
the default1MiB PE stack. The local adapter reports NVIDIA GeForce RTX5090 /
621.14, actual backend enum6 for Auto/VulkanOnly and4 for DX12Only. That is local
hardware evidence, not an all-device compatibility claim.

| Entry | SHA-256 |
|---|---|
| GPU matrix checked O1 | `a55e1121ee814bec87bbb523ac545e82d0b94f39d9dc82325e9a196d895e0765` |
| GPU matrix unchecked O1 | `70435d237b585e4b16572b036e485c1129b5e31038bcfd6952963ff4b4dbf673` |
| Complete Windows checked O1 | `a4f6669ccb0f1e6b03f226063a60d1f340bb052761450c0b06872e1e415137f3` |
| Complete portable unchecked O1 | `c664a87cea41c37eb0321ad17a051ca568e7badd47f03afe5d0c9ff24e3a55e9` |
| Standalone background checked O1 | `c7df8e7b9d6f262e8d6acf7aa3fee0d5e6f0f30e0ca2d4b4e596dd2a861f2bd1` |

[Structured mode/case results](backend-pixels-results.json) retain executable
identities and exact counts. Local logs are `.local/backend-pixels-checked.log`,
`.local/backend-pixels-unchecked.log`, `.local/backend-pixels-runtime.log`,
`.local/backend-pixels-portable.log`, `.local/backend-pixels-standalone.log` and
`.local/backend-pixels-tools.log`. B561-B563 record runner path/syntax and C3
entrypoint/privacy corrections before passing execution.
 T220 visible idle and shipped footprint reductions
remain open.

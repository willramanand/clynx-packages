# Linux backend extension point

Not implemented. `-Target linux-x64` rejects before compilation.

Implement the runtime, opaque window/input, text layout/raster and wgpu surface
contracts described in [architecture](../../../docs/architecture.md). Intended
facilities are a Wayland/X11 window adapter, HarfBuzz/FreeType text and the relevant
wgpu surface. Select and pin actual dependencies before implementation; these
names are design intentions. Keep native handles private and select source/tests
through `config/targets.json`.

Real Linux execution is required before enabling the target or claiming support.

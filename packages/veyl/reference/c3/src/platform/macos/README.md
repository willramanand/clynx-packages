# macOS backend extension point

Not implemented. `-Target macos-arm64` rejects before compilation.

Implement the runtime, opaque window/input, text layout/raster and wgpu surface
contracts described in [architecture](../../../docs/architecture.md). Intended
native facilities are Cocoa, CoreText and a Metal layer surface. Keep Objective-C
and Metal/native handles private to this backend. Select its build adapter and
tests through `config/targets.json`; do not add source to common groups.

Real macOS execution is required before enabling the target or claiming support.

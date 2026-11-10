# T13 architecture validation

Executed on Windows x64, 2026-11-09. No mouse/keyboard automation or interactive
application review was performed after the user reserved computer use.

- `tools/check.ps1 -Headless` passed: generated-source drift, five tooling/
  architecture tests, separate application/check builds, focused runtime checks,
  intended compile-fail diagnostics, unchecked repeat, final checked rebuild.
- Architecture tests reject OS/raw ABI imports in common core/UI/input/text and
  primitive code, verify source groups exclude other backends and entrypoints,
  and execute macOS/Linux/unknown-target rejection before native compilation.
- `tools/check-portable.ps1` and `-Unchecked` passed: ownership, entities, phases,
  copied text, keyed identity, clipping, scrolling, keyboard focus, layout and
  Unicode scalar regressions with a test-only backend. No Windows window adapter,
  DirectWrite or wgpu library was linked into this executable.
- Windows normalization and DirectWrite regressions passed through the new
  platform-selected test group. The application builds without its test entrypoint
  or independent SDK/ABI verification objects.
- Source-derived wgpu and DirectWrite output remained reproducible after relocation.

Native window/input execution and GPU smoke were intentionally skipped during
this reorganization. The last DirectWrite GPU smoke before the file move rendered
three frames with zero GPU errors (T12). Post-reorganization visual/native smoke
review remains pending computer availability. No macOS/Linux execution or broad
platform/IME/accessibility/performance qualification claimed.

# Ptah

A native UI engine and framework in C3, in one repo with two layers. The engine
(`src/`, `native/`) is a fork of Zed GPUI's core (pin f0d896f2) taken in its own
direction, with Taffy layout, DirectWrite text and wgpu-native rendering. The
framework (`framework/`, planned) adds Razor-flavored markup and a CSS subset on
the engine's public API. Formerly `gpui-c3`. Windows x64 is the first target.

Finish the Windows core prototype and its behavior/performance gate before the
native-framework vertical slice. Other OS adapters remain separate backlog work.
The engine and its current workbench are independent of Helios and Vortex.

## Build and run

Run from this repository in PowerShell 7. Development dependencies are pinned
under `.local`; ordinary builds run offline.

For a fresh checkout, `tools/bootstrap.ps1` installs the pinned local C3/wgpu
archives. The `tools/bootstrap-{layout,path,svg,text,accessibility,image}.ps1`
scripts prepare their pinned native dependencies; `tools/bootstrap-unicode.ps1`
prepares the Unicode data. Setup needs network access plus the documented local
Windows SDK/MSVC and Rust toolchains; it does not install packages at app startup.

```powershell
./tools/build-prototype.ps1
./tools/run-prototype.ps1
```

The core-only [Windows workbench](examples/windows-prototype/README.md) exercises
two windows, four screens, editing, typed keyboard input, background work,
images, finite motion and native services.

## Verify

```powershell
./tools/check-runtime.ps1
./tools/check-portable.ps1 -Unchecked
./tools/check.ps1 -Headless
```

Use `tools/check-focused-runtime.ps1` and the focused portable entry for fast
iteration. Freeze project inputs with `tools/freeze-check-wave.ps1` for a
milestone; pass `build/verification-waves/<name>/manifest.json` through `-Wave`
to the runtime/portable checkers.
Generated output belongs in `build/`. Use `tools/clean.ps1 -WhatIf` to review
stale-output cleanup and `tools/clean.ps1` to apply it after checks finish.
`-LegacyOutputs` additionally prunes compiled artifacts from old numbered
experiments while retaining their source probes and evidence.

## Project guide

- [Current Windows work and remaining gates](docs/windows-feature-closure.md)
- [Windows completion and framework pivot](docs/windows-framework-gate.md)
- [Architecture and platform boundaries](docs/architecture.md)
- [Product direction](docs/product-direction.md)
- [API and documentation guide](docs/README.md)
- [Fixed planning ledger and qualification limits](docs/port-progress.md)
- [Historical verification evidence](docs/validation-history.md)

`SPEC.md` and `ROADMAP.md` retain the project contract and work sequence.
Preserve pinned upstream attribution when adapting code.

## Ownership and qualification

Public APIs use C3 values, slices and typed checked handles. Assignment aliases
a lease; independent ownership requires explicit clone/take/release operations.
Registries are address-stable and main-thread owned. Runtime lifetime checks
remain enabled in optimized builds. These conventions do not imply compiler
enforced moves, implicit destructors, memory safety or OS sandboxing.

Focused and headless results do not establish visible Windows, broad IME,
accessibility, performance or other-platform qualification. Current evidence
records exactly which checks executed and which gates remain open.

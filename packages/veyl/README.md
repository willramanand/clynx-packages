# GPUI C3 experiment

Independent C3 native UI experiment: checked ownership APIs, a GPUI-style state /
element / scene model, and wgpu-native rendering. Windows x64 first.

```powershell
./tools/bootstrap.ps1   # explicit development downloads, pinned SHA256
./tools/run.ps1         # build and open the interactive counter
./tools/run.ps1 -Smoke  # render three actual GPU frames, then close
./tools/check.ps1       # focused ownership checks and native smoke
```

Requires Visual Studio C++ x64 build tools and Windows SDK. Toolchain and GPU
binaries stay under `.local`; build output stays under `build`. Application
startup does not fetch dependencies or contact services.

Read [API design](docs/api-design.md), [SPEC.md](SPEC.md) and [ROADMAP.md](ROADMAP.md).
Executed checks are recorded in [validation](docs/validation.md); the incremental
upstream mapping is in [port boundaries](docs/port-map.md).
C3 has no implicit destructors or assignment hooks. Ownership is explicit and
checked through a registry; normal assignment aliases a lease. The registry must
remain address-stable, on the UI thread, and outlive all handles.

The first vertical slice is intentionally limited: bitmap ASCII labels, simple
column layout and rectangular pointer targets. Native descriptor construction
and Win32 setup currently use a private C bootstrap bridge. This is neither a
complete C3 wgpu binding nor a GPUI-compatible port. Text shaping, IME, keyboard
focus, accessibility, Kit components, generated raw bindings and macOS/Linux
adapters are recorded follow-up work.

References: [GPUI](https://gpui.rs/),
[wgpu-native](https://github.com/gfx-rs/wgpu-native),
[GPUI Kit](https://github.com/longbridge/gpui-kit),
[C3](https://c3-lang.org/). No GPUI or Kit source has been copied into this initial
architectural prototype. Keep upstream source attribution when actual ports land.

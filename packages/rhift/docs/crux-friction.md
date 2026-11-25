# Crux Friction Log (Rhift)

Rhift exists to stress Crux. Every place Crux falls short is logged here — never worked around silently.
Format per entry: ID, step, severity (`blocker` | `ugly` | `minor`), repro snippet (<= 15 lines), what we wanted, what we did instead (temporary workarounds marked `TEMP WORKAROUND`).

## F-001 (G1.0) — `tests/*.cx` cannot import the root library package by package name
- **Severity**: `minor`
- **Repro**:
  ```crux
  // crux.toml: [package] name = "rhift", entry = "src/lib.cx"
  // tests/smoke.cx:
  module smoke;
  import rhift; // E0110: cannot find module or symbol import 'rhift' under src
  fn main(): i32 { return 0; }
  ```
- **Wanted**: Integration tests in `tests/*.cx` should be able to `import rhift;` just like downstream consumers do (testing the package's public boundary by package name).
- **Did instead**: Imported `lib` (`import lib;`) in `tests/smoke.cx`, and put unit tests in `test "..."` blocks inside `src/`.

## F-002 (G1.0) — `crux build` fails with E0107 on a library package (`entry = "src/lib.cx"`)
- **Severity**: `minor`
- **Repro**:
  ```toml
  [package]
  name = "rhift"
  version = "0.1.0"
  entry = "src/lib.cx"
  ```
  Running `crux build` fails: `E0107: executable requires fn main() or fn main(): i32`.
- **Wanted**: `crux build` on a library package should compile/verify the library cleanly (or build configured targets) without requiring `fn main()`.
- **Did instead**: Gate runs `crux check` + `crux test` on the library package (and `crux build` on binary samples once added).

## F-003 (G1.1) — Linux CMake misses versioned `libclang-23.so.23` when `-dev` symlink is absent
- **Severity**: `minor`
- **Repro**:
  On Ubuntu 24.04 WSL with `clang-23` + `libclang-23.so.23` installed (no unversioned `libclang-23.so` symlink), building Crux leaves `CRUX_LIBCLANG_LIBRARY=""` so `crux bind-c` fails with `libclang is not configured` unless `CRUX_LIBCLANG` is set.
- **Wanted**: `CMakeLists.txt` (or `crux bind-c` runtime fallback) should also check `libclang-23.so.23` / `libclang-23.so.1` under `/usr/lib/llvm-23/lib`.
- **Did instead**: `tools/gen-bindings.py` probes `/usr/lib/llvm-23/lib/libclang-23.so.23` and sets `CRUX_LIBCLANG` when unset.

## F-004 (G1.2) — Struct field defaults not yet supported (`E0003`)
- **Severity**: `ugly`
- **Repro**:
  ```crux
  pub struct WindowConfig {
      pub width: u32 = 640; // E0003: expected ';', found '='
  }
  ```
- **Wanted**: Struct field defaults (`[P:R4b b4]`) so every Rhift/sample descriptor struct satisfies Principle 12 (defaults for everything optional, concise `{ width: 1280, .. }` literals).
- **Did instead**: `TEMP WORKAROUND` — added `WindowConfig.defaults()` factory method and explicit fields in callers.

## F-005 (G1.2) — `crux test` compiles all `.cx` files in `src/` regardless of `@target::os` on their import, and `@target::os` is disallowed on `module`
- **Severity**: `ugly`
- **Repro**:
  ```crux
  // src/lib.cx:
  @target::os("windows")
  import win32_window as os_win;
  // src/win32_window.cx:
  @target::os("windows") // E0003: expected 'module', found '@'
  module win32_window;
  ```
  Without `@target::os` on `module`, `crux test` on Linux still compiles `src/win32_window.cx` and fails on Windows-only fields/types.
- **Wanted**: Either module-level `@target::os(...)` before `module` (matching `rhift-design.md` §4.2 whole-module gating) or `crux test` only loading reachable modules.
- **Did instead**: Annotated top-level declarations in `win32_window.cx` / `xcb_window.cx` with `@target::os(...)`.

## F-006 (G1.2) — `extern C fn free` collides with `std::sys::posix` (`E0611`)
- **Severity**: `ugly`
- **Repro**:
  ```crux
  // On Linux, any module declaring libc's free() to release C-library-allocated replies (e.g. libxcb):
  extern C fn free(p: void*?);
  // error E0611: duplicate C symbol 'free' (also declared in module std::sys::posix)
  ```
- **Wanted**: Identical `extern C fn` declarations across modules should unify (or `std::ffi` should expose C `malloc`/`free` for freeing C-owned buffers returned by system libraries like `libxcb`).
- **Did instead**: Resolved `free` via `libxcb.symbol<FnFree>("free")` through `std::dylib`.

## F-007 (G1.3) — Cannot export `@build::embed(...)` bytes as `Slice<u8>` from a library module (`E0204`)
- **Severity**: `ugly`
- **Repro**:
  ```crux
  // Either form fails E0204 despite @build::embed having static read-only storage:
  pub const BLOB: Slice<u8> = @build::embed("../out/triangle_vs.dxil"); // E0204: borrowed references cannot be stored in globals
  pub fn blob(): Slice<u8> { return @build::embed("../out/triangle_vs.dxil"); } // E0204: a returned borrow requires a borrowed input
  ```
- **Wanted**: Static-lifetime `Slice<u8>` (or `pub const` / `pub fn(): static Slice<u8>`) so shader and asset packages can export embedded blobs directly as safe `Slice<u8>` without raw pointers.
- **Did instead**: `TEMP WORKAROUND` — wrapped `@build::embed` in `pub struct ShaderBlob { ptr: const u8*; byte_len: usize; }` with safe `as_ptr()`, `len()`, `byte_at(i)`, and `as_slice(&self)` accessors.

## F-008 (G1.4) — `crux bind-c` skips C structs with anonymous unions (core D3D12 structs omitted)
- **Severity**: `ugly`
- **Repro**:
  Running `crux bind-c --com` on Windows SDK `d3d12.h` omits `D3D12_RESOURCE_BARRIER`, `D3D12_TEXTURE_COPY_LOCATION`, `D3D12_ROOT_PARAMETER`, and `D3D12_CLEAR_VALUE` (and widens method parameters like `ResourceBarrier(pBarriers)` and `CopyTextureRegion(pDst, pSrc)` to `(const void*)?`) because each contains an anonymous `union { ... };`.
- **Wanted**: `crux bind-c` should synthesize a named inner `c union` for anonymous C unions so all core D3D12 structs are bound directly with full type safety and clang layout checks.
- **Did instead**: `TEMP WORKAROUND` — defined concrete variant `c struct`s (`TransitionBarrier`, `CopyLocationPlaced`, `CopyLocationSubresource`, `RootParamConstants`, `ClearColorValue`) in `samples/triangle/src/d3d12_cmd.cx` with `memory::size_of`/`offset_of` checks verified against clang `d3d12.h`.

## F-009 (G1.4) — `c enum` imported from another module rejected as a `c struct` field (`E0609`)
- **Severity**: `ugly`
- **Repro**:
  ```crux
  // rhift_d3d12::d3d12 defines `pub c enum DXGI_FORMAT: c_int { ... }`.
  pub c struct ClearColorValue {
      pub format: d3d::DXGI_FORMAT; // E0609: has no C layout
      pub color: f32[4];
  }
  ```
- **Wanted**: Any `c enum` (which has an explicit C integer repr) should be accepted in a `c struct` across module boundaries, matching `c struct`s inside the binding module itself.
- **Did instead**: `TEMP WORKAROUND` — used `i32` (`c_int`) for the enum fields in `d3d12_cmd.cx` helper structs and converted via `.raw()`.

## F-010 (G1.4) — `memory::zeroed` rejects C out-structs with tail padding (`E0832`)
- **Severity**: `minor`
- **Repro**:
  ```crux
  // DXGI_ADAPTER_DESC1 has 4 bytes of trailing padding at offset 308:
  var desc = memory::zeroed<d3d::DXGI_ADAPTER_DESC1>(); // E0832: not Plain (padding at offset 308)
  ```
- **Wanted**: A zero-initializing helper for C FFI out-structs with padding (e.g. `memory::c_zeroed<T>()` or `Uninit<T>` out-param support in COM wrappers) so callers don't have to hand-initialize 10+ fields of Win32/DXGI/Vulkan out-structs.
- **Did instead**: Constructed `DXGI_ADAPTER_DESC1` explicitly with zeroed field literals.

### F-011 — `memory::transmute<F>` rejects generic type parameter `F` (`E0831`)
- **Step**: G1.5
- **Severity**: `minor`
- **Repro** (6 lines):
  ```crux
  import std::memory;
  fn load<F>(p: extern C fn()): F {
      unsafe { return memory::transmute<F>(p); } // E0831: `F` is not sized here
  }
  ```
- **Wanted**: Generic `load_inst_fn<F>` / `load_dev_fn<F>` wrappers that transmute `PFN_vkVoidFunction` to `F` once monomorphized (size equality checked per instantiation).
- **Did instead**: Returned `vk::PFN_vkVoidFunction` from `load_inst_raw` / `load_dev_raw` and performed `memory::transmute<vk::PFN_vk...>` at each concrete loader call site (`samples/triangle/src/vulkan_loader.cx`).

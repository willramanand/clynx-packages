# Crux Friction Log (Rhift)

Rhift exists to stress Crux. Every place Crux falls short is logged here — never worked around silently.
Format per entry: ID, step, severity (`blocker` | `ugly` | `minor`), `- **Status**: ...`, repro snippet (<= 15 lines), what we wanted, what we did instead (temporary workarounds marked `TEMP WORKAROUND`).

Rules (Crux team, 2026-11-25):
- Never edit `C:/repos/cairn`; all compiler/stdlib fixes land in `cairn` (ROADMAP G `RF1.a`–`RF1.m`). Refresh `rhift-cc` between steps once fixes land, drop the workaround, and set `- **Status**: resolved in cairn <sha>`.
- Before logging a `std` gap, check `docs/std-index.md` and the manual in `rhift-cc` for an existing API.
- If a landed fix does not work in Rhift, reopen the entry with the failing snippet.

## F-001 (G1.0) — `tests/*.cx` cannot import the root library package by package name
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`tests/smoke.cx` now uses `import rhift;`)
- **Repro**:
  ```crux
  // crux.toml: [package] name = "rhift", entry = "src/lib.cx"
  // tests/smoke.cx:
  module smoke;
  import rhift; // E0110: cannot find module or symbol import 'rhift' under src
  fn main(): i32 { return 0; }
  ```
- **Wanted**: Integration tests in `tests/*.cx` should be able to `import rhift;` just like downstream consumers do (testing the package's public boundary by package name).
- **Did instead**: `TEMP WORKAROUND (F-001)` — imported `lib` (`import lib;`) in `tests/smoke.cx`, and put unit tests in `test "..."` blocks inside `src/`.

## F-002 (G1.0) — `crux build` fails with E0107 on a library package (`entry = "src/lib.cx"`)
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`tools/check.ps1` and `tools/check-linux.sh` now run `crux build` on `rhift`)
- **Repro**:
  ```toml
  [package]
  name = "rhift"
  version = "0.1.0"
  entry = "src/lib.cx"
  ```
  Running `crux build` fails: `E0107: executable requires fn main() or fn main(): i32`.
- **Wanted**: `crux build` on a library package should compile/verify the library cleanly (or build configured targets) without requiring `fn main()`.
- **Did instead**: `TEMP WORKAROUND (F-002)` — gate runs `crux check` + `crux test` on the library package (and `crux build` on binary samples).

## F-003 (G1.1) — Linux CMake misses versioned `libclang-23.so.23` when `-dev` symlink is absent
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`CRUX_LIBCLANG` probe removed from `tools/gen-bindings.py`)
- **Repro**:
  On Ubuntu 24.04 WSL with `clang-23` + `libclang-23.so.23` installed (no unversioned `libclang-23.so` symlink), building Crux leaves `CRUX_LIBCLANG_LIBRARY=""` so `crux bind-c` fails with `libclang is not configured` unless `CRUX_LIBCLANG` is set.
- **Wanted**: `CMakeLists.txt` (or `crux bind-c` runtime fallback) should also check `libclang-23.so.23` / `libclang-23.so.1` under `/usr/lib/llvm-23/lib`.
- **Did instead**: `TEMP WORKAROUND (F-003)` — `tools/gen-bindings.py` probes `/usr/lib/llvm-23/lib/libclang-23.so.23` and sets `CRUX_LIBCLANG` when unset.

## F-004 (G1.2) — Struct field defaults not yet supported (`E0003`)
- **Severity**: `ugly`
- **Status**: resolved in cairn `e5176310` (`RF1.a`; `WindowConfig` now uses const field defaults and `..` literals)
- **Repro**:
  ```crux
  pub struct WindowConfig {
      pub width: u32 = 640; // E0003: expected ';', found '='
  }
  ```
- **Wanted**: Struct field defaults (`[P:R4b b4]`) so every Rhift/sample descriptor struct satisfies Principle 12 (defaults for everything optional, concise `{ width: 1280, .. }` literals).
- **Did instead**: `TEMP WORKAROUND (F-004)` — added `WindowConfig.defaults()` factory method and explicit fields in callers.

## F-005 (G1.2) — `crux test` compiles all `.cx` files in `src/` regardless of `@target::os` on their import, and `@target::os` is disallowed on `module`
- **Severity**: `ugly`
- **Status**: resolved in cairn `e5176310` (`RF1.b`; `win32_window.cx`, `xcb_window.cx`, `d3d12_cmd.cx`, `d3d12_triangle.cx` now use a single module-level `@target::os(...)`)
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
- **Did instead**: `TEMP WORKAROUND (F-005)` — annotated top-level declarations in `win32_window.cx` / `xcb_window.cx` / `d3d12_*.cx` with `@target::os(...)`.

## F-006 (G1.2) — `extern C fn free` collides with `std::sys::posix` (`E0611`)
- **Severity**: `ugly`
- **Status**: resolved in cairn `e5176310` (`RF1.g`; `xcb_window.cx` now declares `extern C fn free(p: void*?);` directly)
- **Repro**:
  ```crux
  // On Linux, any module declaring libc's free() to release C-library-allocated replies (e.g. libxcb):
  extern C fn free(p: void*?);
  // error E0611: duplicate C symbol 'free' (also declared in module std::sys::posix)
  ```
- **Wanted**: Identical `extern C fn` declarations across modules should unify (or `std::ffi` should expose C `malloc`/`free` for freeing C-owned buffers returned by system libraries like `libxcb`).
- **Did instead**: `TEMP WORKAROUND (F-006)` — resolved `free` via `libxcb.symbol<FnFree>("free")` through `std::dylib`.

## F-007 (G1.3) — Cannot export `@build::embed(...)` bytes as `Slice<u8>` from a library module (`E0204`)
- **Severity**: `ugly`
- **Status**: resolved in cairn `e5176310` (`RF1.c`; `ShaderBlob` removed, `shaders/src/lib.cx` exports `pub const ...: Slice<u8>` and `pub fn(): Slice<u8>` directly)
- **Repro**:
  ```crux
  // Either form fails E0204 despite @build::embed having static read-only storage:
  pub const BLOB: Slice<u8> = @build::embed("../out/triangle_vs.dxil"); // E0204: borrowed references cannot be stored in globals
  pub fn blob(): Slice<u8> { return @build::embed("../out/triangle_vs.dxil"); } // E0204: a returned borrow requires a borrowed input
  ```
- **Wanted**: Static-lifetime `Slice<u8>` (or `pub const` / `pub fn(): static Slice<u8>`) so shader and asset packages can export embedded blobs directly as safe `Slice<u8>` without raw pointers.
- **Did instead**: `TEMP WORKAROUND (F-007)` — wrapped `@build::embed` in `pub struct ShaderBlob { ptr: const u8*; byte_len: usize; }` with safe `as_ptr()`, `len()`, `byte_at(i)`, and `as_slice(&self)` accessors.

## F-008 (G1.4) — `crux bind-c` skips C structs with anonymous unions (core D3D12 structs omitted)
- **Severity**: `ugly`
- **Status**: resolved in cairn `e5176310` (`RF1.e`; manual union structs removed from `d3d12_cmd.cx`, native `D3D12_RESOURCE_BARRIER`/`D3D12_TEXTURE_COPY_LOCATION`/`D3D12_ROOT_PARAMETER`/`D3D12_CLEAR_VALUE` bound and used directly)
- **Repro**:
  Running `crux bind-c --com` on Windows SDK `d3d12.h` omits `D3D12_RESOURCE_BARRIER`, `D3D12_TEXTURE_COPY_LOCATION`, `D3D12_ROOT_PARAMETER`, and `D3D12_CLEAR_VALUE` (and widens method parameters like `ResourceBarrier(pBarriers)` and `CopyTextureRegion(pDst, pSrc)` to `(const void*)?`) because each contains an anonymous `union { ... };`.
- **Wanted**: `crux bind-c` should synthesize a named inner `c union` for anonymous C unions so all core D3D12 structs are bound directly with full type safety and clang layout checks.
- **Did instead**: `TEMP WORKAROUND (F-008)` — defined concrete variant `c struct`s (`TransitionBarrier`, `CopyLocationPlaced`, `CopyLocationSubresource`, `RootParamConstants`, `ClearColorValue`) in `samples/triangle/src/d3d12_cmd.cx` with `memory::size_of`/`align_of`/`offset_of` checks verified against clang `d3d12.h`.

## F-009 (G1.4) — `c enum` imported from another module rejected as a `c struct` field (`E0609`)
- **Severity**: `ugly`
- **Status**: resolved in cairn `e5176310` (`RF1.f`; manual `i32` enum-field workaround removed with `F-008` union structs)
- **Repro**:
  ```crux
  // rhift_d3d12::d3d12 defines `pub c enum DXGI_FORMAT: c_int { ... }`.
  pub c struct ClearColorValue {
      pub format: d3d::DXGI_FORMAT; // E0609: has no C layout
      pub color: f32[4];
  }
  ```
- **Wanted**: Any `c enum` (which has an explicit C integer repr) should be accepted in a `c struct` across module boundaries, matching `c struct`s inside the binding module itself.
- **Did instead**: `TEMP WORKAROUND (F-009)` — used `i32` (`c_int`) for the enum fields in `d3d12_cmd.cx` helper structs and converted via `.raw()`.

## F-010 (G1.4) — `memory::zeroed` rejects C out-structs with tail padding (`E0832`)
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.g`; `empty_adapter_desc1()` and single-struct `RawBuf<T>.zeroed(1)` calls replaced with `memory::c_zeroed<T>()`)
- **Repro**:
  ```crux
  // DXGI_ADAPTER_DESC1 has 4 bytes of trailing padding at offset 308:
  var desc = memory::zeroed<d3d::DXGI_ADAPTER_DESC1>(); // E0832: not Plain (padding at offset 308)
  ```
- **Wanted**: A zero-initializing helper for C FFI out-structs with padding (e.g. `memory::c_zeroed<T>()` or `Uninit<T>` out-param support in COM wrappers) so callers don't have to hand-initialize 10+ fields of Win32/DXGI/Vulkan out-structs.
- **Did instead**: `TEMP WORKAROUND (F-010)` — constructed `DXGI_ADAPTER_DESC1` explicitly with zeroed field literals and used heap-zeroed `RawBuf<T>` for Vulkan out-structs.

## F-011 (G1.5) — `memory::transmute<F>` rejects generic type parameter `F` (`E0831`)
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.d`; `load_inst_raw`/`load_dev_raw` + concrete transmutes replaced with generic `load_inst_fn<F>`/`load_dev_fn<F>`)
- **Repro** (6 lines):
  ```crux
  import std::memory;
  fn load<F>(p: extern C fn()): F {
      unsafe { return memory::transmute<F>(p); } // E0831: `F` is not sized here
  }
  ```
- **Wanted**: Generic `load_inst_fn<F>` / `load_dev_fn<F>` wrappers that transmute `PFN_vkVoidFunction` to `F` once monomorphized (size equality checked per instantiation).
- **Did instead**: `TEMP WORKAROUND (F-011)` — returned `vk::PFN_vkVoidFunction` from `load_inst_raw` / `load_dev_raw` and performed `memory::transmute<vk::PFN_vk...>` at each concrete loader call site (`samples/triangle/src/vulkan_loader.cx`).

## F-012 (G1.4/G1.5) — `--release` (`O2`) compile time (~60–90 s) on packages importing large `bind-c` modules
- **Severity**: `ugly`
- **Status**: resolved in cairn `e5176310` (`RF1.m`; O2 now lowers only reached functions — full Windows + Linux `--release` gate including all 4 packages, Slang regen, clang layout parity, and GPU goldens dropped from >90 s per package to 32.8 s end-to-end)
- **Repro**:
  `samples/triangle` imports `rhift_d3d12` (`d3d12.cx`, ~48k lines) and `rhift_vulkan` (`win32.cx`, ~23k lines) while calling < 100 declarations. `crux build` (dev `O0`) takes ~2 s; `crux build --release` (`O2`) takes ~60–90 s.
- **Wanted**: Dead-item pruning before LLVM IR lowering and/or separate per-package compilation units so importing large generated SDK bindings does not blow up release compile times (Rhift S3 budget).
- **Did instead**: Kept full release builds in `tools/check.ps1 -Release` and flagged this as a G2 S3 compile-time budget risk in `rhift-design.md` §7 (`H5-1`).

## F-013 (G1.4/G1.5) — Qualified `c enum` variant cannot chain `.raw()` directly (and C flag bitmasks need manual casts)
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.j`; temporary flag locals dropped across `vulkan_loader.cx` and `vulkan_triangle.cx`, using direct `vk::E.V.raw()` and `(vk::E.A | vk::E.B).raw()`)
- **Repro**:
  ```crux
  // Fails when chained directly on a module-qualified enum variant:
  let f: u32 = vk::VkQueueFlagBits.VK_QUEUE_GRAPHICS_BIT.raw() as u32;
  // Required workaround:
  let gfx = vk::VkQueueFlagBits.VK_QUEUE_GRAPHICS_BIT;
  let f: u32 = gfx.raw() as u32;
  ```
- **Wanted**: Allow chaining `.raw()` (and bitwise `|` on C flag enums / `L-6` native flag sets) directly on qualified enum variants without introducing a temporary local per flag bit.
- **Did instead**: `TEMP WORKAROUND (F-013)` — bound a local variable for every `c enum` variant before calling `.raw()` across `d3d12_cmd.cx`, `d3d12_triangle.cx`, `vulkan_loader.cx`, and `vulkan_triangle.cx`.

## F-014 (G1.5) — `ptr.cast<T>()` rejects `c opaque` pointee types (`E0607`)
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.h`; `memory::transmute` replaced with `.cast<T>()` on `c opaque` handles across `d3d12_triangle.cx`, `vulkan_loader.cx`, and `vulkan_triangle.cx`)
- **Repro**:
  ```crux
  // vk::VkInstance_T and vk::xcb_connection_t are `pub c opaque`.
  let inst = raw_void_ptr.cast<vk::VkInstance_T>(); // E0607: c opaque type has no size or value
  ```
- **Wanted**: `ptr.cast<T>()` should accept `c opaque` pointee types since it only forms `T*` without requiring `size_of<T>()`.
- **Did instead**: `TEMP WORKAROUND (F-014)` — used `memory::transmute<vk::VkInstance>(raw)` and `memory::transmute<vk::xcb_connection_t*>(conn)` (`samples/triangle/src/vulkan_loader.cx`, `vulkan_triangle.cx`).

## F-015 (G1.2–G1.5) — Control-flow & `unsafe` expression nitpicks (`err(_)`, block-arm `match`, statement-only `unsafe`)
- **Severity**: `minor`
- **Status**: closed (by design): `err(_)` wildcard fixed in cairn `3b0c10c2` (adopted across `samples/`); block-arm `match` as a value and expression `unsafe { .. }` rejected by design (cairn `79bc6dda`: implicit tail values go against Crux's explicit-`return` rule).
- **Repro**:
  ```crux
  match res { ok() => {}, err(_) => {} }          // accepted (RF1): currently requires named binder `err(e)`
  let x = match flag { true => { 1 }, false => { 2 } }; // rejected: use expression arms
  let p = unsafe { memory::transmute<Fn>(raw) };  // rejected: use `var p` + unsafe statement block
  ```
- **Wanted**: Support `_` wildcard inside `err(_)` patterns (expression block-arm `match` and expression `unsafe` rejected by design).
- **Did instead**: `TEMP WORKAROUND (F-015)` — used unused named binders (`err(e)` / `err(e2)`) for `err(_)`; kept statement `unsafe` and `var` + `match` per Crux style.

## F-016 (G1.5) — `Slice.from_raw_parts` rejects explicit `<T>` and inline pointer expression (`E0901` / `E0902`)
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.j`; `Slice<u8>.from_raw_parts(...)` with inline pointer expressions now compiles and passes in `d3d12_triangle.cx` and `vulkan_triangle.cx`)
- **Repro**:
  ```crux
  let s = Slice<u8>.from_raw_parts(msg_ptr.cast<u8>(), n);
  // 1) E0901: explicit type arguments are parsed but not checked yet (on `Slice<u8>.from_raw_parts`)
  // 2) E0902: a view without an anchor borrows its pointer; bind the pointer to a local first (D574)
  ```
- **Wanted**: Either accept explicit type arguments on `Slice<T>.from_raw_parts` (consistent with `ArrayList<T>.new()`) or emit a single clear fix-it; allow binding a view from a pointer cast without a mandatory extra local statement.
- **Did instead**: `TEMP WORKAROUND (F-016)` — bound pointer to a local (`let row_ptr = base_u8.add(row_off);`) and called `Slice.from_raw_parts(row_ptr, n)` without `<u8>`.

## F-017 (G1.5) — Method call through raw-pointer dereference fails liveness check (`E0902`)
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.j`; `(*self.ptr).validation_messages.load()` compiles directly without copying `self.ptr` to a local)
- **Repro**:
  ```crux
  // self.ptr: DebugCounters*, field `validation_messages: Atomic<u64>`:
  unsafe { return (*self.ptr).validation_messages.load(); } // E0902: reference liveness could not be established
  ```
- **Wanted**: Dereferencing a raw pointer field on `self` inside `unsafe` should behave identically to copying `self.ptr` into a local first.
- **Did instead**: `TEMP WORKAROUND (F-017)` — copied `let p = self.ptr;` before `unsafe { return (*p).validation_messages.load(); }` (`samples/triangle/src/vulkan_loader.cx`).

## F-018 (G1.5) — C out-params of type `Handle*` (`VkDevice*?`, `void**?`) cannot use a nullable local directly
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.k`, D-C373; `Uninit<Handle>.as_mut_ptr()` + `assume_init()` is the sanctioned out-slot pattern, adopted across `vulkan_triangle.cx`)
- **Repro**:
  ```crux
  // bind-c emits `PFN_vkCreateDevice(..., pDevice: VkDevice*?)` where `VkDevice = VkDevice_T*` (non-null).
  var dev: vk::VkDevice? = null;
  fn_create(phys, &raw ci, null, &raw mut dev); // E0102: expected VkDevice_T**, found (VkDevice_T*?)*
  ```
- **Wanted**: Ergonomic `Uninit<T>` out-param support (`H2-2`) or `out_slot` helper in std so callers don't declare `var slot: void*? = null; (&raw mut slot).cast<vk::VkDevice>()` and transmute back at every Vulkan/C creation call.
- **Did instead**: `TEMP WORKAROUND (F-018)` — used `var slot: void*? = null;` + `(&raw mut slot).cast<vk::Vk...>()` + `memory::transmute` (`samples/triangle/src/vulkan_triangle.cx`).

## F-019 (G1.1) — `crux bind-c` `.bind-c.toml` manifest embeds ephemeral temp-directory `key` hash
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`_strip_manifest_key_line` removed; `.bind-c.toml` regen is now byte-identical)
- **Repro**:
  Running `crux bind-c` against identical SDK headers via two different temp umbrella paths emits byte-identical `.cx` files, but `.bind-c.toml`'s `key = "<sha256>"` differs because the umbrella header path is hashed into `key`.
- **Wanted**: Manifest `key` should either hash header contents (independent of temporary staging path) or separate content digest from local cache key so regeneration `--check` diffs work cleanly out of the box.
- **Did instead**: `TEMP WORKAROUND (F-019)` — `tools/gen-bindings.py` verifies `.cx` byte-for-byte and strips only the `key = "..."` line when diffing `.bind-c.toml`.

## F-020 (G1.2/G1.5) — No `Box<T>` (heap-pinned single value) or RAII zeroed C-buffer in `std`
- **Severity**: `ugly`
- **Status**: resolved in cairn `e5176310` (`RF1.m`; `Box<T>` rejected in favor of `own T` + `try new` + `&raw mut *owner` and `ArrayList.try_resize_zeroed`; deleted `RawBuf<T>`, `DebugCountersBox`, and manual `WinState*` alloc/free)
- **Repro**:
  C callbacks (`Win32 GWLP_USERDATA`, `VkDebugUtilsMessengerCreateInfoEXT.pUserData`) require a fallible heap-pinned struct with a stable raw address, and Vulkan/Win32 queries (`VkPhysicalDeviceProperties`, `VkExtensionProperties[N]`) require an RAII zeroed heap buffer.
- **Wanted**: Fallible / allocator-taking `new` with stable raw address for C `pUserData`, plus a zeroed heap buffer for C out-arrays.
- **Did instead**: `TEMP WORKAROUND (F-020)` — kept raw `alloc`/`free` wrappers only where fallible pinned C addresses or zeroed C out-arrays are required (`WinState*` in `win32_window.cx`, `DebugCountersBox` and `RawBuf<T>` in `vulkan_loader.cx`).

## F-021 (G1.5) — `std::ffi::CStr` has no safe inbound C-string constructors (`from_ptr` / `from_ptr_bounded`)
- **Severity**: `ugly`
- **Status**: resolved in cairn `e5176310` (`RF1.m`; deleted `cstr_eq_bounded`, `cstr_eq_cstr_bounded`, and manual ASCII sanitizer in favor of `CStr.from_ptr_bounded`, `CStr.eq`, and `CStr.to_ascii_lossy`)
- **Repro**:
  `std::ffi::CStr` / `CString` currently cover passing strings *to* C (`from_bytes_with_nul_unchecked`, `.ptr()`), but offer no safe way to read NUL-terminated C strings *back* from C structs/callbacks (`VkLayerProperties.layerName: c_char[256]`, `VkDebugUtilsMessengerCallbackDataEXT.pMessage: (const c_char*)?`).
- **Wanted**: `unsafe CStr.from_ptr_bounded(ptr: const c_char*, max_len: usize): CStr?` (plus bounded equality and lossy/ASCII conversion helpers) in `std::ffi`.
- **Did instead**: `TEMP WORKAROUND (F-021)` — hand-wrote `cstr_eq_bounded`, `cstr_eq_cstr_bounded`, and a 1024-byte stack ASCII sanitizer in `samples/triangle/src/vulkan_loader.cx`.

## F-022 (G1.2–G1.5) — No `Option`/`Result` error-mapping combinators (`ok_or`, `map_err`)
- **Severity**: `ugly`
- **Status**: resolved in cairn `e5176310` (`RF1.m`; `Option.ok_or` landed and replaced `unwrap_ptr`/`unwrap_conn`/`unwrap_const_ptr` in `win32_window.cx` and `xcb_window.cx`; `Result.map_err` remains rejected in favor of `wraps`)
- **Repro**:
  ```crux
  // `Result` mapping now uses `wraps`:
  enum VkError { alloc wraps AllocError, ... }
  try list.try_reserve(n);
  // Nullable pointer -> Result still needs a helper until Option.ok_or lands:
  let h = try unwrap_ptr<void>(get_mod(null), WindowError.window_create_failed);
  ```
- **Wanted**: `Option.ok_or(err)` (`Result.map_err` rejected in favor of `wraps`).
- **Did instead**: Refactored `WindowError` and `VkError` to use `alloc wraps AllocError` + `try`; kept `TEMP WORKAROUND (F-022)` `unwrap_ptr` in `win32_window.cx` / `xcb_window.cx` until `Option.ok_or` lands.

## F-023 (G1.4/G1.5) — Bulk slice/list copy and fill helpers (`copy_from`, `fill`, `extend_from_slice`, `try_extend_from_slice`)
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.m`; method forms `ArrayList.extend_from_slice`, `ArrayList.try_extend_from_slice`, `ArrayList.try_resize_zeroed`, and `SliceMut.copy_from`/`fill` landed and adopted across `golden.cx`, `d3d12_triangle.cx`, and `vulkan_triangle.cx`)
- **Repro**:
  Free functions already existed in `std::slice` and `std::collection` (listed in `docs/std-index.md`); method forms on `ArrayList` / `SliceMut` and `try_resize_zeroed` are coming in RF1.
- **Wanted**: Method forms on `ArrayList` / `SliceMut` and `try_resize_zeroed`.
- **Did instead**: Replaced all byte-by-byte copy/zero/compare loops with `memory::set_bytes`, `std::collection::extend_from_slice`, `std::collection::try_extend_from_slice`, and `Slice.eq`.

## F-024 (G1.2–G1.5) — Integer parsing (`parse_u32`) and formatted `io::println`/`eprintln`
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.m`; `io::println`/`eprintln($"...")` existed and `StringView.parse<u32>()` replaced `parse_u32` in `samples/triangle/src/main.cx`)
- **Repro**:
  Formatted `io::eprintln($"HRESULT=0x{code as u32:08X}")` already exists without heap allocation. Overflow-checked integer parsing (`parse_u32`) does not exist in `std` yet.
- **Wanted**: Overflow-checked `parse_u32` / `parse_i64` (etc.) on `StringView`.
- **Did instead**: Adopted `io::println($"...")` / `io::eprintln($"...")` in `main.cx`; kept `TEMP WORKAROUND (F-024)` `parse_u32` in `main.cx`.

## F-025 (G1.3/G1.5) — No explicit endian byte helpers (`u32.from_le_bytes` / `to_le_bytes`)
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.m`; `std::math` `u32.from_le_bytes` replaced manual byte shifts in `shaders/src/lib.cx` and `samples/triangle/src/vulkan_triangle.cx`)
- **Repro**:
  ```crux
  // Repeated when decoding SPIR-V / DXBC headers and aligned u32 shader words:
  let w = (b0 as u32) | ((b1 as u32) << 8) | ((b2 as u32) << 16) | ((b3 as u32) << 24);
  ```
- **Wanted**: Explicit `from_le_bytes` / `to_le_bytes` / `from_be_bytes` / `to_be_bytes` on fixed-width integers (clearer and endian-safe compared to native-endian `memory::read_from<u32>`).
- **Did instead**: `TEMP WORKAROUND (F-025)` — hand-shifted bytes into `u32` in `shaders/src/lib.cx` and `samples/triangle/src/vulkan_triangle.cx`.

## F-026 (G1.5) — `crux bind-c` emits platform-varying `c_ulong`/`c_ulonglong` for 64-bit Vulkan constants instead of `u64`
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.l`; `bind-c` emits `u64` for 64-bit Vulkan constants on both Windows and Linux, `as u64` casts dropped in `vulkan_triangle.cx`)
- **Repro**:
  In `bindings/vulkan/src/win32.cx:21316`, `VK_PIPELINE_STAGE_2_NONE` (and `VK_ACCESS_2_*`, `VK_WHOLE_SIZE`) is emitted as `pub const ...: c_ulonglong`, while in `bindings/vulkan/src/linux.cx:21096` it is `pub const ...: c_ulong`, whereas `VkImageMemoryBarrier2.srcStageMask` has type `VkPipelineStageFlags2` (`u64`).
- **Wanted**: `bind-c` should emit fixed-width `u64` (matching `VkFlags64` / `uint64_t`) for 64-bit Vulkan macro constants so cross-platform code can pass them directly without `as u64` casts on every barrier.
- **Did instead**: `TEMP WORKAROUND (F-026)` — appended `as u64` to every `VK_PIPELINE_STAGE_2_*`, `VK_ACCESS_2_*`, and `VK_WHOLE_SIZE` use in `samples/triangle/src/vulkan_triangle.cx`.

## F-027 (G1.4) — Pointer-to-pointer `const` mismatch (`T**` vs `const T**`) requires alias + `transmute` at C/COM calls
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.m`; `bind-c` now emits `(const (ID3D12CommandList*)*)?` matching `ID3D12CommandList* const*`, `CmdListConstPtrPtr` transmute removed; `T** -> const T**` remains rejected as unsound)
- **Repro**:
  ```crux
  // ID3D12CommandQueue.ExecuteCommandLists expects `(const ID3D12CommandList**)?`:
  let lists: (d3d::ID3D12CommandList*)[1] = [raw_list];
  queue.get().ExecuteCommandLists(1, &raw lists[0]); // type mismatch: T** vs const T**
  ```
- **Wanted**: `bind-c` to emit `T* const*` matching `ID3D12CommandList* const*` in `d3d12.h`, with safe `T**` -> `T* const*` coercion.
- **Did instead**: `TEMP WORKAROUND (F-027)` — declared `type CmdListConstPtrPtr = const d3d::ID3D12CommandList**;` and called `memory::transmute<CmdListConstPtrPtr>(&raw lists[0])` (`samples/triangle/src/d3d12_cmd.cx:102,557`).

## F-028 (G1.2) — No `Atomic` function-pointer or `OnceCell` for runtime-loaded DLL symbols in C callbacks
- **Severity**: `minor`
- **Status**: resolved in cairn `e5176310` (`RF1.m`; `Atomic<extern C fn(...)?>` and `std::sync::Once<T>` work directly; replaced `Atomic<usize>` + function-pointer transmutes in `samples/common/src/win32_window.cx`)
- **Repro**:
  A Win32 `export C fn sample_wnd_proc(...)` callback cannot capture `std::dylib::Library` symbols (`DefWindowProcW`, `GetWindowLongPtrW`, `SetWindowLongPtrW`), and `std::atomic::Atomic<T>` only supports integers — not `extern C fn(...)` pointers or a lazy `OnceCell`.
- **Wanted**: `AtomicPtr` / `Atomic<extern C fn(...)?>` or `std::sync::OnceCell<T>` so C callbacks can read runtime-loaded DLL function tables without transmuting function pointers through `usize`.
- **Did instead**: `TEMP WORKAROUND (F-028)` — stored raw function pointers in `static Atomic<usize>` and `memory::transmute`d to/from `usize` on every store and message dispatch (`samples/common/src/win32_window.cx:140-144,186,196,220,347-349`).

## F-029 (G2.0) — `crux bind-c --com` does not propagate D-C360 `[[address]]` / raw-pointer taint through synthesized anonymous inner `c union`s
- **Severity**: `ugly`
- **Status**: resolved in cairn `d4207446` (`RF2.d.4` `e1cd1f8b`; removed manual `[[address]]` union entries from `bindings/com-overlay.toml`, `GetRaytracingAccelerationStructurePrebuildInfo` and `SetProgram` remain `pub unsafe fn`)
- **Repro**:
  Regenerating `bindings/d3d12/src/d3d12.cx` with `RF1.e` binds `D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS` (containing synthesized `c union D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS_0` with `InstanceDescs: D3D12_GPU_VIRTUAL_ADDRESS` and raw pointers `pGeometryDescs`) and `D3D12_SET_PROGRAM_DESC` (containing `D3D12_SET_PROGRAM_DESC_0` with `D3D12_GPU_VIRTUAL_ADDRESS_RANGE`). `bind-c --com` emits `ID3D12Device5..14.GetRaytracingAccelerationStructurePrebuildInfo` and `ID3D12GraphicsCommandList10.SetProgram` as safe `pub fn` instead of `pub unsafe fn`, violating D-C360.
- **Wanted**: `bind-c --com` transitive D-C360 taint analysis should traverse `c union` members (including synthesized anonymous inner unions) just like `c struct` fields.
- **Did instead**: `TEMP WORKAROUND (F-029)` — added `D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS` and `D3D12_SET_PROGRAM_DESC` to `[[address]]` in `bindings/com-overlay.toml`.

## F-030 (G2.1) — Generic `struct` fields and methods fail cross-module LLVM lowering with associated types (`B.Device` -> `E9000`)
- **Severity**: `ugly`
- **Status**: resolved in cairn `a97fc7f1` (cross-module instance field projection now runs after all conformances register; combined with `F-045`/`F-047`/`F-048`/`F-049`, `RawInstance`..`RawCommandList` are deleted and replaced by 6 `Backend` associated types in `src/hal/backend.cx`)
- **Repro**:
  ```crux
  // src/core.cx (library module)
  module core;
  pub interface Backend { type Device; fn make(): Self.Device; }
  pub struct NullDevice { pub x: u32; }
  pub struct Null impl Backend {}
  type Null.Device = NullDevice;
  pub fn Null.make(): NullDevice { return NullDevice { x: 42 }; }
  pub struct Core<B: Backend> { raw: B.Device; }
  pub struct Dev<B: Backend> { pub core: Core<B>; }
  pub fn Dev.open(): Dev<B> { return Dev<B> { core: Core<B> { raw: B.make() } }; }
  // src/main.cx (downstream module -> E9000: unsupported type reached LLVM lowering)
  module main;
  import core::Null; import core::Dev; import core::Core;
  fn inspect(c: &Core<Null>): u32 { discard c; return 42; }
  fn main(): i32 { let d = Dev<Null>.open(); return (inspect(&d.core) - 42) as i32; }
  ```
- **Wanted**: Cross-module monomorphization and LLVM lowering should resolve nested generic structs whose inner fields hold `B.AssocType` cleanly (including passing `&Core<Null>` across module boundaries). Also see `F-045`.
- **Did instead**: `TEMP WORKAROUND (F-030)` — `hal::backend` keeps typed 8-byte opaque wrapper structs (`RawInstance`, `RawDevice`, `RawQueue`, `RawSwapchain`, `RawCommandPool`, `RawCommandList`) backed by `box_raw<T>` / `unbox_raw<T>` inside `hal::*`.

## F-031 (G2.1) — Static method call (`Alias.empty()`) and 3+ chained `|` flag literals fail on a `type` alias to `Flags<E>` (`E0110`/`E0102`)
- **Severity**: `minor`
- **Status**: partially resolved in cairn `7161e9c2` (3+ chained `.a | .b | .c` fixed and workarounds dropped in `src/types.cx` and `src/hal/null_backend.cx`; row kept open because `FeatureSet.empty()` in a module importing only the alias still hits `E0100` unless `import std::flags::Flags;` is also present)
- **Repro**:
  ```crux
  module sub;
  import std::flags::Flags;
  enum Feature { depth, compute, timeline }
  pub type FeatureSet = Flags<Feature>;
  fn t0(): FeatureSet {
      return .depth | .compute | .timeline; // works in cairn 7161e9c2
  }
  // In a downstream module importing only `FeatureSet` (without `import std::flags::Flags`):
  // let f = FeatureSet.empty(); // E0100: requires `import std::flags::Flags`
  ```
- **Wanted**: `FeatureSet.empty()` should work in downstream modules importing only `FeatureSet` (without also importing `std::flags::Flags`).
- **Did instead**: Dropped the 3+ chained `|` workarounds in `src/types.cx` (`feature_set_t0`) and `src/hal/null_backend.cx`; kept `import std::flags::Flags;` in any file calling `FeatureSet.empty()`.

## F-032: `bind-c --com` swallows positive non-error `HRESULT` status codes (G2.2)
- **Status**: resolved in cairn `d4207446` (`RF2.d.4` `74b2ef4c`; added `[[status]]` entries for `IDXGISwapChain.Present` and `IDXGISwapChain1.Present1` in `bindings/com-overlay.toml` and replaced `dxgi_present_raw`/`dxgi_present1_raw` in `src/hal/d3d12.cx`)
- **Severity**: ugly
- **Symptom**: Generated COM wrappers for `HRESULT`-returning methods like `IDXGISwapChain3.Present` call `com::require(hr)` and return `Result<void, HResult>`, discarding positive success status codes such as `DXGI_STATUS_OCCLUDED` (`0x087A0001`), `DXGI_STATUS_MODE_CHANGED` (`0x087A0007`), or `S_FALSE` (`1`). Because `lpVtbl` on the sealed COM interface struct is private, callers cannot distinguish `S_OK` from `DXGI_STATUS_OCCLUDED` through the generated wrapper.
- **Minimal repro**:
  ```crux
  // `DXGI_STATUS_OCCLUDED` (0x087A0001 > 0) returns `ok()`, indistinguishable from S_OK:
  try swapchain.get().Present(0, DXGI_PRESENT_TEST);
  ```
- **Workaround**: `TEMP WORKAROUND (F-032)` in `src/hal/d3d12.cx` (`dxgi_present_raw`): read the vtable pointer from `sc.as_raw().cast<const d3d::IDXGISwapChain3Vtbl*>()` and invoke `((*vtbl).Present)(raw_sc, sync_interval, flags)` directly to inspect the raw `i32` HRESULT.
- **What Crux should do**: Either return `Result<com::HResult, com::HResult>` / `com::HResult` for methods annotated with positive status codes in the COM overlay (e.g. `status = true`), or provide a `Present_raw` / `com::status(hr)` option in `bind-c --com`.

## F-033 (G2.3): Compiler ICE `no leaves for [16 x i8]` passing struct containing `c union` by value
- **Status**: resolved in cairn `d4207446` (`RF2.d.1` `f53d83d4`, `RF2.d.4` `c6782901`; `D3d12.cmd_barriers` and `cmd_aliasing_barriers` now batch `D3D12_RESOURCE_BARRIER` by value in `ArrayList<d3d::D3D12_RESOURCE_BARRIER>`)
- **Severity**: blocker (worked around by avoiding by-value pass)
- **Symptom**: Passing a `<= 32`-byte C struct that contains a `c union` (such as `D3D12_RESOURCE_BARRIER` from `bind-c`) by value into a generic method like `ArrayList<D3D12_RESOURCE_BARRIER>.push_within_capacity(barrier)` crashes `cruxc` with `E9000: internal error: IR type mismatch: no leaves for [16 x i8]` (`lowering/abi.cpp:12` / `builder.cpp:561`). The ABI classifier appears to treat `c union` payload arrays (`[N x i8]`) as `Passing::Direct` instead of `Passing::Indirect`.
- **Minimal repro** (<= 15 lines):
```crux
c union Inner { a: u64; b: u64; }
c struct Outer { kind: u32; flags: u32; inner: Inner; }
fn take(x: Outer) { discard x; }
fn main() {
    var x: Outer = std::memory::c_zeroed<Outer>();
    take(x); // ICE: E9000: IR type mismatch: no leaves for [8 x i8]
}
```
- **Workaround** (`TEMP WORKAROUND (F-033)` in `src/hal/d3d12.cx`): Batch `D3D12_RESOURCE_BARRIER` into a fixed stack array (`var batch: d3d::D3D12_RESOURCE_BARRIER[16]`) and write fields in place rather than passing `D3D12_RESOURCE_BARRIER` by value into `ArrayList`.
- **What Crux should do**: Have `contains_array()` / `Passing` classification inspect `c union` IR representations (or lower `[N x i8]` leaves) so structs containing `c union` can be passed by value and stored in `ArrayList<T>`.

## F-034 (G2.3): `Struct { .. }` lowers defaulted enum fields to `0xFFFFFFFF` (-1)
- **Status**: resolved in cairn d4207446 (dropped the 8 `TEMP WORKAROUND (F-034)` `.defaults()` constructors from `src/types.cx` and switched all callers to `Struct { .. }` including cross-package and `--release`)
- **Severity**: blocker (silent memory corruption / SIGSEGV in match jump table, also fails under `--release`)
- **Symptom**: When a struct defines an enum field default (either `.variant` or `Enum.variant`, e.g., `pub struct TextureViewDesc { pub format: Format = Format.unknown; pub base_mip: u32 = 0; pub mip_count: u32 = 1; }` or `pub struct InstanceDesc { pub debug: DebugLevel = DebugLevel.off; ... }`), instantiating `Struct { .. }` emits `movl $0xffffffff` (`-1`) for the defaulted enum field instead of the variant discriminant (`0`), while integer/bool defaults initialize correctly. This occurs both across packages (`tests/`) and in the same module (caught under `--release` in `types::flags_and_defaults_work`). Matching on the corrupted enum value jumps off the end of the switch table and SIGSEGVs / ACCESS_VIOLATIONs on both Windows and Linux.
- **Minimal repro** (<= 15 lines):
```crux
// In library package `mylib`:
pub enum Format { unknown, rgba8 }
pub struct ViewDesc { pub format: Format = Format.unknown; pub mip: u32 = 1; }
pub fn check(d: ViewDesc): u32 { return match d.format { .unknown => 0, .rgba8 => 1, }; }

// In integration test (`tests/t.cx`):
import mylib;
fn main(): i32 {
    let d = mylib::ViewDesc { .. }; // d.format == 0xFFFFFFFF (-1) -> SIGSEGV in check(d)!
    return mylib::check(d) as i32;
}
```
- **Workaround** (`TEMP WORKAROUND (F-034)` in `src/types.cx` & tests): Provide same-package `.defaults()` constructors (`TextureViewDesc.defaults()`, `SamplerDesc.defaults()`, `BlendState.defaults()`, `DepthStencilState.defaults()`) and pass enum fields explicitly from downstream packages instead of relying on cross-package `..` for enum fields.
- **What Crux should do**: Serialize/resolve enum variant discriminants properly in cross-package struct field default metadata (and never silently lower an unresolved default to `-1`).

## F-035 (G2.4): `E0901: function pointer types over generic parameters are not implemented`
- **Status**: resolved in cairn `71dfcb39` / `255f9dc9` (deleted `PassOps` and thunk wrappers in `src/graph.cx`; `FrameGraph<B>`, `GraphRenderPass<B>`, `GraphComputePass<B>`, `GraphCommandPass<B>`, and `RenderPassFn<B>`/`ComputePassFn<B>`/`CommandPassFn<B>` are now generic over `B: Backend`)
- **Severity**: ugly (worked around via non-generic callback adapter)
- **Symptom**:
  1. `pub type GraphPassFn<B: Backend> = &Fn(&mut GraphPass<B>, &Resolved);` fails with `E0901: bounds on generic alias parameters are not checked yet` (and removing `: Backend` fails `E0414`).
  2. Even without the alias, instantiating `ArenaList<&Fn(&mut Pass<T>)>.new(arena)` inside a generic `ref struct Graph<T: Tag>` crashes `cruxc` during monomorphization with `E9000: internal error: IR type mismatch: call @...ArenaList.new... sret: expected ArenaList<&Fn(&mut Pass<A>)>, got ArenaList<&Fn(&mut Pass<T>)>`.
- **Minimal repro** (<= 15 lines):
```crux
import std::memory::AllocRef;
import std::memory::arena::{Arena, ArenaList};
interface Tag { fn id(): u32; }
struct A impl Tag {}
fn A.id(): u32 { return 1; }
struct Pass<T: Tag> { val: u32; }
ref struct Graph<T: Tag> { cbs: ArenaList<&Fn(&mut Pass<T>)>; }
fn Graph.begin(arena: &Arena): Graph<T> from arena {
    let cbs: ArenaList<&Fn(&mut Pass<T>)> = ArenaList.new(arena);
    return Graph<T> { cbs: cbs };
}
fn main(): i32 {
    var arena = Arena.new(AllocRef.heap());
    let g = Graph<A>.begin(&arena); // E9000: ArenaList<&Fn(&mut Pass<T>)> != <&Fn(&mut Pass<A>)>
    discard move g;
    return 0;
}
```
- **Workaround** (`TEMP WORKAROUND (F-035)` in `src/graph.cx`): Make `FrameGraph` non-generic with non-generic pass handles (`GraphRenderPass` / `GraphComputePass` / `GraphCommandPass`) backed by stack-bound `PassOps` function-pointer thunks monomorphized once inside `FrameGraph.execute<B>`.
- **What Crux should do**: Check bounds on generic type alias parameters AND substitute generic type parameters inside nested `&Fn(...)` / `fn(...)` signatures when monomorphizing generic structs and methods.

## F-036 (G2.4): Generic mangling hash collision between two distinct `ArenaList<&Fn(...)>` instantiations
- **Status**: resolved in cairn d4207446 (split unified `GraphPass` into `GraphRenderPass`, `GraphComputePass`, and `GraphCommandPass` with three separate `ArenaList<RenderPassFn>`, `ArenaList<ComputePassFn>`, `ArenaList<CommandPassFn>` fields on `FrameGraph`)
- **Severity**: blocker (ICE E9000 when a module instantiates `ArenaList` with two different `&Fn(...)` signatures)
- **Symptom**: Instantiating `ArenaList<&Fn(&mut A)>` and `ArenaList<&Fn(&mut B)>` in the same module crashes `cruxc` with `E9000: internal error: IR type mismatch: call @crux_fn_std.memory.arena$ArenaList.new$g<same-hash> sret: expected ArenaList<&Fn(&mut A)>, got ArenaList<&Fn(&mut B)>`. Both `&Fn(...)` parameter types hash to the exact same generic specialization symbol hash.
- **Minimal repro** (<= 15 lines):
```crux
import std::memory::AllocRef;
import std::memory::arena::Arena;
import std::memory::arena::ArenaList;
struct A { x: u32; }
struct B { y: u32; }
fn main(): i32 {
    let arena = Arena.new(AllocRef.heap());
    var la = ArenaList<&Fn(&mut A)>.new(&arena);
    var lb = ArenaList<&Fn(&mut B)>.new(&arena); // ICE E9000: same mangled hash as la!
    return (la.len() + lb.len()) as i32;
}
```
- **Workaround** (`TEMP WORKAROUND (F-036)` in `src/graph.cx`): Unify render and command pass callbacks into a single `GraphPassFn = &Fn(&mut GraphPass, &Resolved)` so `FrameGraph` instantiates only one `ArenaList<&Fn(...)>` specialization.
- **What Crux should do**: Include the full parameter and return types of `Fn`/`FnMut`/`FnOnce` trait-object types in generic specialization mangling hashes.

## F-037 (G4): `ArrayList<T>` and `std::memory::replace<T>` do not admit `<linear T>`
- **Status**: resolved in cairn `d4207446` + `1f4e4ad1` + `8f2fe849` (closed fully: `ArrayList<linear T>` + `memory::replace<linear T>` + `Mutex<linear T>` / `AtomicShared<linear T>` + `drop fn` optional-linear slots work; deleted all `Raw*Parts` and `into_raw_parts`/`from_raw_parts` helpers from `src/core.cx`, `src/lib.cx`, and `capi/src/generic_state.cx`)
- **Severity**: ugly
- **Symptom**: Attempting to store a `linear struct` (or `T?` wrapping a `linear struct`) inside `ArrayList<Slot>` or move it out with `std::memory::replace(&mut slot.item, null)` fails with `E0102: type ... is linear, but 'T' in 'len' / 'replace' does not admit linear types (declare <linear T>)`.
- **Minimal repro**:
  ```crux
  linear struct Token { id: u32; }
  struct Slot { item: Token?; }
  fn take(s: &mut Slot): Token? { return memory::replace(&mut s.item, null); } // E0102
  ```
- **Workaround** (`TEMP WORKAROUND (F-037)` in `src/core.cx` + `capi/src/generic_state.cx`): Added non-linear `Raw*Parts` structs with `into_raw_parts` / `unsafe fn from_raw_parts` on linear resource tokens (`Buffer`, `Texture`, `TextureView`, `Sampler`, `GraphicsPipeline`, `CommandList<B>`) so handle-table slots store `Raw*Parts?` and reconstruct the linear owners when calling core or retiring.
- **What Crux should do**: Add `<linear T>` support to `std::memory::replace` / `swap` and container queries (`ArrayList.len`, indexing, `Store<T>` handle tables per spec §6).

## F-038 (G4): Internal `export C fn` C callbacks in dependency packages leak into `--emit-header` and DLL exports
- **Status**: resolved in cairn d4207446 (`rhift_core_vk_debug_cb` changed to private `extern C fn` with native Vulkan parameter/return types; zero Vulkan types or `rhift_core_vk_debug_cb` in `capi/include/rhift.h`)
- **Severity**: ugly
- **Symptom**: In Crux, defining a C-ABI callback function to pass to a C library (e.g. Vulkan's `PFN_vkDebugUtilsMessengerCallbackEXT` in `rhift::hal::vulkan`) requires `export C fn`. When a downstream `[lib]` package (`rhift_capi`) builds with `header = "include/rhift.h"`, `cruxc` exports every `export C fn` across all transitive dependencies into the DLL/.so and emits all parameter/return types into `rhift.h` — pulling 1,600 lines of `VkStructureType`, `VkObjectType`, and `VkDebugUtils*` into `rhift.h` (which collides if a C/C++ host also includes `<vulkan/vulkan.h>`).
- **Minimal repro**:
  ```crux
  // In dependency crate `dep`:
  export C fn internal_cb(data: const VkStruct*): u32 { return 0; }
  // In `[lib] header = "api.h"` root crate depending on `dep`:
  export C fn my_api(): u32 { return 1; }
  // Generated `api.h` includes `VkStruct` and `internal_cb`.
  ```
- **Workaround** (`TEMP WORKAROUND (F-038)` in `src/hal/vulkan.cx`): Changed `rhift_core_vk_debug_cb` signature to take `u32` and `(const void*)?` (atomic counter only, zero stdlib I/O, verified by `--deny-panic-from`) so zero Vulkan C types leak into `capi/include/rhift.h`.
- **What Crux should do**: Support private C-calling-convention functions (e.g. `extern C fn name(...) { ... }` without `export`, or restrict DLL export / `--emit-header` to `pub export C fn` in the `[lib]` package).

## F-039 (G4): `cruxc --emit-header` emits unguarded target-specific `RHIFT_API` macro
- **Status**: resolved in cairn d4207446 (`cruxc --emit-header` now guards `RHIFT_API` with `#if defined(_WIN32)` / `#elif defined(__GNUC__)`; un-ignored and committed `capi/include/rhift.h`)
- **Severity**: minor
- **Symptom**: Building a `[lib] kind = "shared"` package with `header = "include/rhift.h"` emits `#define RHIFT_API __declspec(dllimport)` on Windows and `#define RHIFT_API` on Linux, without `#if defined(_WIN32)`. In a cross-platform repo/worktree (Windows + WSL Linux), running the Linux build overwrites `include/rhift.h` with a header that lacks `dllimport` for Windows hosts, and vice versa.
- **Minimal repro**:
  ```toml
  # capi/crux.toml
  [lib]
  kind = "shared"
  name = "rhift"
  header = "include/rhift.h"
  # Windows emits `#define RHIFT_API __declspec(dllimport)`; Linux emits `#define RHIFT_API`
  ```
- **Workaround** (`TEMP WORKAROUND (F-039)` in `.gitignore`): `capi/include/rhift.h` is gitignored and regenerated per platform by `crux build` before compiling host tests.
- **What Crux should do**: Guard the generated shared-library import macro with `#if defined(_WIN32)` / `#else` so the emitted C11 header is byte-identical and portable across Windows and Linux.

## F-040 (G4): `crux` package tool does not expose `--deny-panic-from` / `--panic-allowlist` (and constant shifts < bitwidth emit pre-LLVM `P0003`)
- **Status**: resolved in cairn `d4207446` + `1183e8aa` (closed fully now that `F-043` landed: `capi/crux.toml` uses native `[lib] deny-panic-from` + `panic-allowlist = "panic-allowlist.txt"`, constant-shift `P0003` and masked nibble cast `P0004` bounds fold, and `rhift_capi::types::decode_handle` was dropped from `capi/panic-allowlist.txt`)
- **Severity**: ugly
- **Symptom**: `crux check` / `crux build` has no `--deny-panic-from` or `--panic-allowlist` CLI flag (nor `[lib]` manifest field), so verifying a multi-package `[lib]` crate (`rhift_capi` depending on `rhift`, `rhift_vulkan`, `rhift_d3d12`) requires constructing a schema-2 `--source-plan` TOML and invoking `cruxc check` directly. Additionally, constant shifts like `raw >> 60` on a `u64` still emit a pre-LLVM `crux_panic (P0003)` shift-count check that triggers `--deny-panic-from`, and `--panic-allowlist` fails with `E0005` on OS-gated symbols that only exist on one OS.
- **Minimal repro**:
```crux
// In a [lib] package with a path dependency:
export C fn unpack(raw: u64): u8 { return ((raw >> 60) & 0xF) as u8; }
// 1) `crux check --deny-panic-from=unpack` -> PKG0001: unknown option
// 2) `cruxc check src/lib.cx --deny-panic-from=unpack` -> E0613: unpack -> crux_panic (P0003)
```
- **Workaround** (`TEMP WORKAROUND (F-040)` in `tools/check-capi-panic.py`): Synthesizes a temporary schema-2 `--source-plan` and invokes `cruxc check capi/src/lib.cx --unsafe-checks=off --deny-panic-from=<all 45 export C symbols>` with platform-specific `capi/panic-allowlist-{windows,linux}.txt` files wired into `tools/check.ps1` and `tools/check-linux.sh`.
- **What Crux should do**: Support `deny-panic-from` / `panic-allowlist` in `crux check/build` (or `[lib]` in `crux.toml`), fold constant shift-count checks (`literal < bitwidth`) before IR emission, and allow `@target::os(...)` guards or optional entries in panic allowlists.

## F-041 (Step 4): `T? = null` field default on a struct fails with `E0901` when `T` is a struct
- **Status**: resolved in cairn `d4207446` (`RF2.d.2` slice 1; deleted `OptionalResourceKey`, using `ResourceKey? = null` directly on `GraphicsPipelineDesc`, `ComputePipelineDesc`, `ColorAttachment`, `BlasTriangleGeometry`)
- **Severity**: ugly
- **Symptom**: Declaring an optional struct field with a `null` default (e.g. `pub resolve_target: ResourceKey? = null;` or `pub cache: ResourceKey? = null;`) fails with `E0901: constant requires a scalar constant expression; composite constants are not implemented`, even though `pub s: SubStruct = SubStruct { .. };` works for non-optional struct defaults.
- **Minimal repro**:
```crux
struct Key { id: u64; slot: u32; }
struct Desc {
    target: Key? = null; // E0901: constant requires a scalar constant expression
}
```
- **Workaround** (`TEMP WORKAROUND (F-041)` in `src/types.cx`): Introduced `OptionalResourceKey { has_key: bool = false; device_id: u64 = 0; slot: u32 = 0; generation: u32 = 0; }` with `= OptionalResourceKey { .. }` default and `.some(k)` / `.none()` / `.as_key(): ResourceKey?` helpers.
- **What Crux should do**: Support `null` as a constant default initializer for `T?` fields regardless of whether `T` is a scalar or composite struct.

## F-042 (Ptah P3): Referencing a cross-package `pub const` of fixed-array float type (`f32[4]`) triggers `E9000` IR type mismatch
- **Status**: resolved in cairn `d4207446` (`RF2.d.1`; replaced `clear_color_unspecified()` with `pub const CLEAR_COLOR_UNSPECIFIED: f32[4]`, verified cross-package from `tests/ptah_p3_polish.cx`)
- **Severity**: ugly
- **Symptom**: Exporting `pub const CLEAR_COLOR_UNSPECIFIED: f32[4] = [-1.0, -1.0, -1.0, -1.0];` from a library package (`rhift`) and referencing it as a value from an integration test or downstream package fails during codegen with `error E9000: internal error: IR type mismatch: initializer: expected an integer type, got [4 x float]`. Using the same array literal directly as a struct field default (`pub clear_color: f32[4] = [-1.0, -1.0, -1.0, -1.0];`) works fine.
- **Minimal repro**:
```crux
// In library package `rhift`:
pub const CLEAR_COLOR_UNSPECIFIED: f32[4] = [-1.0, -1.0, -1.0, -1.0];

// In tests/foo.cx:
import rhift::CLEAR_COLOR_UNSPECIFIED;
fn f() { let c = CLEAR_COLOR_UNSPECIFIED; } // E9000: IR type mismatch: initializer: expected an integer type, got [4 x float]
```
- **Workaround** (`src/types.cx`): Exposed `pub fn clear_color_unspecified(): f32[4]` instead of a cross-package `pub const f32[4]`.
- **What Crux should do**: Lower cross-package fixed-array float constants (`f32[N]`, `f64[N]`) with the matching LLVM array-of-float initializer type instead of assuming an integer initializer.

## F-043 (2026-11 Adoption): `crux` `[lib] deny-panic-from` + `panic-allowlist` blocked by dev `P0008` and multi-CGU `E0005`/unmatched `module::fn`
- **Status**: resolved in cairn `1183e8aa` (adopted native `[lib] deny-panic-from` + `panic-allowlist` in `capi/crux.toml` and `crux check --release`, removed schema-2 `--source-plan` / `cruxc` wrapper from `tools/check-capi-panic.py`, updated `tools/check.ps1` / `tools/check-linux.sh`)
- **Severity**: ugly (keeps `tools/check-capi-panic.py` schema-2 `--source-plan` wrapper alive)
- **Symptom**: Enabling `[lib] deny-panic-from = [...]` and `panic-allowlist = "panic-allowlist.txt"` in `capi/crux.toml` fails in both dev and `--release`:
  1. Dev `crux check` and `crux build` fail on every `export C unsafe fn` with `error E0613: ... -> crux_panic (P0008)` because `crux` enables unsafe pointer checks in dev and provides no `--unsafe-checks=off` CLI/manifest option (and `crux check` refuses `--profile release`).
  2. In `crux build --release --manifest-path capi/crux.toml`, allowlist entries such as `rhift_capi::types::decode_handle`, `types::decode_handle`, `lib::handle_backend`, or `rhift::core::CommandList.buffer_barrier` all fail `error E0005: allowlist names '...', which is no function of the program`, while marking them optional (`?:`) skips `E0005` yet fails to match (`E0613: ... -> types::decode_handle -> crux_panic (P0004)`).
  3. Masked nibble cast `((raw >> 60) & 0xF) as u8` in `capi/src/types.cx::decode_handle` still emits `P0004` (`library-output.md` cast-range folding debt), requiring an allowlist entry even without `P0003`.
- **Minimal repro** (<= 15 lines):
```toml
# capi/crux.toml
[package] name = "rhift_capi" version = "0.1.0" entry = "src/lib.cx"
[lib] kind = "shared" name = "rhift" deny-panic-from = ["f"] panic-allowlist = "allow.txt"
```
```crux
// src/lib.cx (fails dev `crux check`/`build` with P0008; fails release `crux build` with E0005 on helper)
module lib;
fn h(x: u64): u8 { return (x & 0xF) as u8; }
export C unsafe fn f(p: u32*?, x: u64): u8 { unsafe { if let q = p { *q = 1; } } return h(x); }
// allow.txt: `lib::h: masked nibble` -> E0005 in `crux build --release`, passes `cruxc check --source-plan --unsafe-checks=off`
```
- **Workaround** (`TEMP WORKAROUND (F-043)` in `tools/check-capi-panic.py`): Keep `tools/check-capi-panic.py` building a schema-2 `--source-plan` and invoking `cruxc check --unsafe-checks=off` against the unified `capi/panic-allowlist.txt` (now using `@target::os(...)`).
- **What Crux should do**: Skip `P0008` in dev `--deny-panic-from` (or expose `--unsafe-checks=off` / `[lib]` opt-out), resolve `module::fn` and `pkg::module::fn` consistently across multi-CGU `[lib]` builds, and fold `(x & 0xF) as u8` cast bounds before IR emission.

## F-044 (2026-11 Adoption): `std::sync::Mutex<T>` / `AtomicShared<T>` lack `<linear T>`, and `drop fn` structs with linear fields remain linear
- **Status**: resolved in cairn `1f4e4ad1` + `8f2fe849` (dropped `Raw*Parts` and `into_raw_parts`/`from_raw_parts` from `src/core.cx`/`src/lib.cx`; `capi/src/generic_state.cx` stores linear resource tokens directly in `BufSlot`..`CmdSlot<B>` with `drop fn`)
- **Severity**: ugly (keeps `Raw*Parts` in `src/core.cx` and `capi/src/generic_state.cx`)
- **Symptom**: `ArrayList<linear T>` now compiles and works for local scopes ended with `destroy_empty()`, but storing linear resource tokens (`Buffer?`..`CommandList<B>?`) inside CAPI handle-table slots fails because:
  1. Neither `std::sync::Mutex<T>` nor `std::sync::AtomicShared<T>` declares `<linear T>`, and `DeviceTable<B>` lives in `AtomicShared<Mutex<DeviceTable<B>>>`.
  2. Even defining a `drop fn` on a slot struct (e.g. `CmdSlot { cmd: Cmd?; }`) leaves `ArrayList<CmdSlot>` linear and rejected by `Mutex` (`E0102`), while `ArrayList<linear T>` itself cannot be `destroy_empty()`-consumed inside `drop fn` (`&mut self`).
- **Minimal repro** (<= 15 lines):
```crux
import std::collection::ArrayList;
import std::memory;
import std::sync::Mutex;

linear struct Cmd { id: u32; }
fn Cmd.abandon(self: Cmd) { let Cmd { id } = move self; discard id; }
struct CmdSlot { cmd: Cmd?; }
drop fn CmdSlot(self: &mut CmdSlot) {
    if let c = memory::replace(&mut self.cmd, null) { (move c).abandon(); }
}
fn main(): i32 {
    let m = Mutex<ArrayList<CmdSlot>>.new(ArrayList<CmdSlot>.new()); // E0102: ArrayList<CmdSlot> is linear
    discard m;
    return 0;
}
```
- **Workaround** (`TEMP WORKAROUND (F-044)` in `src/core.cx` + `capi/src/generic_state.cx`): Keep `Raw*Parts` decomposition in `capi/src/generic_state.cx`'s mutex-guarded `DeviceTable<B>`, while adopting `ArrayList<BindGroup>` + `destroy_empty()` directly in `tests/p1_perf_scale.cx`.
- **What Crux should do**: Either add `<linear T>` support (or linear-slot/slab primitives) to `Mutex<linear T>` / `AtomicShared<linear T>`, or let types with linear fields become non-linear when a `drop fn` consumes all linear fields (`memory::replace(..., null)`).

## F-045 (2026-11 Adoption): Generic associated-type forwarding `type Decor.Assoc = B.Assoc;` (`E0003`) and expression `<B.Assoc>` (`E0003`/`E0004`) fail to parse
- **Status**: resolved in cairn `49a1b98e` (`+ test 57637d06`; decorators `Profiled<B>`, `Traced<B>`, `Budgeted<B>`, `Faulty<B>`, and `Validated<B>` now forward associated types directly with `type <Decorator>.<Assoc> = B.<Assoc>;` and `Validated.queue_submit_batch` uses `ArrayList<B.CommandList>.new()`)
- **Severity**: minor
- **Symptom**: While refactoring `Backend` decorators (`Validated<B>`, `Faulty<B>`, `Profiled<B>`, `Traced<B>`, `Budgeted<B>`) to associated types:
  1. Binding a generic decorator's associated type directly to an inner parameter's associated type (`type Decor.Assoc = B.Assoc;`) fails to parse with `E0003: module-qualified types use '::', not '.'` (requiring zero-cost 1-field `struct Fwd<B: Backend> { inner: B.Assoc; }` wrappers).
  2. Naming `B.Assoc` inside expression-position generic type arguments (`ArrayList<B.Cl?>.new()` -> `E0003`, `cast_ptr<B.Cl>(p)` -> `E0004`) also fails to parse, requiring type-annotated inference (`var xs: ArrayList<B.Cl?> = ArrayList.new();`).
- **Minimal repro** (<= 15 lines):
```crux
interface I { type T; }
struct W<B: I> impl I {}
type W.T = B.T; // E0003: module-qualified types use '::', not '.'

fn expr_type_args<B: I>(p: void*) {
    // let xs = ArrayList<B.T?>.new(); // E0003
    // let q = cast<B.T>(p);           // E0004: chained comparisons
    discard p;
}
```
- **Workaround**: Zero-cost 1-field generic wrapper structs (`struct Fwd<B: I> { inner: B.T; }`) for decorator associated-type forwarding, and `var xs: ArrayList<B.T?> = ArrayList.new();` / inferred generic casts.
- **What Crux should do**: Allow associated-type projections `B.Assoc` on the RHS of `type Struct.Assoc = ...;` and inside `<...>` expression type-argument lists.

## F-046 (2026-11 Adoption): Awaiting a generic Operation<T> inside async fn fails E0901
- **Status**: resolved in cairn `c14d2942` (dropped `tr_*` fn-pointer type erasure in `src/async_wait.cx`; `FenceWait<B>` and `PresentWait<B>` are now generic over `B: Backend`; remaining compiler limit: `await` inside a generic `async fn<B>` body stays `E0901`, so callers await from concrete `async fn` entries)
- **Severity**: minor
- **Symptom**: Implementing `pub ref struct FenceWait<B: Backend> impl task::Operation` compiles, and `OsReactor.block_on(fence_wait(...))` compiles when invoked directly, but `await`ing a generic operation leaf inside any `async fn` fails with `error E0901: awaiting an instance of a generic operation type is not implemented yet (R9: bind it in a non-generic leaf)`.
- **Minimal repro** (13 lines):
```crux
module m;
import std::task;
struct Tag {}
pub ref struct GenOp<T> impl task::Operation { tag: &T; }
type GenOp.Output = i32;
pub fn GenOp.poll(self: &mut Self, cx: &mut task::Context): task::Poll<i32> {
    discard cx;
    return task::Poll<i32>.ready { value: 0 };
}
async fn run(t: &Tag): i32 {
    return await GenOp<Tag> { tag: t };
}
fn main(): i32 { return 0; }
```
- **Workaround** (`TEMP WORKAROUND (F-046)` in `src/async_wait.cx`): Keep `FenceWait` (and `PresentWait`) non-generic by type-erasing backend dispatch into 5 monomorphized `fn` pointers constructed by `fence_wait<B>(&dev.core, sub)` while holding `&AdapterInfo` for `from dev` borrow tracking.
- **What Crux should do**: Support monomorphizing/lowering `await` over generic `Operation` structs (`GenOp<ConcreteType>`) inside `async fn` state machines.

## F-047 (2026-11 Adoption): `Slice<Self.Assoc>` in interface signatures rejected (`E0901`)
- **Status**: resolved in cairn `ecbcc5a7` (`D1102`: `Backend.queue_submit_batch` now takes `lists: Slice<Self.CommandList>`)
- **Severity**: minor
- **Symptom**: Declaring an interface method taking `Slice<Self.Assoc>` (e.g. `unsafe fn queue_submit_batch(dev: Self.Device, q: Self.Queue, lists: Slice<Self.CommandList>): Serial fails GpuError;`) fails with `error E0901: arrays of Self in interfaces are not implemented` (`checker.cpp:8269, 22241`) because `Slice<T>` parses as `Type::Array`.
- **Minimal repro** (<= 15 lines):
  ```crux
  module m;
  interface I {
      type Item;
      fn submit(xs: Slice<Self.Item>); // E0901: arrays of Self in interfaces are not implemented
  }
  fn main(): i32 { return 0; }
  ```
- **Workaround**: Keep `RawCommandList` under `F-049` (or, once `F-049` is lifted, pass `(lists_ptr: const Self.CommandList*, list_count: usize)` in `Backend.queue_submit_batch`).
- **What Crux should do**: Support `Slice<Self.*>` / `Slice<Self.Assoc>` in interface requirement types.

## F-048 (2026-11 Adoption): Generic `type` alias referencing a generic struct with an associated-type field fails `E0100`
- **Status**: resolved in cairn `a172e47d` (module type aliases now resolve after template bounds; `RenderPassFn<B>`, `ComputePassFn<B>`, and `CommandPassFn<B>` compile cleanly over `Graph*Pass<B>` holding `B.CommandList`)
- **Severity**: minor
- **Symptom**: Defining `pub type RenderPassFn<B: Backend> = &Fn(&mut GraphRenderPass<B>, &Resolved);` alongside `pub struct GraphRenderPass<B: Backend> { raw: B.CommandList; ... }` fails with `error E0100: type parameter 'B' has no associated type 'CommandList'` because `Phases::constants()` runs `resolve_alias` (`checker.cpp:18770`) before `Phases::signatures()` runs `resolve_bounds` on `structure.generics` (`checker.cpp:20977`).
- **Minimal repro** (<= 15 lines):
  ```crux
  module m;
  interface I { type Item; }
  struct Pass<B: I> { raw: B.Item; } // E0100 during constants() -> resolve_alias
  type PassFn<B: I> = &Fn(&mut Pass<B>);
  fn main(): i32 { return 0; }
  ```
- **Workaround**: Keep `RawCommandList` under `F-049`, or inline `&Fn(&mut GraphRenderPass<B>, &Resolved)` (and compute/command equivalents) directly in `FrameGraph<B>`'s `ArenaList<...>` fields instead of naming generic `*PassFn<B>` type aliases (`src/graph.cx`).
- **What Crux should do**: Resolve generic `structure.generics` / `enumeration.generics` / `alias.generics` bounds before expanding `resolve_alias` targets that instantiate generic structs.

## F-049 (2026-11 Adoption): Associated types on interfaces cannot carry `Copy`/`Share`/`Transfer` bounds (`E0901` / `E0205`)
- **Status**: resolved in cairn `da27f847` (`D1103`: `Backend` now declares `type Instance: Copy + Share + Transfer;`, `type Device: Copy + Share + Transfer;`, `type Queue: Copy + Transfer;`, `type Swapchain: Copy + Transfer;`, `type CommandPool: Copy + Transfer;`, `type CommandList: Copy + Transfer;`; `RawInstance`..`RawCommandList` deleted)
- **Severity**: ugly
- **Symptom**: Replacing `RawInstance`..`RawCommandList` in `Backend` with 6 associated types (`type Instance; .. type CommandList;`) causes `src/core.cx` (`Instance<B>`, `DeviceCore<B>`, `CommandPool<B>`, `CommandList<B>`, `CommandBatch<B>`, `Swapchain<B>`, `Queue<B>`) to fail with 32+ `E0205` errors (`noncopyable fields/payloads require move; partial moves are not implemented`) on every `&self` read and `drop fn` access of `self.raw`. Adding `: Copy`, `: Share`, or `: Transfer` bounds to interface associated types fails in `associated_type_bound` (`checker.cpp:21767-21774`) with `E0901: a marker bound (Copy / Plain / Share / Transfer) on associated type '...' is not supported; bound it by interfaces`.
- **Minimal repro** (<= 15 lines):
  ```crux
  module m;
  interface Backend {
      type Device: Copy + Share + Transfer; // E0901: marker bound on associated type not supported
      fn wait(dev: Self.Device);
  }
  struct Core<B: Backend> { raw: B.Device; }
  fn Core.ping(self: &Core<B>) { B.wait(self.raw); } // E0205 without Copy bound
  fn main(): i32 { return 0; }
  ```
- **Workaround** (`TEMP WORKAROUND (F-049)` in `src/hal/backend.cx`): Keep the 6 opaque `RawInstance`..`RawCommandList` handles in `hal::backend` (which implement `Copy`, `Share`, and `Transfer`) until associated types support `Copy`/`Share`/`Transfer` bounds (alongside `F-047` and `F-048`).
- **What Crux should do**: Support `Copy`, `Plain`, `Share`, and `Transfer` marker bounds on interface associated types (`projection_type` inheriting marker traits, checked against concrete impl bindings).

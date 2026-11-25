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

## F-011 (G1.5) — `memory::transmute<F>` rejects generic type parameter `F` (`E0831`)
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

## F-012 (G1.4/G1.5) — `--release` (`O2`) compile time (~60–90 s) on packages importing large `bind-c` modules
- **Severity**: `ugly`
- **Repro**:
  `samples/triangle` imports `rhift_d3d12` (`d3d12.cx`, ~48k lines) and `rhift_vulkan` (`win32.cx`, ~23k lines) while calling < 100 declarations. `crux build` (dev `O0`) takes ~2 s; `crux build --release` (`O2`) takes ~60–90 s.
- **Wanted**: Dead-item pruning before LLVM IR lowering and/or separate per-package compilation units so importing large generated SDK bindings does not blow up release compile times (Rhift S3 budget).
- **Did instead**: Kept full release builds in `tools/check.ps1 -Release` and flagged this as a G2 S3 compile-time budget risk in `rhift-design.md` §7 (`H5-1`).

## F-013 (G1.4/G1.5) — Qualified `c enum` variant cannot chain `.raw()` directly (and C flag bitmasks need manual casts)
- **Severity**: `minor`
- **Repro**:
  ```crux
  // Fails when chained directly on a module-qualified enum variant:
  let f: u32 = vk::VkQueueFlagBits.VK_QUEUE_GRAPHICS_BIT.raw() as u32;
  // Required workaround:
  let gfx = vk::VkQueueFlagBits.VK_QUEUE_GRAPHICS_BIT;
  let f: u32 = gfx.raw() as u32;
  ```
- **Wanted**: Allow chaining `.raw()` (and bitwise `|` on C flag enums / `L-6` native flag sets) directly on qualified enum variants without introducing a temporary local per flag bit.
- **Did instead**: Bound a local variable for every `c enum` variant before calling `.raw()` across `d3d12_cmd.cx`, `d3d12_triangle.cx`, `vulkan_loader.cx`, and `vulkan_triangle.cx`.

## F-014 (G1.5) — `ptr.cast<T>()` rejects `c opaque` pointee types (`E0607`)
- **Severity**: `minor`
- **Repro**:
  ```crux
  // vk::VkInstance_T and vk::xcb_connection_t are `pub c opaque`.
  let inst = raw_void_ptr.cast<vk::VkInstance_T>(); // E0607: c opaque type has no size or value
  ```
- **Wanted**: `ptr.cast<T>()` should accept `c opaque` pointee types since it only forms `T*` without requiring `size_of<T>()`.
- **Did instead**: Used `memory::transmute<vk::VkInstance>(raw)` and `memory::transmute<vk::xcb_connection_t*>(conn)` (`samples/triangle/src/vulkan_loader.cx`, `vulkan_triangle.cx`).

## F-015 (G1.2–G1.5) — Control-flow & `unsafe` expression nitpicks (`err(_)`, block-arm `match`, statement-only `unsafe`)
- **Severity**: `minor`
- **Repro**:
  ```crux
  match res { ok() => {}, err(_) => {} }          // rejected: requires named binder `err(e)`
  let x = match flag { true => { 1 }, false => { 2 } }; // E0901: block-arm match not an expression
  let p = unsafe { memory::transmute<Fn>(raw) };  // unsafe is statement-only; must pre-declare `var p`
  ```
- **Wanted**: Support `_` wildcard inside `err(_)` patterns, expression-position block-arm `match`, and (if compatible with Crux's unsafe readability rules) concise single-expression `unsafe` initialization.
- **Did instead**: Used unused named binders (`err(e)` / `err(e2)`), `var` + statement `match`, and `var` + statement `unsafe` blocks throughout `samples/`.

## F-016 (G1.5) — `Slice.from_raw_parts` rejects explicit `<T>` and inline pointer expression (`E0901` / `E0902`)
- **Severity**: `minor`
- **Repro**:
  ```crux
  let s = Slice<u8>.from_raw_parts(msg_ptr.cast<u8>(), n);
  // 1) E0901: explicit type arguments are parsed but not checked yet (on `Slice<u8>.from_raw_parts`)
  // 2) E0902: a view without an anchor borrows its pointer; bind the pointer to a local first (D574)
  ```
- **Wanted**: Either accept explicit type arguments on `Slice<T>.from_raw_parts` (consistent with `ArrayList<T>.new()`) or emit a single clear fix-it; allow binding a view from a pointer cast without a mandatory extra local statement.
- **Did instead**: Bound `let msg_u8 = msg_ptr.cast<u8>();` and called `Slice.from_raw_parts(msg_u8, n)` (later replaced with a fixed stack ASCII buffer in `vulkan_loader.cx`).

## F-017 (G1.5) — Method call through raw-pointer dereference fails liveness check (`E0902`)
- **Severity**: `minor`
- **Repro**:
  ```crux
  // self.ptr: DebugCounters*, field `validation_messages: Atomic<u64>`:
  unsafe { return (*self.ptr).validation_messages.load(); } // E0902: reference liveness could not be established
  ```
- **Wanted**: Dereferencing a raw pointer field on `self` inside `unsafe` should behave identically to copying `self.ptr` into a local first.
- **Did instead**: Copied `let p = self.ptr;` before `unsafe { return (*p).validation_messages.load(); }` (`samples/triangle/src/vulkan_loader.cx`).

## F-018 (G1.5) — C out-params of type `Handle*` (`VkDevice*?`, `void**?`) cannot use a nullable local directly
- **Severity**: `minor`
- **Repro**:
  ```crux
  // bind-c emits `PFN_vkCreateDevice(..., pDevice: VkDevice*?)` where `VkDevice = VkDevice_T*` (non-null).
  var dev: vk::VkDevice? = null;
  fn_create(phys, &raw ci, null, &raw mut dev); // E0102: expected VkDevice_T**, found (VkDevice_T*?)*
  ```
- **Wanted**: Ergonomic `Uninit<T>` out-param support (`H2-2`) or `out_slot` helper in std so callers don't declare `var slot: void*? = null; (&raw mut slot).cast<vk::VkDevice>()` and transmute back at every Vulkan/C creation call.
- **Did instead**: Used `var slot: void*? = null;` + `(&raw mut slot).cast<vk::Vk...>()` + `memory::transmute` (`samples/triangle/src/vulkan_triangle.cx`).

## F-019 (G1.1) — `crux bind-c` `.bind-c.toml` manifest embeds ephemeral temp-directory `key` hash
- **Severity**: `minor`
- **Repro**:
  Running `crux bind-c` against identical SDK headers via two different temp umbrella paths emits byte-identical `.cx` files, but `.bind-c.toml`'s `key = "<sha256>"` differs because the umbrella header path is hashed into `key`.
- **Wanted**: Manifest `key` should either hash header contents (independent of temporary staging path) or separate content digest from local cache key so regeneration `--check` diffs work cleanly out of the box.
- **Did instead**: `tools/gen-bindings.py` verifies `.cx` byte-for-byte and strips only the `key = "..."` line when diffing `.bind-c.toml`.

## F-020 (G1.2/G1.5) — No `Box<T>` (heap-pinned single value) or RAII zeroed C-buffer in `std`
- **Severity**: `ugly`
- **Repro**:
  C callbacks (`Win32 GWLP_USERDATA`, `VkDebugUtilsMessengerCreateInfoEXT.pUserData`) require a single heap-pinned struct with a stable address, and Vulkan/Win32 queries (`VkPhysicalDeviceProperties`, `VkExtensionProperties[N]`) require an RAII zeroed heap buffer. Without `Box<T>` or `RawBuf<T>` in `std`, every module repeats `memory::alloc` + `p.write(...)` + `drop fn` + `memory::free`.
- **Wanted**: `std::boxed::Box<T>` (with fallible `Box.try_new` / `try_new_in` and stable address for C `pUserData`) and a zeroed heap slice/buffer helper for C out-structs/arrays.
- **Did instead**: Hand-rolled raw `alloc`/`free` wrappers three times (`WinState*` in `win32_window.cx`, `DebugCountersBox` and `RawBuf<T>` in `vulkan_loader.cx`).

## F-021 (G1.5) — `std::ffi::CStr` has no safe inbound C-string constructors (`from_ptr` / `from_ptr_bounded`)
- **Severity**: `ugly`
- **Repro**:
  `std::ffi::CStr` / `CString` currently cover passing strings *to* C (`from_bytes_with_nul_unchecked`, `.ptr()`), but offer no safe way to read NUL-terminated C strings *back* from C structs/callbacks (`VkLayerProperties.layerName: c_char[256]`, `VkDebugUtilsMessengerCallbackDataEXT.pMessage: (const c_char*)?`).
- **Wanted**: `unsafe CStr.from_ptr_bounded(ptr: const c_char*, max_len: usize): CStr?` (plus bounded equality and lossy/ASCII conversion helpers) in `std::ffi`.
- **Did instead**: Hand-wrote `cstr_eq_bounded`, `cstr_eq_cstr_bounded`, and a 1024-byte stack ASCII sanitizer in `samples/triangle/src/vulkan_loader.cx`.

## F-022 (G1.2–G1.5) — No `Option`/`Result` error-mapping combinators (`ok_or`, `map_err`)
- **Severity**: `ugly`
- **Repro**:
  ```crux
  // Repeated ~10+ times across FFI/OS modules just to convert AllocError / DylibError / T*? -> local error enum:
  match list.try_reserve(n) {
      ok() => {},
      err(e) => { return err(VkError.out_of_memory); },
  }
  ```
- **Wanted**: `Option.ok_or(err)` and `Result.map_err(...)` (or `try` error-mapping syntax) to eliminate repetitive 5-line `match` boilerplate at every FFI and fallible-allocation boundary.
- **Did instead**: Duplicated `unwrap_ptr<T>(opt: T*?, err_kind)` in both `win32_window.cx` and `xcb_window.cx`, plus dozens of explicit `match` blocks across `samples/`.

## F-023 (G1.4/G1.5) — No bulk slice/list copy or fill methods (`ArrayList.try_extend_from_slice`, `SliceMut.copy_from_slice`/`fill`)
- **Severity**: `minor`
- **Repro**:
  `ArrayList` provides element-wise `push`/`try_push`/`push_within_capacity` (no `try_extend_from_slice` / `try_resize_zeroed`), and `SliceMut` provides `swap`/`reverse` (no `copy_from_slice` / `fill`), despite `memory::copy_nonoverlapping` and `memory::set_bytes` existing at the raw-pointer level.
- **Wanted**: Safe bulk operations `ArrayList.try_extend_from_slice`, `ArrayList.try_resize_zeroed`, `SliceMut.copy_from_slice`, and `SliceMut.fill`.
- **Did instead**: Wrote manual byte-by-byte `for` loops for GPU readback copies (`d3d12_triangle.cx`, `vulkan_triangle.cx`) and PAM header assembly (`golden.cx`).

## F-024 (G1.2–G1.5) — Missing integer parsing (`parse_u32`) and concise formatted `io::println`/`eprintln`
- **Severity**: `minor`
- **Repro**:
  No `StringView` integer parser for CLI args (`--frames N`), and `io::println` / `io::eprintln` only accept `StringView` (printing an `HRESULT` / `VkResult` / diff pixel coordinate requires manually wiring `std::io::Printer` or `std::fmt::Buffer`).
- **Wanted**: Overflow-checked `parse_u32` / `parse_i64` (etc.) on `StringView`, and ergonomic formatted `io::println` / `io::eprintln` (e.g. direct `$"..."` support).
- **Did instead**: Hand-wrote `parse_u32` in `main.cx`, digit-by-digit decimal formatting (`push_u32_dec` in `golden.cx`, `make_class_name` in `win32_window.cx`), and static diagnostic strings in CLI/test error paths.

## F-025 (G1.3/G1.5) — No explicit endian byte helpers (`u32.from_le_bytes` / `to_le_bytes`)
- **Severity**: `minor`
- **Repro**:
  ```crux
  // Repeated when decoding SPIR-V / DXBC headers and aligned u32 shader words:
  let w = (b0 as u32) | ((b1 as u32) << 8) | ((b2 as u32) << 16) | ((b3 as u32) << 24);
  ```
- **Wanted**: Explicit `from_le_bytes` / `to_le_bytes` / `from_be_bytes` / `to_be_bytes` on fixed-width integers (clearer and endian-safe compared to native-endian `memory::read_from<u32>`).
- **Did instead**: Hand-shifted bytes into `u32` in `shaders/src/lib.cx` and `samples/triangle/src/vulkan_triangle.cx`.

## F-026 (G1.5) — `crux bind-c` emits platform-varying `c_ulong`/`c_ulonglong` for 64-bit Vulkan constants instead of `u64`
- **Severity**: `minor`
- **Repro**:
  In `bindings/vulkan/src/win32.cx:21316`, `VK_PIPELINE_STAGE_2_NONE` (and `VK_ACCESS_2_*`, `VK_WHOLE_SIZE`) is emitted as `pub const ...: c_ulonglong`, while in `bindings/vulkan/src/linux.cx:21096` it is `pub const ...: c_ulong`, whereas `VkImageMemoryBarrier2.srcStageMask` has type `VkPipelineStageFlags2` (`u64`).
- **Wanted**: `bind-c` should emit fixed-width `u64` (matching `VkFlags64` / `uint64_t`) for 64-bit Vulkan macro constants so cross-platform code can pass them directly without `as u64` casts on every barrier.
- **Did instead**: Appended `as u64` to every `VK_PIPELINE_STAGE_2_*`, `VK_ACCESS_2_*`, and `VK_WHOLE_SIZE` use in `samples/triangle/src/vulkan_triangle.cx`.

## F-027 (G1.4) — Pointer-to-pointer `const` mismatch (`T**` vs `const T**`) requires alias + `transmute` at C/COM calls
- **Severity**: `minor`
- **Repro**:
  ```crux
  // ID3D12CommandQueue.ExecuteCommandLists expects `(const ID3D12CommandList**)?`:
  let lists: (d3d::ID3D12CommandList*)[1] = [raw_list];
  queue.get().ExecuteCommandLists(1, &raw lists[0]); // type mismatch: T** vs const T**
  ```
- **Wanted**: Ergonomic pointer-const cast (or `const T* const*` coercion / `cast` support for nested pointer constness) matching C's `ID3D12CommandList* const*` parameter convention.
- **Did instead**: Declared `type CmdListConstPtrPtr = const d3d::ID3D12CommandList**;` and called `memory::transmute<CmdListConstPtrPtr>(&raw lists[0])` (`samples/triangle/src/d3d12_cmd.cx:97,556`).

## F-028 (G1.2) — No `Atomic` function-pointer or `OnceCell` for runtime-loaded DLL symbols in C callbacks
- **Severity**: `minor`
- **Repro**:
  A Win32 `export C fn sample_wnd_proc(...)` callback cannot capture `std::dylib::Library` symbols (`DefWindowProcW`, `GetWindowLongPtrW`, `SetWindowLongPtrW`), and `std::atomic::Atomic<T>` only supports integers — not `extern C fn(...)` pointers or a lazy `OnceCell`.
- **Wanted**: `AtomicPtr` / `Atomic<extern C fn(...)?>` or `std::sync::OnceCell<T>` so C callbacks can read runtime-loaded DLL function tables without transmuting function pointers through `usize`.
- **Did instead**: Stored raw function pointers in `static Atomic<usize>` and `memory::transmute`d to/from `usize` on every store and message dispatch (`samples/common/src/win32_window.cx:139-143,185,195,219,346-348`).

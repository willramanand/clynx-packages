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

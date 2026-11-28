#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
crux_bin="${CRUX_LINUX_BIN:-/mnt/c/repos/cairn/.claude/worktrees/rhift-cc/build-linux-release/crux}"

extra=()
for arg in "$@"; do
  case "$arg" in
    --release) extra+=(--release) ;;
    *) printf 'usage: check-linux.sh [--release]\n' >&2; exit 2 ;;
  esac
done

if [[ ! -x "$crux_bin" ]]; then
  printf '[check-linux] crux binary not found or not executable: %s\n' "$crux_bin" >&2
  exit 1
fi

manifest="$repo_root/crux.toml"
printf '[check-linux] crux version: %s\n' "$("$crux_bin" --version)"

printf '[check-linux] test bindings generator trust boundaries\n'
python3 -I "$repo_root/tests/test_gen_bindings.py"

printf '[check-linux] test shader compiler trust boundaries + lock\n'
python3 -I "$repo_root/tests/test_compile_shaders.py"
python3 -I "$repo_root/tools/compile-shaders.py" --verify-lock

printf '[check-linux] verify bindings lock + clang layout parity\n'
python3 -I "$repo_root/tools/gen-bindings.py" --verify-layout --crux "$crux_bin" --cruxc "$(dirname "$crux_bin")/cruxc"

printf '[check-linux] crux check --offline --locked\n'
"$crux_bin" check --offline --locked --manifest-path "$manifest"

printf '[check-linux] crux build --offline --locked %s\n' "${extra[*]:-}"
"$crux_bin" build --offline --locked --manifest-path "$manifest" "${extra[@]}"

printf '[check-linux] crux test --offline --locked %s\n' "${extra[*]:-}"
if command -v xvfb-run >/dev/null 2>&1; then
  xvfb-run -a "$crux_bin" test --offline --locked --manifest-path "$manifest" "${extra[@]}"
else
  "$crux_bin" test --offline --locked --manifest-path "$manifest" "${extra[@]}"
fi

printf '[check-linux] compile-fail reject fixtures (tests/reject/*.cx)\n'
python3 -I "$repo_root/tools/check-reject.py" --cruxc "$(dirname "$crux_bin")/cruxc"

common_manifest="$repo_root/samples/common/crux.toml"
printf '[check-linux] sample_common check + test %s\n' "${extra[*]:-}"
"$crux_bin" check --offline --locked --manifest-path "$common_manifest"
if command -v xvfb-run >/dev/null 2>&1; then
  xvfb-run -a "$crux_bin" test --offline --locked --manifest-path "$common_manifest" "${extra[@]}"
else
  "$crux_bin" test --offline --locked --manifest-path "$common_manifest" "${extra[@]}"
fi

shaders_manifest="$repo_root/shaders/crux.toml"
printf '[check-linux] rhift_shaders check + test %s\n' "${extra[*]:-}"
"$crux_bin" check --offline --locked --manifest-path "$shaders_manifest"
"$crux_bin" test --offline --locked --manifest-path "$shaders_manifest" "${extra[@]}"

tri_manifest="$repo_root/samples/triangle/crux.toml"
printf '[check-linux] rhift_triangle build + test %s\n' "${extra[*]:-}"
"$crux_bin" build --offline --locked --manifest-path "$tri_manifest" "${extra[@]}"
if command -v xvfb-run >/dev/null 2>&1; then
  xvfb-run -a "$crux_bin" test --offline --locked --manifest-path "$tri_manifest" "${extra[@]}"
else
  "$crux_bin" test --offline --locked --manifest-path "$tri_manifest" "${extra[@]}"
fi

vortex_manifest="$repo_root/samples/vortex_demo/crux.toml"
printf '[check-linux] vortex_demo build + test %s\n' "${extra[*]:-}"
"$crux_bin" build --offline --locked --manifest-path "$vortex_manifest" "${extra[@]}"
if command -v xvfb-run >/dev/null 2>&1; then
  xvfb-run -a "$crux_bin" test --offline --locked --manifest-path "$vortex_manifest" "${extra[@]}"
else
  "$crux_bin" test --offline --locked --manifest-path "$vortex_manifest" "${extra[@]}"
fi

lit_shadow_manifest="$repo_root/samples/lit_shadow_3d/crux.toml"
printf '[check-linux] lit_shadow_3d build + test %s\n' "${extra[*]:-}"
"$crux_bin" build --offline --locked --manifest-path "$lit_shadow_manifest" "${extra[@]}"
if command -v xvfb-run >/dev/null 2>&1; then
  xvfb-run -a "$crux_bin" test --offline --locked --manifest-path "$lit_shadow_manifest" "${extra[@]}"
else
  "$crux_bin" test --offline --locked --manifest-path "$lit_shadow_manifest" "${extra[@]}"
fi

profile_dir="dev"
if [[ ${#extra[@]} -gt 0 ]]; then
  profile_dir="release"
fi
consumer_manifest="$repo_root/samples/consumer_smoke/crux.toml"
printf '[check-linux] consumer_smoke build + run %s\n' "${extra[*]:-}"
"$crux_bin" build --offline --locked --manifest-path "$consumer_manifest" "${extra[@]}"
"$repo_root/samples/consumer_smoke/.crux/build/$profile_dir/consumer_smoke"

tutorials_manifest="$repo_root/samples/tutorials/crux.toml"
printf '[check-linux] rhift_tutorials build + run + test %s\n' "${extra[*]:-}"
"$crux_bin" build --offline --locked --manifest-path "$tutorials_manifest" "${extra[@]}"
"$repo_root/samples/tutorials/.crux/build/$profile_dir/rhift_tutorials"
if command -v xvfb-run >/dev/null 2>&1; then
  xvfb-run -a "$crux_bin" test --offline --locked --manifest-path "$tutorials_manifest" "${extra[@]}"
else
  "$crux_bin" test --offline --locked --manifest-path "$tutorials_manifest" "${extra[@]}"
fi

capi_manifest="$repo_root/capi/crux.toml"
printf '[check-linux] rhift_capi build (librhift.so + rhift.h) %s\n' "${extra[*]:-}"
"$crux_bin" build --offline --locked --manifest-path "$capi_manifest" "${extra[@]}"
if [[ ! -f "$repo_root/capi/include/rhift.h" ]]; then
  printf '[check-linux] rhift.h was not generated\n' >&2
  exit 1
fi
if grep -Eq 'Vk[A-Z]|PFN_vk|ID3D12|DXGI_' "$repo_root/capi/include/rhift.h"; then
  printf '[check-linux] internal Vulkan/D3D12/DXGI types leaked into capi/include/rhift.h\n' >&2
  exit 1
fi
printf '[check-linux] rhift_capi --deny-panic-from reachability gate\n'
python3 -I "$repo_root/tools/check-capi-panic.py" --cruxc "$(dirname "$crux_bin")/cruxc" --unsafe-checks-off
capi_out="$repo_root/capi/.crux/build/$profile_dir"
printf '[check-linux] rhift_capi C11 + C++20 + C++23 host tests + 1e6 C ABI fuzzer (%s)\n' "$profile_dir"
clang -std=c11 -pthread -Wall -Wextra -Werror -pedantic -I"$repo_root/capi/include" "$repo_root/capi/tests/test_c11.c" -L"$capi_out" -lrhift -Wl,-rpath,"$capi_out" -o "$capi_out/test_c11"
clang -O2 -std=c11 -Wall -Wextra -Werror -pedantic -I"$repo_root/capi/include" "$repo_root/capi/tests/fuzz_capi.c" -L"$capi_out" -lrhift -Wl,-rpath,"$capi_out" -o "$capi_out/fuzz_capi"
clang++ -std=c++20 -fno-exceptions -Wall -Wextra -Werror -I"$repo_root/capi/include" "$repo_root/capi/tests/test_cpp.cpp" -L"$capi_out" -lrhift -Wl,-rpath,"$capi_out" -o "$capi_out/test_cpp20"
clang++ -std=c++23 -fno-exceptions -Wall -Wextra -Werror -I"$repo_root/capi/include" "$repo_root/capi/tests/test_cpp.cpp" -L"$capi_out" -lrhift -Wl,-rpath,"$capi_out" -o "$capi_out/test_cpp23"
"$capi_out/test_c11" "$repo_root"
"$capi_out/fuzz_capi"
"$capi_out/test_cpp20" "$repo_root"
"$capi_out/test_cpp23" "$repo_root"

printf '[check-linux] ALL PASS\n'

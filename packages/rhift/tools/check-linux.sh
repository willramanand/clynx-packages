#!/usr/bin/env bash
# Rhift Linux suite (M0 step 0.2c): pinned Linux c3c + gcc + glibc + Mesa lavapipe. Run from Windows by
# tools/check.ps1 through WSL (`wsl -d <distro> --cd <repo> -e bash tools/check-linux.sh`), or directly on a Linux
# box. Every write goes under build/linux/ (TMPDIR, caches included) plus the c3c install in .local/c3-linux/ (and a
# private Xvfb's transient /tmp/.X<n>-lock, VK-1.10 present step).
# Prints one PASS / FAIL line per step (+ failing output), then `check-linux: GREEN|RED n/m`; exit 0 only on GREEN.
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
OUT=$ROOT/build/linux
STEP_LIMIT=${RHIFT_LINUX_STEP_LIMIT:-300}   # seconds per command
# H.2e: `--sweep` = full host-allocator failure sweep (tools/check.ps1 -Sweep / -Hardware pass it); default = subset.
SWEEP_FULL=0
case "${1:-}" in
    '') ;;
    --sweep) SWEEP_FULL=1 ;;
    *) echo "check-linux: unknown argument '$1' (want --sweep or none)"; echo 'check-linux: RED 0/0'; exit 1 ;;
esac

# build/ must hold plain dirs + files only: a symlink there would redirect the rm -rf below (and on drvfs it becomes
# a reparse point that the Windows gate refuses).
for p in "$ROOT/build" "$OUT"; do
    if [ -L "$p" ]; then echo "check-linux: $p is a symlink: refused"; echo 'check-linux: RED 0/0'; exit 1; fi
done
# H.3i: no symlink / hard-linked file anywhere below build/linux either (contain.ps1's rule; check.ps1 scans before
# it starts WSL, a standalone run scans here, and again after the last step).
. "$ROOT/tools/lib/linux_contain.sh"
if ! hit=$(build_links "$OUT"); then echo "check-linux: $hit under the build tree: refused"; echo 'check-linux: RED 0/0'; exit 1; fi
rm -rf "$OUT"
mkdir -p "$OUT/tmp" "$OUT/cache"
export TMPDIR=$OUT/tmp XDG_CACHE_HOME=$OUT/cache MESA_SHADER_CACHE_DISABLE=true
ulimit -c 0   # panic / trap runs: no core files

PAL_FLAGS=(--use-stdlib=no --panicfn rhift::pal::panic::panic_fn)
mapfile -t SRC < <(find "$ROOT/src" -name '*.c3' | LC_ALL=C sort)
CFLAGS=(-std=c11 -Wall -Wextra -Werror -pedantic "-I$ROOT/include")
C3C=''

# run / die / expect + the GPU test runners (gpu_run, present_run).
. "$ROOT/tools/lib/linux_run.sh"
c3() { run "$C3C" "$@"; }
# H.1 D5: floor <key> prints the tools/floors.json floor (its 'linux' value when split per platform; tools/check.ps1
# reads the same file); a missing key / platform or a non-positive value fails, so a typo can never disable a floor.
floor() {
    python3 -I -c 'import json, sys
v = json.load(open(sys.argv[1], encoding="utf-8")).get(sys.argv[2])
if isinstance(v, dict): v = v.get("linux")
if type(v) is not int or v <= 0: sys.exit("tools/floors.json: %r has no positive linux integer floor" % sys.argv[2])
print(v)' "$ROOT/tools/floors.json" "$1"
}
# at_least <ERE> <file> <key>...: file has a line matching (as expect) and that line's n-th captured number is >= the
# floor of the n-th key (numbers captured + compared, never a floor encoded in the regex).
at_least() {
    local re=$1 file=$2; shift 2
    # Explicit returns: red even where the caller's errexit is off (a tested command / || list).
    expect "$re" "$file" || return 1
    local line; line=$(grep -E "$re" "$file" | head -1)
    [[ $line =~ $re ]] || { die "at_least: /$re/ not re-matched by bash: $line"; return 1; }
    local got=("${BASH_REMATCH[@]}") i=1 key f
    for key in "$@"; do
        f=$(floor "$key") || return 1
        [ "${got[$i]:-}" -ge "$f" ] 2> /dev/null || { die "$key: '${got[$i]:-}' below floor $f: $line"; return 1; }
        i=$((i + 1))
    done
}
# Undefined symbols of a static lib ⊆ the POSIX @cname externs (gcc-checked) + the mem* intrinsics.
assert_undef() {
    local allow bad
    allow=$(grep -o '@cname("[A-Za-z_0-9]*")' "$ROOT/src/pal/posix/os.c3" | sed 's/@cname("\(.*\)")/\1/'; printf '%s\n' memcpy memset memmove memcmp)
    bad=$(nm -u "$1" | awk 'NF==2 && $1=="U" {print $2}' | LC_ALL=C sort -u | grep -vxF "$allow" || true)
    [ -n "$(nm -u "$1" | awk '$1=="U"')" ] || die "$(basename "$1"): no undefined symbols parsed (nm not understood)"
    [ -z "$bad" ] || die "$(basename "$1") needs non-allowlisted symbol(s): $(echo $bad)"
}
needed() { readelf -d "$1" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//'; }

PASSED=0; TOTAL=0
step() {
    local name=$1; shift
    local log="$OUT/step$TOTAL.log" t0=$SECONDS
    TOTAL=$((TOTAL + 1))
    # Not `if ( ... )`: bash ignores errexit inside a tested compound command, so a failing line would not stop it.
    local rc=0
    set +e; ( set -euo pipefail; "$@" ) > "$log" 2>&1; rc=$?; set -e
    if [ $rc -eq 0 ]; then
        PASSED=$((PASSED + 1)); printf 'PASS %4ss  %s\n' $((SECONDS - t0)) "$name"
    else
        printf 'FAIL %4ss  %s\n' $((SECONDS - t0)) "$name"
        grep -Ei 'error|fail|undefined|refus|lacks|want|mismatch|timeout|killed' "$log" | head -20 | sed 's/^/     | /' || true
        tail -5 "$log" | sed 's/^/     ~ /'
    fi
}

# ---------------------------------------------------------------------------------------------------------------
s_toolchain() {
    for t in gcc nm readelf timeout python3; do command -v "$t" > /dev/null || die "missing tool: $t"; done
    C3C=$(run python3 -I "$ROOT/tools/fetch-c3-linux.py")
    local want
    want=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["c3_linux"]["version"].lstrip("v"))' "$ROOT/dependencies.json")
    "$C3C" --version > "$OUT/c3c-version.txt"
    grep -Eq "^C3 Compiler Version: +${want//./\\.}\$" "$OUT/c3c-version.txt" || die "c3c is not pinned $want: $(head -1 "$OUT/c3c-version.txt")"
    echo "$C3C" > "$OUT/c3c-path.txt"
}
s_posix_check() {
    local d=$OUT/posix_check; mkdir -p "$d"
    run gcc "${CFLAGS[@]}" -o "$d/posix_check" "$ROOT/tests/c/posix_check.c"
    run "$d/posix_check" | tee "$d/out.txt"
    expect '^posix_check: [0-9]+ prototypes' "$d/out.txt"
}
s_build() {
    local d=$OUT/lib; mkdir -p "$d"; cd "$d"
    printf '{ global: rhift_get_api; local: *; };\n' > rhift.ver
    c3 static-lib "${SRC[@]}" "${PAL_FLAGS[@]}" -o rhift
    c3 dynamic-lib "${SRC[@]}" "${PAL_FLAGS[@]}" -o librhift -z "--version-script=$d/rhift.ver" -z --as-needed -z -soname=librhift.so
    [ -f rhift.a ] && [ -f librhift.so ] || die 'build did not produce rhift.a + librhift.so'
    local exports
    exports=$(nm -D --defined-only librhift.so | awk '{print $NF}' | tr '\n' ' ' | sed 's/ $//')
    [ "$exports" = rhift_get_api ] || die "librhift.so exports [$exports]; want [rhift_get_api]"
    [ "$(needed librhift.so)" = libc.so.6 ] || die "librhift.so NEEDED [$(needed librhift.so)]; want [libc.so.6]"
    readelf -d librhift.so | grep -q 'SONAME.*\[librhift.so\]' || die 'librhift.so lacks SONAME librhift.so'
    assert_undef rhift.a
}
s_nostd() {
    local d=$OUT/nostd; mkdir -p "$d"; cd "$d"
    local mode
    for mode in safe fast; do
        local extra=(); [ $mode = fast ] && extra=(--safe=no -O3)
        rm -f nostd
        c3 compile "${SRC[@]}" "$ROOT"/tests/nostd/*.c3 "${PAL_FLAGS[@]}" --no-entry "${extra[@]}" -o nostd
        run ./nostd < /dev/null 2> "out-$mode.txt" || die "nostd ($mode) exit $?: $(grep 'nostd FAIL' "out-$mode.txt" | head -5)"
        at_least '^nostd selftest: ([0-9]+) checks, 0 failed' "out-$mode.txt" nostd
    done
    # No-cwd library search: a loadable .so planted in the cwd must not resolve by bare name; its absolute path must.
    mkdir -p plant
    cp "$OUT/lib/librhift.so" plant/rhift_planted.so
    (cd plant && run ../nostd "$d/plant/rhift_planted.so" < /dev/null 2> ../cwd.txt) || die "nostd cwd-plant exit: $(cat cwd.txt)"
    expect '^nostd cwd: 5 checks, 0 failed' cwd.txt
}
s_panic() {
    local d=$OUT/nostd_panic; mkdir -p "$d"; cd "$d"
    c3 compile "${SRC[@]}" "$ROOT"/tests/nostd_panic/*.c3 "${PAL_FLAGS[@]}" --no-entry -o nostd_panic
    local arg want rc
    for arg in c b; do
        [ $arg = c ] && want='rhift panic: @require "x > 0" violated' || want='rhift panic: Array index out of bounds'
        rc=0; run ./nostd_panic $arg < /dev/null 2> "out-$arg.txt" || rc=$?
        [ $rc -eq 132 ] || die "nostd_panic $arg exit $rc; want 132 (SIGILL trap)"
        grep -qF "$want" "out-$arg.txt" || die "nostd_panic $arg output lacks '$want'"
        [ "$(grep -o 'rhift panic:' "out-$arg.txt" | wc -l)" -eq 1 ] || die "nostd_panic $arg: want exactly 1 'rhift panic:' message"
    done
    # H.2c: a panic while one is in progress (in_panic set) traps at once, printing nothing.
    rc=0; run ./nostd_panic r < /dev/null > out-r.txt 2>&1 || rc=$?
    [ $rc -eq 132 ] || die "nostd_panic r exit $rc; want 132 (SIGILL trap)"
    if grep -q 'rhift panic' out-r.txt; then die "nostd_panic r (re-entry) printed a message, want a silent trap: $(cat out-r.txt)"; fi
}
s_unit() {
    local d=$OUT/unit; mkdir -p "$d"; cd "$d"
    local mode
    for mode in safe fast; do
        local extra=(); [ $mode = fast ] && extra=(--safe=no -O3)
        c3 compile-test "${SRC[@]}" "$ROOT"/tests/unit/*.c3 "${extra[@]}" < /dev/null > "out-$mode.txt" 2>&1 || die "unit ($mode) failed: $(tail -5 "out-$mode.txt")"
        at_least 'Test Result: PASSED: ([0-9]+) passed, 0 failed' "out-$mode.txt" c3_unit_tests
    done
}
s_event() {
    local d=$OUT/event; mkdir -p "$d"; cd "$d"
    c3 static-lib "${SRC[@]}" "$ROOT/tests/nostd/checks.c3" "${PAL_FLAGS[@]}" -o rhift_nostd
    assert_undef rhift_nostd.a   # whole PAL live here (exported selftest)
    run gcc "${CFLAGS[@]}" -o posix_event_test "$ROOT/tests/c/posix_event_test.c" rhift_nostd.a
    run ./posix_event_test < /dev/null > out.txt 2>&1 || die "posix_event_test exit $?: $(cat out.txt)"
    cat out.txt
    at_least '^posix_event_test: ([0-9]+) checks, 0 failed' out.txt posix_event_test
}
abi_run() {
    run "$1" < /dev/null > "$1.txt" 2>&1 || die "$(basename "$1") exit $?: $(grep abi_test "$1.txt" | head -10)"
    at_least 'abi_test: ([0-9]+) checks, 0 failed' "$1.txt" abi_test
}
s_abi() {
    local d=$OUT/abi; mkdir -p "$d"; cd "$d"
    run gcc "${CFLAGS[@]}" -o abi_test_static "$ROOT/tests/c/abi_test.c" "$OUT/lib/rhift.a"
    abi_run "$d/abi_test_static"
    [ "$(needed abi_test_static)" = libc.so.6 ] || die "abi_test_static NEEDED [$(needed abi_test_static)]; want [libc.so.6]"
    local dyn; dyn=$(nm -D --defined-only abi_test_static | grep -c rhift || true)
    [ "$dyn" = 0 ] || die 'static host exports rhift symbols dynamically'
    cp "$OUT/lib/librhift.so" .
    run gcc "${CFLAGS[@]}" -DRHIFT_DLL -o abi_test_so "$ROOT/tests/c/abi_test.c" -L. -lrhift -Wl,-rpath,'$ORIGIN'
    abi_run "$d/abi_test_so"
    [ "$(needed abi_test_so)" = 'libc.so.6 librhift.so' ] || die "abi_test_so NEEDED [$(needed abi_test_so)]; want [libc.so.6 librhift.so]"
    nm abi_test_so | grep -q ' T rhift_get_api' && die 'abi_test_so carries its own rhift_get_api (static copy)' || true
}
# Generated layouts vs vulkan.h: the pinned SDK headers only (dependencies.json vulkan_sdk; OC11, no distro branch).
vulkan_sdk_root() {
    local sdk
    # Pinned root only: a LunarG Linux VULKAN_SDK lays headers out as include/ (lowercase), not the pinned Include/.
    sdk=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["vulkan_sdk"]["root"])' "$ROOT/dependencies.json")
    command -v wslpath > /dev/null && sdk=$(wslpath -u "$sdk")
    [ -f "$sdk/Include/vulkan/vulkan_core.h" ] || die "pinned Vulkan SDK headers not found: $sdk"
    echo "$sdk"
}
# Real Xlib check needs X11/Xlib.h (libx11-dev); without it layout_vulkan.c keeps its uint64_t stand-ins.
XLIB_H=/usr/include/X11/Xlib.h
s_layout() {
    local d=$OUT/layout; mkdir -p "$d"; cd "$d"
    # 0.4 checks under gcc / LP64: rhift.h vs the generated pins (abi_layout.c3 mirror), Vulkan bindings vs SDK.
    run gcc "${CFLAGS[@]}" -o layout_abi "$ROOT/tests/c/layout_abi.c"
    run ./layout_abi > abi.txt 2>&1 || die "layout_abi exit $?: $(cat abi.txt)"
    cat abi.txt
    at_least '^layout_abi: ([0-9]+) static checks match rhift.h \(([0-9]+) structs, ([0-9]+) defines\)' abi.txt \
        layout_abi_checks layout_abi_structs layout_abi_defines
    local sdk xlib=()
    sdk=$(vulkan_sdk_root)
    [ -f "$XLIB_H" ] && xlib=(-DRHIFT_REAL_XLIB)
    # H.3h: gcc reads a private snapshot (mkdtemp under /tmp, mode read back) of exactly the pinned Include/ headers,
    # sha256 checked on the copy, never the SDK dir; H.2c closure over the snapshot always runs (every header opened
    # under it is a pin, no vulkan/ header from anywhere else). sdk_snapshot.py removes the snapshot, also on error.
    # --parent /tmp, not $TMPDIR: under WSL build/linux/ sits on drvfs (/mnt/c), whose dirs are all mode 777 -> refused.
    run python3 -I "$ROOT/tools/bindings/sdk_snapshot.py" --src "$sdk" --format make --depfile layout_vulkan.d --parent /tmp -- \
        gcc -std=c11 -Wall -Wextra -Werror -MD -MF layout_vulkan.d "-I@SDK@/Include" "${xlib[@]}" -o layout_vulkan \
        "$ROOT/tests/c/layout_vulkan.c" < /dev/null > closure.txt 2>&1 || die "layout_vulkan snapshot compile / include closure: $(cat closure.txt)"
    cat closure.txt
    at_least '^include_closure: ([0-9]+) SDK headers opened, all pinned' closure.txt layout_vulkan_sdk_headers
    run ./layout_vulkan > vk.txt 2>&1 || die "layout_vulkan exit $?: $(cat vk.txt)"
    cat vk.txt
    at_least '^layout_vulkan: ([0-9]+) static \+ ([0-9]+) runtime checks match SDK \(([0-9]+) structs, ([0-9]+) signatures\)' vk.txt \
        layout_vulkan_static layout_vulkan_runtime layout_vulkan_structs layout_vulkan_signatures
    if [ -f "$XLIB_H" ]; then expect '^layout_vulkan: Xlib Window / VisualID checked against real X11/Xlib.h' vk.txt; fi
    # H.1 D1: GPU test blobs vs gpu_shaders.h sha256 (same tests/c/gpu/gpu_blob.h check the GPU tests load through).
    run gcc "${CFLAGS[@]}" -o blob_check "$ROOT/tests/c/blob_check.c"
    run ./blob_check > blob.txt 2>&1 || die "blob_check exit $?: $(grep -E 'FAIL|blob_check:' blob.txt)"
    cat blob.txt
    at_least '^blob_check: ([0-9]+) checks, 0 failed' blob.txt blob_check
}
s_vulkan() {
    local d=$OUT/vulkan; mkdir -p "$d"; cd "$d"
    local icd=${RHIFT_LVP_ICD:-/usr/share/vulkan/icd.d/lvp_icd.json}
    [ -f "$icd" ] || die "lavapipe ICD manifest not found: $icd"
    # Production bindings (src/backend/vulkan/gen/vulkan.c3) are part of SRC.
    c3 compile "${SRC[@]}" "$ROOT/probes/feasibility/vulkan_min.c3" "${PAL_FLAGS[@]}" --no-entry -o vulkan_min
    [ "$(needed vulkan_min)" = libc.so.6 ] || die "vulkan_min NEEDED [$(needed vulkan_min)]; want [libc.so.6] (loader via pal::lib_open only)"
    VK_DRIVER_FILES=$icd VK_ICD_FILENAMES=$icd run ./vulkan_min llvmpipe < /dev/null > out.txt 2>&1 || die "vulkan_min exit $?: $(cat out.txt)"
    cat out.txt
    expect "^vulkan_min: device 'llvmpipe" out.txt
}
# V trailing lane VK-1.1 / VK-1.2 / VK-1.5a / VK-1.7 / VK-1.8: backend-neutral GPU suite (tests/c/gpu/{device,queue,resource,pipeline,command,golden,limits}.c) on the Vulkan backend
# over lavapipe (the gate's software Vulkan coverage), static + shared. DEBUG needs VK_LAYER_KHRONOS_validation (not
# in this distro by default): the suite then runs non-DEBUG (own-count leak check) and this step prints SKIP for the
# layer checks. Per-test floors (checks per run) so a gutted test cannot pass.
s_gpu_vulkan() {
    local d=$OUT/gpu; mkdir -p "$d"; cd "$d"
    local icd=${RHIFT_LVP_ICD:-/usr/share/vulkan/icd.d/lvp_icd.json}
    [ -f "$icd" ] || die "lavapipe ICD manifest not found: $icd"
    cp "$OUT/lib/librhift.so" .
    local t floor
    for t in device:141 queue:581 resource:192 pipeline:140 command:279 golden:645 limits:204; do
        floor=${t#*:}; t=${t%%:*}
        run gcc "${CFLAGS[@]}" -o "gpu_${t}_static" "$ROOT/tests/c/gpu/$t.c" "$OUT/lib/rhift.a"
        [ "$(needed "gpu_${t}_static")" = libc.so.6 ] || die "gpu_${t}_static NEEDED [$(needed "gpu_${t}_static")]; want [libc.so.6] (loader via pal::lib_open only)"
        gpu_run "$icd" "$d/gpu_${t}_static" "$t" "$floor"
        run gcc "${CFLAGS[@]}" -DRHIFT_DLL -o "gpu_${t}_so" "$ROOT/tests/c/gpu/$t.c" -L. -lrhift -Wl,-rpath,'$ORIGIN'
        [ "$(needed "gpu_${t}_so")" = 'libc.so.6 librhift.so' ] || die "gpu_${t}_so NEEDED [$(needed "gpu_${t}_so")]; want [libc.so.6 librhift.so]"
        gpu_run "$icd" "$d/gpu_${t}_so" "$t" "$floor"
    done
}
# H.2e never-abort: host-allocator failure sweep (RHIFT_TEST_ALLOC_SWEEP=1; docs/architecture/never-abort.md): every
# allocation call fails once alone and once with all later calls; status only (first deviation = OUT_OF_MEMORY), no
# trap, allocs == frees. abi_test (NONE) on rhift.a and on a --safe=no -O3 build; gpu resource + command + queue on
# lavapipe; --sweep adds gpu pipeline here and gpu present (X11 window) in s_present_sweep. Run limit: STEP_LIMIT x 3.
sweep_check() {  # sweep_check <file> <test> <floor key>
    at_least "^$2 alloc sweep: ([0-9]+) runs, 0 failed" "$1" "$3" || { die "$(grep -E 'FAIL' "$1" | head -10)"; return 1; }
    grep -E "^$2 alloc sweep" "$1"
}
s_alloc_sweep() {
    local d=$OUT/sweep; mkdir -p "$d"; cd "$d"
    c3 static-lib "${SRC[@]}" "${PAL_FLAGS[@]}" --safe=no -O3 -o rhift_unsafe
    local lib exe
    for lib in "$OUT/lib/rhift.a" "$d/rhift_unsafe.a"; do
        exe=$d/abi_sweep_$(basename "$lib" .a)
        run gcc "${CFLAGS[@]}" -o "$exe" "$ROOT/tests/c/abi_test.c" "$lib"
        RHIFT_TEST_ALLOC_SWEEP=1 run "$exe" < /dev/null > "$exe.txt" 2>&1 || die "$(basename "$exe") exit $?: $(grep -E 'FAIL|sweep:' "$exe.txt" | head -10)"
        sweep_check "$exe.txt" abi_test alloc_sweep_abi
    done
    local icd=${RHIFT_LVP_ICD:-/usr/share/vulkan/icd.d/lvp_icd.json} t rc
    [ -f "$icd" ] || die "lavapipe ICD manifest not found: $icd"
    local tests=(resource command queue)
    [ "$SWEEP_FULL" = 1 ] && tests+=(pipeline)
    for t in "${tests[@]}"; do
        exe=$d/gpu_sweep_$t
        run gcc "${CFLAGS[@]}" -o "$exe" "$ROOT/tests/c/gpu/$t.c" "$OUT/lib/rhift.a"
        rc=$(STEP_LIMIT=$((STEP_LIMIT * 3)) RHIFT_TEST_ALLOC_SWEEP=1 gpu_exec "$icd" "$exe")
        [ "$rc" -eq 0 ] || die "$(basename "$exe") exit $rc: $(grep -E 'FAIL|sweep:' "$exe.txt" | head -10)"
        sweep_check "$exe.txt" "gpu_$t" "alloc_sweep_gpu_$t"
    done
}
# VK-1.10: tests/c/gpu/present.c on lavapipe into an X11 window (Xlib surface; the test dlopens libX11.so.6). Display:
# $DISPLAY when its socket exists (path or Linux abstract; a real X server / WSLg with the socket mounted), else a
# private Xvfb on an abstract socket only (WSLg mounts /tmp/.X11-unix read-only; -displayfd picks a free display; its
# /tmp/.X<n>-lock, the one write outside build/linux/, goes away with it: killed at the end or by the EXIT trap), else
# SKIP (never RED for no display).
PRESENT_DISPLAY='' PRESENT_SKIP='' XVFB_PID=''
present_display() {
    local n=${DISPLAY:-}; n=${n#*:}; n=${n%%.*}
    if [ -n "${DISPLAY:-}" ] && { [ -S "/tmp/.X11-unix/X$n" ] || grep -q "@/tmp/.X11-unix/X$n\$" /proc/net/unix; }; then
        PRESENT_DISPLAY=$DISPLAY; return
    fi
    if ! command -v Xvfb > /dev/null; then
        PRESENT_SKIP="no X display (\$DISPLAY='${DISPLAY:-}' has no socket) and no Xvfb (install xvfb)"; return
    fi
    local fd=$OUT/xvfb.display
    Xvfb -displayfd 3 -screen 0 320x240x24 -nolisten tcp -nolisten unix -listen local 3> "$fd" > "$OUT/xvfb.log" 2>&1 &
    XVFB_PID=$!
    trap 'kill "$XVFB_PID" 2> /dev/null || true' EXIT
    local i
    for i in $(seq 50); do [ -s "$fd" ] && break; sleep 0.1; done
    if [ -s "$fd" ]; then PRESENT_DISPLAY=:$(tr -d '[:space:]' < "$fd"); return; fi
    PRESENT_SKIP="Xvfb did not start: $(grep -m1 -i 'error\|fail' "$OUT/xvfb.log" || tail -1 "$OUT/xvfb.log")"
    kill "$XVFB_PID" 2> /dev/null || true; XVFB_PID=''
}
# H.2c: the GPU runners above (tools/lib/linux_run.sh) against a stub test: one run, SKIP vs result from its output.
s_gate_runners() {
    bash "$ROOT/tests/gate/present_run_test.sh" < /dev/null > "$OUT/present_run_test.txt" 2>&1 || die "present_run_test exit $?: $(cat "$OUT/present_run_test.txt")"
    cat "$OUT/present_run_test.txt"
    at_least '^present_run_test: ([0-9]+) checks, 0 failed' "$OUT/present_run_test.txt" present_run_checks
}
# H.3i: the build-tree link scan (tools/lib/linux_contain.sh) against fixture trees in /tmp.
s_gate_links() {
    bash "$ROOT/tests/gate/linux_contain_test.sh" < /dev/null > "$OUT/linux_contain_test.txt" 2>&1 || die "linux_contain_test exit $?: $(cat "$OUT/linux_contain_test.txt")"
    cat "$OUT/linux_contain_test.txt"
    at_least '^linux_contain_test: ([0-9]+) checks, 0 failed' "$OUT/linux_contain_test.txt" linux_contain_checks
}
# H.3i: a link that appeared under build/linux during the run (planted, or made by a step) is red too.
s_links_after() {
    local hit
    hit=$(build_links "$OUT") || die "$hit"
}
s_gpu_present() {
    local d=$OUT/gpu; mkdir -p "$d"; cd "$d"
    local icd=${RHIFT_LVP_ICD:-/usr/share/vulkan/icd.d/lvp_icd.json}
    [ -f "$icd" ] || die "lavapipe ICD manifest not found: $icd"
    [ -f librhift.so ] || cp "$OUT/lib/librhift.so" .
    echo "display $PRESENT_DISPLAY"
    run gcc "${CFLAGS[@]}" -o gpu_present_static "$ROOT/tests/c/gpu/present.c" "$OUT/lib/rhift.a"
    [ "$(needed gpu_present_static)" = libc.so.6 ] || die "gpu_present_static NEEDED [$(needed gpu_present_static)]; want [libc.so.6] (libX11 via dlopen)"
    present_run "$icd" "$d/gpu_present_static"
    run gcc "${CFLAGS[@]}" -DRHIFT_DLL -o gpu_present_so "$ROOT/tests/c/gpu/present.c" -L. -lrhift -Wl,-rpath,'$ORIGIN'
    [ "$(needed gpu_present_so)" = 'libc.so.6 librhift.so' ] || die "gpu_present_so NEEDED [$(needed gpu_present_so)]; want [libc.so.6 librhift.so]"
    present_run "$icd" "$d/gpu_present_so"
}
# H.2e --sweep: tests/c/gpu/present.c alloc sweep into the present step's X11 window (no usable display: the test's
# own "SKIP present:" + no sweep line = SKIP, kept in $OUT/present.skip like present_run).
s_present_sweep() {
    local d=$OUT/sweep; mkdir -p "$d"; cd "$d"
    local icd=${RHIFT_LVP_ICD:-/usr/share/vulkan/icd.d/lvp_icd.json} exe=$d/gpu_sweep_present rc
    run gcc "${CFLAGS[@]}" -o "$exe" "$ROOT/tests/c/gpu/present.c" "$OUT/lib/rhift.a"
    rc=$(STEP_LIMIT=$((STEP_LIMIT * 3)) DISPLAY=$PRESENT_DISPLAY RHIFT_TEST_ALLOC_SWEEP=1 gpu_exec "$icd" "$exe")
    if [ "$rc" -eq 0 ] && grep -q 'SKIP present:' "$exe.txt" && ! grep -q 'alloc sweep' "$exe.txt"; then
        echo "$(basename "$exe"): $(grep -m1 -o 'SKIP present: .*' "$exe.txt")" >> "$OUT/present.skip"
        return 0
    fi
    [ "$rc" -eq 0 ] || die "$(basename "$exe") exit $rc: $(grep -E 'FAIL|sweep:' "$exe.txt" | head -10)"
    sweep_check "$exe.txt" gpu_present alloc_sweep_gpu_present
}

step 'gate GPU runners: one run, SKIP vs result from its output (tests/gate/present_run_test.sh)' s_gate_runners
step 'gate build-tree links: symlink / hard link refused (tests/gate/linux_contain_test.sh)' s_gate_links
step 'toolchain: gcc + binutils + pinned Linux c3c (fetch, sha256, version)' s_toolchain
if [ -f "$OUT/c3c-path.txt" ]; then
    C3C=$(cat "$OUT/c3c-path.txt")
    step 'POSIX externs + layouts + constants match glibc (gcc posix_check.c)' s_posix_check
    step 'build rhift.a + librhift.so (no stdlib; .so exports rhift_get_api only, NEEDED libc)' s_build
    step 'no-stdlib harness (safe + --safe=no -O3) + no-cwd .so search' s_nostd
    step 'own panic → stderr + SIGILL trap (contract, bounds)' s_panic
    step 'C3 unit tests, stdlib runner (safe + --safe=no -O3)' s_unit
    step 'POSIX Event: fd = -1 sentinel (RLIMIT_NOFILE 0) + poll EINTR retry (gcc host)' s_event
    step 'C ABI test via rhift.h (gcc -std=c11 -Werror): static + shared' s_abi
    [ -f "$XLIB_H" ] || echo "SKIP real Xlib Window / VisualID check: $XLIB_H not found (install libx11-dev)"
    step 'gcc layout checks: rhift.h pins (layout_abi.c) + Vulkan bindings vs SDK (layout_vulkan.c) + GPU test blob sha256 (blob_check.c)' s_layout
    step 'Vulkan 1.3 probe on Mesa lavapipe (PAL-loaded libvulkan.so.1)' s_vulkan
    if ! grep -qs '"name": *"VK_LAYER_KHRONOS_validation"' /usr/share/vulkan/explicit_layer.d/*.json; then
        echo 'SKIP Vulkan DEBUG checks on lavapipe: VK_LAYER_KHRONOS_validation not installed (vulkan-validationlayers)'
    fi
    step 'GPU device + queue + resource + pipeline + command + golden + limits tests on Vulkan lavapipe (tests/c/gpu/{device,queue,resource,pipeline,command,golden,limits}.c, gcc): static + shared' s_gpu_vulkan
    if [ "$SWEEP_FULL" = 1 ]; then
        step 'host-allocator failure sweep, full (abi_test safe + --safe=no -O3; gpu resource + command + queue + pipeline on lavapipe)' s_alloc_sweep
    else
        step 'host-allocator failure sweep, subset (abi_test safe + --safe=no -O3; gpu resource + command + queue on lavapipe; --sweep: + pipeline + present)' s_alloc_sweep
    fi
    present_display
    if [ -n "$PRESENT_DISPLAY" ]; then
        step "GPU present test on Vulkan lavapipe into an X11 window (DISPLAY $PRESENT_DISPLAY${XVFB_PID:+, Xvfb}): static + shared" s_gpu_present
        if [ "$SWEEP_FULL" = 1 ]; then
            step "host-allocator failure sweep: gpu present on Vulkan lavapipe (DISPLAY $PRESENT_DISPLAY${XVFB_PID:+, Xvfb})" s_present_sweep
        fi
        if [ -f "$OUT/present.skip" ]; then sed 's/^/SKIP GPU present test on Vulkan lavapipe (/; s/: SKIP present: /): /' "$OUT/present.skip"; fi
    else
        echo "SKIP GPU present test on Vulkan lavapipe: $PRESENT_SKIP"
    fi
    if [ -n "$XVFB_PID" ]; then kill "$XVFB_PID" 2> /dev/null || true; wait "$XVFB_PID" 2> /dev/null || true; fi
fi
step 'build tree after the run: no symlink / hard-linked file under build/linux' s_links_after
if [ $PASSED -eq $TOTAL ] && [ $TOTAL -ge 15 ]; then echo "check-linux: GREEN $PASSED/$TOTAL"; exit 0; fi
echo "check-linux: RED $PASSED/$TOTAL"; exit 1

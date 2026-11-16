# Linux gate run helpers (tools/check-linux.sh; sourced, also by tests/gate/present_run_test.sh, H.2c). Needs
# STEP_LIMIT; the GPU helpers need OUT (present SKIP log).
run() { timeout --kill-after=5 "$STEP_LIMIT" "$@"; }
die() { echo "$*" >&2; return 1; }
# expect <regex> <file>: file has a line matching (grep -E); else fail with its matching / last lines.
expect() { sed -i 's/\x1b\[[0-9;]*m//g' "$2"; grep -Eq "$1" "$2" || die "output lacks /$1/: $(grep -Ei 'fail|error' "$2" | head -5 || tail -5 "$2")"; }

# gpu_exec <icd> <exe>: one run of a backend-neutral GPU test on lavapipe (output in <exe>.txt), prints its exit code.
# DISPLAY comes from the caller's environment.
gpu_exec() {
    local icd=$1 exe=$2 rc=0
    VK_DRIVER_FILES=$icd VK_ICD_FILENAMES=$icd RHIFT_TEST_BACKEND=vulkan RHIFT_TEST_ADAPTER=warp RHIFT_GOLDEN_RECORD= \
        run "$exe" < /dev/null > "$exe.txt" 2>&1 || rc=$?
    echo "$rc"
}
# gpu_verify <exe> <test> <floor> <rc>: the run's exit code + output pass (>= floor checks, 0 failed, device ran).
gpu_verify() {
    local exe=$1 test=$2 floor=$3 rc=$4
    [ "$rc" -eq 0 ] || { die "$(basename "$exe") exit $rc: $(grep -E "FAIL|ERROR|gpu_$test" "$exe.txt" | head -10)"; return 1; }
    cat "$exe.txt"
    grep -Eo "gpu_$test: [0-9]+ checks, 0 failed \(backend vulkan, adapter warp, debug (on|off), device ran, 0 errors" "$exe.txt" | awk -v f="$floor" '{exit !($2 >= f)}' || { die "$(basename "$exe"): want >= $floor checks, 0 failed, device ran, 0 errors: $(tail -3 "$exe.txt")"; return 1; }
    expect 'testing adapter [0-9]+: llvmpipe' "$exe.txt" || return 1
    expect 'live-object check: 0 leaked \(own counts' "$exe.txt" || return 1
    if grep -q 'debug on' "$exe.txt"; then expect 'live-object check: 0 leaked \(own counts \+ validation layer\)' "$exe.txt" || return 1; fi
    if [ "$test" = golden ]; then expect 'goldens 17 compared, 0 recorded' "$exe.txt" || return 1; fi  # record mode cleared above
}
gpu_run() {
    local icd=$1 exe=$2 test=$3 floor=$4
    gpu_verify "$exe" "$test" "$floor" "$(gpu_exec "$icd" "$exe")"
}
# The present test may find no usable display (stale socket, X auth refused, libX11.so.6 missing): exit 0 +
# "SKIP present:" + "device skipped" = SKIP (reason kept in $OUT/present.skip, printed after the step), not RED.
# H.2c: one run, classified from its own output; a failed run is RED, never retried (a retry hid a flaky failure).
present_run() {
    local icd=$1 exe=$2 rc
    rc=$(DISPLAY=$PRESENT_DISPLAY gpu_exec "$icd" "$exe")
    if [ "$rc" -eq 0 ] && grep -q 'SKIP present:' "$exe.txt" &&
        grep -Eq 'gpu_present: [0-9]+ checks, 0 failed \(backend vulkan, adapter warp, debug (on|off), device skipped, 0 errors' "$exe.txt"; then
        echo "$(basename "$exe"): $(grep -m1 -o 'SKIP present: .*' "$exe.txt")" >> "$OUT/present.skip"
        cat "$exe.txt"
        return 0
    fi
    gpu_verify "$exe" present 2339 "$rc" || return 1
    expect 'goldens 1 compared' "$exe.txt"
}

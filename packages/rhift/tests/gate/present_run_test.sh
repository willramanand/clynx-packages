#!/usr/bin/env bash
# H.2c: Linux gate GPU runners (tools/lib/linux_run.sh: gpu_run, present_run) against a stub test exe. present_run
# must run the test once and classify SKIP vs result from that run's output: a failing run is RED, never retried.
# Usage: present_run_test.sh [lib] (default: the repo's tools/lib/linux_run.sh). Fixtures under $TMPDIR (the gate
# sets it below build/linux/). Prints "present_run_test: N checks, F failed"; exit = F (gate floor on N).
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
LIB=${1:-$ROOT/tools/lib/linux_run.sh}
STEP_LIMIT=30
W=$(mktemp -d "${TMPDIR:-/tmp}/present-run-test.XXXXXX")
trap 'rm -rf "$W"' EXIT
OUT=$W PRESENT_DISPLAY=:77
. "$LIB"
CHECKS=0 FAILED=0
ok() { CHECKS=$((CHECKS + 1)); }
bad() { CHECKS=$((CHECKS + 1)); FAILED=$((FAILED + 1)); echo "present_run_test FAIL $*"; }

# Stub test: one line per run in $W/runs; prints the output of scenario $1 for run n (flaky = fail first, pass after).
cat > "$W/stub" <<'EOF'
#!/usr/bin/env bash
w=$(dirname "$0"); echo run >> "$w/runs"; n=$(wc -l < "$w/runs")
[ "${RHIFT_TEST_BACKEND:-}" = vulkan ] && [ -n "${VK_DRIVER_FILES:-}" ] || { echo 'stub: test env missing'; exit 3; }
[ "$STUB_TEST" != present ] || [ "${DISPLAY:-}" = :77 ] || { echo "stub: DISPLAY '${DISPLAY:-}'"; exit 3; }
pass() {
    echo 'testing adapter 0: llvmpipe (LLVM 17)'
    echo 'live-object check: 0 leaked (own counts)'
    echo 'goldens 1 compared, 0 recorded'
    echo "gpu_$STUB_TEST: 1900 checks, 0 failed (backend vulkan, adapter warp, debug off, device ran, 0 errors)"
}
skip() {
    echo 'SKIP present: no usable X display'
    echo "gpu_$STUB_TEST: 3 checks, 0 failed (backend vulkan, adapter warp, debug off, device skipped, 0 errors)"
}
case $STUB_MODE in
    pass) pass ;;
    skip) skip ;;
    skip-exit1) skip; exit 1 ;;
    fail) echo "gpu_$STUB_TEST: 1900 checks, 1 failed (FAIL frame 3)"; exit 1 ;;
    flaky) if [ "$n" -eq 1 ]; then echo "gpu_$STUB_TEST: 1900 checks, 1 failed (FAIL frame 3)"; exit 1; fi; pass ;;
    low) echo "gpu_$STUB_TEST: 5 checks, 0 failed (backend vulkan, adapter warp, debug off, device ran, 0 errors)" ;;
esac
EOF
chmod +x "$W/stub"

# case <name> <fn> <test> <mode> <want: ok|red> <want skip lines>: run like a gate step (errexit subshell).
case_() {
    local name=$1 fn=$2 test=$3 mode=$4 want=$5 skips=$6 rc=0 runs n
    rm -f "$W/runs" "$W/present.skip" "$W/stub.txt" "$W/stub.skip.txt"
    # As tools/check-linux.sh step(): not `( ... ) || rc=$?`, which turns errexit off inside the subshell.
    ( set -euo pipefail; export STUB_MODE=$mode STUB_TEST=$test
      if [ "$fn" = present_run ]; then present_run /icd.json "$W/stub"; else gpu_run /icd.json "$W/stub" "$test" 1794; fi
    ) > "$W/log" 2>&1
    rc=$?
    if [ "$want" = ok ] && [ $rc -ne 0 ]; then bad "$name: red (exit $rc), want ok: $(tail -3 "$W/log")"; else ok; fi
    if [ "$want" = red ] && [ $rc -eq 0 ]; then bad "$name: passed, want red: $(tail -3 "$W/log")"; else ok; fi
    runs=$(cat "$W/runs" 2> /dev/null | wc -l)
    if [ "$runs" -ne 1 ]; then bad "$name: test ran $runs times, want exactly 1 (no retry)"; else ok; fi
    n=$(cat "$W/present.skip" 2> /dev/null | wc -l)
    if [ "$n" -ne "$skips" ]; then bad "$name: $n present.skip line(s), want $skips"; else ok; fi
}
case_ 'present: pass'                 present_run present pass       ok  0
case_ 'present: SKIP (no display)'    present_run present skip       ok  1
case_ 'present: SKIP output, exit 1'  present_run present skip-exit1 red 0
case_ 'present: fail'                 present_run present fail       red 0
case_ 'present: flaky (fail, retry would pass)' present_run present flaky red 0
case_ 'present: below floor'          present_run present low        red 0
case_ 'gpu_run: pass'                 gpu_run     queue   pass       ok  0
case_ 'gpu_run: fail'                 gpu_run     queue   fail       red 0
case_ 'gpu_run: device skipped is no pass' gpu_run queue  skip       red 0

echo "present_run_test: $CHECKS checks, $FAILED failed"
exit "$FAILED"

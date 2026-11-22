#!/usr/bin/env bash
# H.3i: tools/lib/linux_contain.sh build_links (the standalone tools/check-linux.sh build-tree scan) against fixture
# trees. Fixtures live in a private mktemp dir under /tmp, never the repo's build/ (a leftover link there would red
# both gates). Prints "linux_contain_test: N checks, F failed"; exit = F (gate floor linux_contain_checks on N).
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
. "$ROOT/tools/lib/linux_contain.sh"
BASE=$(mktemp -d /tmp/rhift-links.XXXXXX) || { echo 'linux_contain_test: mktemp failed'; exit 1; }
trap 'rm -rf "$BASE"' EXIT
CHECKS=0 FAILED=0
n=0
fresh() { n=$((n + 1)); d=$BASE/t$n; mkdir -p "$d/tree/a/b" "$d/outside"; echo x > "$d/tree/a/b/plain.o"; }  # sets $d
# check <name> <want: ok | regex of the refusal> <dir>
check() {
    local name=$1 want=$2 dir=$3 out rc=0
    CHECKS=$((CHECKS + 1))
    out=$(build_links "$dir") || rc=$?
    if [ "$want" = ok ]; then
        [ $rc -eq 0 ] && return 0
        echo "linux_contain_test FAIL $name: refused ($out), want pass"
    else
        [ $rc -ne 0 ] && grep -Eq "$want" <<< "$out" && return 0
        echo "linux_contain_test FAIL $name: rc $rc output '$out', want refusal /$want/"
    fi
    FAILED=$((FAILED + 1))
}

fresh; check 'plain tree' ok "$d/tree"
check 'missing dir' ok "$BASE/none"
fresh; echo keep > "$d/outside/victim"; ln "$d/outside/victim" "$d/tree/a/b/rhift.a"
check 'hard link to a file outside the tree' '^hard-linked file \(link count 2\): .*/tree/a/b/rhift.a$' "$d/tree"
[ "$(cat "$d/outside/victim")" = keep ] || { echo 'linux_contain_test FAIL victim changed'; FAILED=$((FAILED + 1)); }
CHECKS=$((CHECKS + 1))
fresh; ln "$d/tree/a/b/plain.o" "$d/tree/a/twin.o"
check 'hard link pair inside the tree' '^hard-linked file \(link count 2\)' "$d/tree"
fresh; ln "$d/tree/a/b/plain.o" "$d/tree/a/twin.o"; rm "$d/tree/a/twin.o"
check 'other name removed (link count back to 1)' ok "$d/tree"
fresh; ln -s "$d/outside" "$d/tree/a/b/gpu"
check 'nested directory symlink' '^symlink: .*/tree/a/b/gpu$' "$d/tree"
fresh; echo x > "$d/outside/f"; ln -s "$d/outside/f" "$d/tree/lib.so"
check 'file symlink' '^symlink: .*/tree/lib.so$' "$d/tree"
fresh; ln -s /nonexistent "$d/tree/dangling"
check 'dangling symlink' '^symlink: ' "$d/tree"
fresh; ln -s "$d/outside" "$d/linked"
check 'tree root itself a symlink' '^symlink: .*/linked$' "$d/linked"
fresh; mkfifo "$d/tree/a/b/rhift.a"
check 'FIFO under the tree' '^special file \(fifo\): .*/tree/a/b/rhift.a$' "$d/tree"
fresh; python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$d/tree/a/sock"
check 'socket under the tree' '^special file \(socket\): .*/tree/a/sock$' "$d/tree"

echo "linux_contain_test: $CHECKS checks, $FAILED failed"
exit $FAILED

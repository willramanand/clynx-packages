# Linux gate build-tree containment (H.3i; sourced by tools/check-linux.sh and tests/gate/linux_contain_test.sh).
# The Linux port of tools/lib/contain.ps1 Assert-NoReparse: the tree must hold plain dirs + files only. A symlink
# redirects writes; a hard link (regular file, link count > 1) is no link to `-L`, but a tool that rewrites the file in
# place (gcc -o, cp over it, a test's own output) writes the other name's data too, which may live outside the repo.
# check.ps1 scans build/ before it starts WSL; a standalone `bash tools/check-linux.sh` needs its own scan.

# Review H.3i: anything else that is not a plain dir / file (FIFO, socket, device node) is refused too: a write to a
# FIFO blocks the gate, one to a device node writes the device.
# build_links <dir>: prints the first symlink / hard-linked regular file / special file under <dir> (<dir> itself
# included; never followed) and returns 1; returns 0 when there is none or <dir> does not exist. A find error is a refusal too.
build_links() {
    local dir=$1 hit
    [ -e "$dir" ] || [ -L "$dir" ] || return 0
    hit=$(find "$dir" \( -type l -o -type f -links +1 -o ! \( -type f -o -type d \) \) -print -quit) || { echo "find failed under $dir"; return 1; }
    [ -z "$hit" ] && return 0
    if [ -L "$hit" ]; then echo "symlink: $hit"
    elif [ -f "$hit" ]; then echo "hard-linked file (link count $(stat -c %h "$hit")): $hit"
    else echo "special file ($(stat -c %F "$hit")): $hit"; fi
    return 1
}

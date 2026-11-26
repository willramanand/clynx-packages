# stdx (vendored)

C3 data-structure / memory / threading / profiling library (`stdx.c3l`), vendored byte-exact from
`github.com/willramanand/c3-stdx` (private, same owner) at the commit in `provenance.json`; no LICENSE file yet (decision D5).
Update: `git -C <stdx> archive <commit> stdx.c3l | tar -x -C third_party/stdx`, regenerate `provenance.json`
(sha256 + git blob per file, new commit), run `tests/tools/test_stdx_vendor.py`. Never edit files in place.

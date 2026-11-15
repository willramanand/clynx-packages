# Rhift status

Current: M0. 0.1 + 0.2 merged; gate `pwsh -NoProfile -File tools/check.ps1` 9/9 green (~10 s).
0.2 merged on reviewer PASS + builder red proofs; 2nd verifier stopped by user (fetch-deps goes away in 0.2b).
Next: 0.2b no-stdlib probe + platform interface (PAL) — `docs/architecture/m0-foundation.md` §Step 0.2b, M0-OC8.
Pass → C3 stays (user prefers C3 long term), stdx + fetch-deps removed. Hard fail, no workaround → C11, tell user.
0.2b reviewer must re-check gate clean/fresh-artifact logic (25efe7d, de47613; never independently verified).
Then 0.3 ABI core (static + DLL both: size-first desc + versioned table tests).
Toolchain: `tools/c3c.ps1` (0.8.5_1, hash-checked). c3c bug: lib + absolute `-o` fails → build from output dir.
Lanes: max 2 builders in parallel (user 2026-11-15), each own worktree; reviewer/verifier per lane.

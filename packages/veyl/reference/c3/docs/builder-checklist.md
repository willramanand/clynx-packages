# Builder self-check (run before reporting done)

Each item here caused an extra review or verifier round earlier. Check all of them before you hand off; the
reviewer will treat a miss as a finding.

1. **Line endings.** core.autocrlf=true on this machine. A generated, hashed or byte-compared file needs an
   `eol=lf` rule (or `-text`) in `.gitattributes`. Golden tests pass on a fresh checkout, not only in your tree.
2. **Every cap and guard has a red test.** Each new limit, bounds check or refusal gets a test that fails when you
   remove it (show the failure once), plus edge tests at limit-1, limit and limit+1.
3. **Untrusted input** (bundle bytes, files, clipboard, IPC, UIA): check sizes and counts before you index or
   allocate; no unchecked casts that narrow a value; error paths free what they took.
4. **Docs match code.** Normative rules (cost tables, error codes, format words) change in the design doc in the same
   branch. New error codes go in the code table.
5. **Commits.** Use focused conventional commits. Each commit builds on its own and has no attribution trailers.
   Do not push.
6. **Gates.** Run the -Fast edit-loop checks directly. Run full suites, optimized, -Mutation and pixel checks
   through `pwsh tools/with-gate-lock.ps1 -Run '<cmd>'`. Report counts.
   `tools/check*.ps1` print one PASS line (or the failure tail) and keep the full output in `build/gate-logs/<gate>.log`;
   `-Verbose` or `PTAH_GATE_VERBOSE=1` shows everything. Not wrapped (their output is the measurement):
   `check-prototype-idle`, `check-prototype-timing`, `check-prototype-preview`, `check-floor-probes`, `check-native-idle`.
   `python -I tools/gates-for-diff.py` lists the gates your diff needs (paths no rule names fall back to
   `tools/check.ps1`); `--run` runs them, one summary line each.
7. **Merge-ready.** `git merge-tree --write-tree master HEAD` is clean, or list the conflicts. `git diff --check`
   is clean.
8. **Report.** Report in caveman: commits, gates with counts, deviations from the brief, and anything left undone.
   Do not claim checks you did not run.

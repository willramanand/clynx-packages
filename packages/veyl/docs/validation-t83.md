# T83: provisional scroll settling

Executed headlessly on Windows x64, 2026-11-10. Pending logical position survives
unfinished/zero-height measurements and end requests settle when required rows
become ready. The full list facade and full port remain incomplete.

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading, without the project's native window/DirectWrite/wgpu
backend. This does not establish native macOS/Linux support.

tools/check.ps1 -Headless passes generated/data/ABI checks, five tooling tests,
fake native adapters, actual DirectWrite/WIC CPU checks, optimized checked/
unchecked suites and 33 intended compile-time rejections. Final application/check
binaries are rebuilt with compiler checks enabled.

tests/unit/variable_pending.c3 covers:

- Logical row 16 at within distance 15 surviving an unfinished zero-height hint,
  temporary maximum 335 versus natural maximum 320, repeated and zero-viewport
  frames, and final ready dimensions restoring natural bounds/hit geometry.
- Final smaller ready height clamping the saved distance only when ready.
- Hint-filled pending end viewport, horizontal preservation, ready settlement,
  vertical cancellation and preservation of a newer explicit request revision.
- Appended rows settling an end viewport despite an unrelated provisional ALL
  item outside the viewport.
- Painted abort and sample/actual faults preserving cache, offset and pending
  intent; temporary App resource counts recover. Compatible new-tree/cached
  frames retain intent, completed cached dimensions settle it, insertion maps its
  model-local identity, and removal/reset retire it.
- Fault injection into an affected tracked lease: failed input admission leaves
  slots, pending request and end metadata unchanged.
- A small keyed target inside a tall provisional row. Exact alignment waits for
  readiness. The regression first failed on settlement because one neighboring
  short row did not cover the final viewport; viewport-height neighbor sampling
  and row-span coverage now produce complete hits.

Earlier readiness fixtures now expect frontier work to wait while a viewport is
unfinished. Existing list/layout/ownership/text/image/input suites continue to
run. No native windows, input injection, clipboard access or GPU presentation
occurs. Real IME/accessibility, live list review, broad correctness/performance
and other-platform qualification remain unrun.

Temporary pixel range extension is bounded by known content; pending logical
offset is separate from actual geometry and can remain retained while hint bounds
clamp physical position. This is not native overscroll or full gesture behavior.
Follow-tail, proportional anchors, offscreen focus, retained callback/list facade
and undiscovered-frontier input policy remain. Explicit ownership does not imply
implicit retain, compiler-enforced moves or memory safety.

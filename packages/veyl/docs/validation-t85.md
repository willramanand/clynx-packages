# T85: shared measurement values and dynamic Taffy callbacks

T87 later corrects the initial nonnegative available-space guard: Taffy can
produce finite negative content constraints when padding exceeds box size.
Known/result dimensions remain nonnegative. See [T87 validation](validation-t87.md).

Executed headlessly on Windows x64, 2026-11-10. Shared C3 measurement values now
compile in the production source groups. The isolated exact-version bridge can
invoke real fallible C3 callbacks with typed caller state. Production still uses
the previous layout path; this is the measurement boundary for its replacement.

## Executed checks

`tools/check-taffy.ps1` and `-Unchecked` pass offline with Taffy 0.15.0 and the
existing pinned package hash checks. ABI revision 2 adds private measurement and
available-space packets, a callback pointer and a call-scoped borrowed context.
Packet sizes/alignments agree across Rust/C3. The original V116 layout checks
continue to pass. The final proof executable is rebuilt with checks enabled.

`experiments/taffy-bridge/c3/measure_checks.c3` verifies:

- A C3 callback computes 200×10 max-content, 20×100 min-content and 50×40
  definite-space rectangles from the same wrapping model.
- A child with known width 80 returns height 30; that measured height propagates
  to its parent. Copied leaf index and known dimensions reach the typed callback.
- An original C3 callback fault is returned unchanged. A nonfinite callback
  result becomes `INVALID_MEASUREMENT`. Further user callbacks are suppressed
  and no geometry is published in either case.
- A later leaf failure after earlier successful measurements still preserves
  the entire output tree. A new call then succeeds after failure; extra output
  capacity remains untouched.
- Invalid available space and missing typed context reject before invoking the
  callback. Native validation also rejects malformed space and a callback that
  reports success with an infinite result, preserving output.
- A deliberately malformed native enum packet is rejected by the C3 trampoline
  before converting its ordinal to an enum or calling user code.

`tests/unit/layout_measurement.c3` verifies shared definite/min/max-content values,
known zero versus unknown, canonical unknown/indefinite payloads, forged enum
ordinals and negative/nonfinite input/result rejection. The forged enum fixture
first triggered a checked C3 cast panic before reaching validation; writing its
integer representation now tests the runtime guard in both compiler modes. The
private decoder independently checks ordinals before conversion.

`tools/check-portable.ps1` and `-Unchecked` pass sequentially. The shared suite
uses test adapters and standard-library threads, without the native window/text/
GPU backend. `tools/check.ps1 -Headless` passes generated/data/ABI checks, seven
tooling tests, fake native adapters, actual DirectWrite/WIC CPU checks, optimized
checked/unchecked shared/native suites and 33 intended compile-time rejections.
The final production application/check binaries are rebuilt with checks enabled.

## Contract and remaining work

`ui::layout` exposes copied C3 constraints and results only. The generic probe
frontend borrows `ContextType*` and a fallible C3 callback for a synchronous call;
the private trampoline catches optional faults, validates result dimensions and
records the first failure. Rust never retains the callback or context. Temporary
packets/trees/results are explicitly freed; output publishes only on success.
Caller callback side effects remain visible and are not transactionally undone.
There is no implicit retain, compiler-enforced move or memory-safety claim.

The wrapping fixture is a deterministic measurement model, not actual rich text
shaping. Production layout ownership/IDs, complete style conversion, root auto
fill, DPI snapping, text/image service routing and frame/list rollback integration
remain. New custom elements/views, window dependencies and broader core features
are still required. No windows, user input injection, clipboard interoperability
or GPU presentation ran. Real IME/accessibility, broad performance/platform
qualification and macOS/Linux implementation remain unclaimed.

# T10: ordered input and keyed focus — 2026-11-09

Executed on Windows x64 with C3 0.8.5_1 and wgpu-native v29.0.1.1. This completes
the recorded T5 input/focus slice, not the entire T5 port. The GPU binding, shader
and quad submission boundary remain unchanged. Public input is now typed C3
values; the private native queue has 128 records, each 36 bytes, in a 4644-byte
snapshot. Thirty-six C/C3 layout and constant facts verify the boundary.

`./tools/check.ps1` passes:

- All existing ownership/entity/element/scroll checks, generated drift/stub
  regression, 768 GPU ABI facts, 194 defaults and negative compile fixtures.
- Real Win32 message-pump checks for multiple clicks and moves in one poll, each
  press/release position, no synthetic cancel during normal release, capture
  cancellation, individual fractional/signed wheel positions, key repeat flags,
  focus/resize order, queue draining and latched overflow.
- Native normalization rejects invalid later packets, key/modifier ranges, count
  overflow and nonfinite batch headers. Overflow rejects publication of a partial
  typed batch. Public batch slice length remains checked.
- Forward/reverse/wrapped visible Tab order, ignored Tab repeat, keyed focus and
  held activation across reorder, Enter/Space release activation exactly once,
  orphan keyup rejection, Control shortcut rejection, focus-change/blur/refocus
  cancellation, action replacement, disabled/nonfocusable/removed/clipped targets
  and stale identity reuse.
- Aborted frames preserve committed focus. Focus outlines remain in the target's
  clip. A one-target Tab wrap cancels a hold. Disable/re-enable cannot resurrect
  a pointer press from before the disabled frame.
- Ordered dispatch uses each edge's position and sees rebuilt geometry before a
  later event. Capture cancellation and resize cannot fabricate an activation.
- All C3 checks pass with compiler safety disabled. Final binary rebuilt with
  safety enabled; native C uses `/W4 /WX`. Three real GPU frames, zero GPU errors.

Native computer-use review observed:

1. Tab outlined Increment; Enter incremented to 1 and delivered one notification.
2. Tab outlined Reset; Space reset to 0 and advanced its local count.
3. Shift+Tab returned to Increment; a repeated pointer click produced two actions.
4. Pointer activation of Swap changed order and focused Swap. Shift+Tab then
   selected Increment in its new position; Space incremented again.
5. Pointer selection focused row 1. Wheel scrolling fully clipped it and removed
   its focus outline. Tab restarted at the first visible control in the new order.
6. Enter activated that Reset. Observer deliveries reached 8; button local counts
   were Increment 4 and Reset 2.
7. Escape closed normally. Log: 154 frames, zero GPU errors. Subsequent window
   inventory showed no demo window. Frame count is not a performance measurement.

Native review preceded the final disable/re-enable eligibility correction; the
final safe/unchecked checks exercise that guard. The one-target Tab bug and missing
finite-header guard are recorded in SPEC.md alongside the pointer eligibility fix.

The queue's capacity is an explicit limit, not a demonstrated throughput budget.
Overflow stops dispatch and requires window recreation; there is no loss-tolerant
recovery API. Each dirty event can trigger a CPU rebuild; no performance claim is
made. Four keys, primary pointer and vertical wheel input are supported. Full key
mapping, text/IME, key-binding contexts/propagation, custom tab indices, automatic
scroll-to-focus, modal focus, accessibility and cross-platform adapters remain.
Tree/container lifetime and borrowed-slice requirements still apply; there are no
compiler-enforced borrows, automatic destructors or cross-thread ownership claims.

# T69: two-axis scrolling and horizontal wheel input

Executed headlessly on Windows x64, 2026-11-10. Containers now opt into horizontal,
vertical or both scroll axes. Typed scalar/vector requests preserve independent
signed ranges and residuals. Windows horizontal-wheel packets pass through the
private adapter without changing prior event IDs or native packet layout.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with test platform
adapters, without project window, DirectWrite or wgpu backends. These do not
establish native macOS/Linux support. `tools/check.ps1 -Headless` passes generated-
source/data/ABI checks, five tooling tests, private fake native-adapter checks,
optimized checked/unchecked C3 suites and the existing 31 intended compile-time
rejections. Final native application/check binaries are rebuilt with compiler
checks enabled.

`tests/unit/scroll_xy.c3` executes:

- Independent x-only/y-only queries and disabled-axis pass-through. Keyed x
  offsets survive rebuilds, while shrink or axis disable clamps only on commit.
  Aborted candidates retain prior ranges, offsets, paint and input geometry.
- Signed leading ranges for reversed rows and reversed wrapped columns, complete
  leading-content reachability, direction-change clamps, trailing margins and
  positive/negative clamp residuals.
- A diagonal request consumes both axes before marking geometry stale. Invalid
  second components preserve both offsets. A later scalar request rejects until
  rebuild. Layout remains unscrolled; prepaint translates descendants while the
  scroller itself stays fixed. Both signs clamp independently.
- Nested x-only, y-only and both-axis scrollers pass each remaining component to
  eligible ancestors. Saturated inner axes retain their own offset while outer
  axes consume residuals independently. Test-forged stale ancestor identity and
  malformed parent cycle fail before staged offsets publish.
- A diagonal image crop remaps both UV axes. Legacy glyphs, rounded geometry,
  focus outline and hit bounds share the same viewport clip. Original translated
  rounded-shape coordinates remain intact. GPU scene validation executes on
  those CPU-generated values without presenting GPU frames.
- Large x offsets expose float quantization: accepted distance is bounded by the
  actual float input, preserving residual sign even if stored offset movement
  rounds up by an ULP.
- Fractional horizontal wheel dispatch, sign, standalone-modifier suppression
  and pending-chord cancellation. Consumed horizontal motion cancels held
  pointer/key activation and suppresses stale pointer release.

`tests/platform/windows/wheel_packets.c` executes the helper used by the real
window procedure with a fake coordinate service. It verifies mixed vertical/
horizontal event order, appended kind 20, negative screen coordinates, client
conversion, signed fractional detents, copied modifiers, no text/ticket fields
and unchanged output on conversion/admission failure. It creates no window and
sends no messages or input. The Windows C3 normalization suite verifies copied
mixed-axis packets and whole-batch rollback after malformed later wheel data.

`tests/platform/windows/text_field.c3` additionally uses actual DirectWrite CPU
shaping/rasterization to verify that diagonal container movement translates a
focused field's caret and text-hit coordinates together. The copied composing
IME target matches that translated clipped caret; no IME API is invoked by this
fixture. Stale caret queries reject between motion and rebuild.

Existing vertical scroll/layout/input, ownership and task suites continue to run.
No real wheel device, live message delivery, interactive window/input/GPU review,
touch/precision gestures, broad stress/performance, accessibility, real IME or
other-platform qualification is claimed.

## Values, routing and geometry

Element.scroll_x/scroll_y opt into independent axes; scroll_xy enables both.
scroll_info remains vertical and scroll_info_x returns the horizontal
ScrollInfo { offset, limit, minimum }. Tree.scroll retains its scalar y contract;
scroll_horizontal is its x counterpart. scroll_by accepts ScrollDelta { x, y }
and returns ScrollResult2D with componentwise consumed/remaining values.
Positive x/y pixels move content left/up. A disabled axis passes its distance.

Routing begins at the deepest visible scroll region under the pointer. Each
axis consumes only within its own range, then passes residual along the same
ancestor chain. Offsets stage locally until the whole request validates. Any
accepted motion cancels held activation, invalidates the app and blocks further
geometry input until successful commit. Runtime guards remain ordinary branches
with compiler checks disabled.

Direct-child border and margin envelopes measure both ranges, including signed
leading horizontal overflow for reversed rows/column wrapping. Candidate clamps
and cumulative x/y translation feed common clips, paint, text/image origins,
focus and hits. Axis disable resets only that candidate axis; root own offsets
translate descendants, not the root box. There are no new retained resource
owners or raw platform handles in these public values.

Input.Kind.WHEEL_HORIZONTAL appends to prior ordinals. Its delta remains signed
detents: Windows positive horizontal rotation scrolls right, while the existing
vertical convention remains positive-up. Tree.dispatch maps each detent to
48 pixels with the appropriate axis/sign, retaining prototype sensitivity rather
than claiming native line/page settings. The private helper validates metadata,
uses signed screen coordinates and publishes only after client conversion.
Programmatic scroll handles/reveal, axis latching, momentum, touch/precision
packet behavior, richer masks and complete upstream scroll propagation remain.

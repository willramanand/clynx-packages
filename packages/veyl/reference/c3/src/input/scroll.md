# Scroll values and Windows wheels

`input::ScrollDelta` carries `LINES` or precise logical `PIXELS`, with copied
`x,y`. `lines(x,y)` and `pixels(x,y)` author values. `pixel_delta(line_height)`
uses the supplied finite logical multiplier only for lines. `precise()` identifies
pixels. `coalesce(other)` is an explicit value helper: matching units combine
each axis when IEEE signs match, otherwise use that axis from `other`; mixed
units return `other`. Signed zero follows the pinned Rust `signum` expression.
Finite/enum admission and arithmetic-overflow errors are explicit C3 policy.
The native queue never implicitly applies this coalescing helper.

`ScrollEvent` copies logical position, delta, modifiers, `TouchPhase` and
`ScrollSource`. The checked `input::scroll_event()` factory supplies the pinned
source defaults: zero position, zero Lines delta, no modifiers, MOVED phase and
POINTER source. It also accepts explicit copied arguments. Callers use this
factory for source defaults; zero C3 structs run no Rust default hooks and
their phase is STARTED. `Event.scroll` is optional copied metadata; `.scroll_event()`
checks wheel kind and returns that typed event. Zero metadata retains existing
raw `Event.delta` detents and `WHEEL`/`WHEEL_HORIZONTAL` signs. Its conversion
uses the original48 logical px per detent. Typed native metadata is additional:
raw fields remain available to existing callers with their prior meanings.

`Tree.dispatch_scroll(event, logical_line_height=16)` converts both components
once through the existing checked `scroll_by` residual-chain transaction.
Positive source delta moves content right/down; the Tree offset delta is its
negative. The16 logical px default is a C3 adapter choice, not upstream's
inherited `Window.line_height()` parity. Callers may supply another height.
Ordinary wheel dispatch uses typed metadata when present, otherwise preserves
its original48px raw route exactly. Generic listeners receive the original
units, phase and source, and preventing the default blocks both axes once.
Positions alone are normalized at the DPI boundary; deltas are logical units
and are never divided by monitor scale.

Windows keeps per-owned-window copied SPI character/line counts. They begin
at0, initialize characters then lines, and retain each previous count when its
read fails. Only `SPI_GETWHEELSCROLLCHARS` or `SPI_GETWHEELSCROLLLINES` change
notifications refresh both, following pinned source behavior. No settings are
written. Vertical detents use lines on Y; Shift uses characters on X. Native
horizontal detents negate the raw sign and use characters on X, even with
Shift. Both report `LINES`, `MOVED`, `POINTER`; fractional detents are preserved.
The pinned source multiplies `UINT_MAX` literally: this package adds no page
scroll translation. Zero configured counts still produce zero typed events.
The existing checked screen/client conversion failure policy is retained.

Touch phase/source values can be authored for portable consumers; this package
adds no native touch, gesture, pinch, momentum or wheel queue merging producer.
Input packet prefix offsets are preserved and a24-byte private scroll tail is
added: Event2448/Input379184 on Windows x64, with checked ABI2 tail facts.
Batch normalization stages the complete copied result on the heap and rejects
malformed metadata before enum conversion or caller publication. Existing
held/replayed batches, text, key tickets and file-drop sidecars retain order.

Adapted from Zed Industries GPUI `interactive.rs::ScrollDelta`, Windows
`events.rs` wheel handlers and `system_settings.rs`, Apache-2.0, pinned commit
`f0d896f2c18a543335eb155f729d36b624695591`. Tests use authored input and fake
SPI/window APIs, never user input or settings writes. Broad device/driver,
touch, accessibility and performance qualification remains separate.

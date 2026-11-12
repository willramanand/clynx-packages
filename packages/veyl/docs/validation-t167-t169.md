# Density, animation and expanded pointer transport

The 697-input frozen `dpi-frames-pointer-20261111a` wave passes complete native
and portable O1 suites with compiler safety enabled and disabled. Its manifest
SHA256 is `11d01ca975f133217992605660eff2f11be9549ff70bfa7d52ce399811e34336`.
All 69 compiler-rejection fixtures pass, including resource-capture schedule,
read and set restrictions. All 65 tooling tests pass.

T167 introduces explicit logical-layout/device-raster boundaries, density-aware
Atlas resets, fresh DirectWrite masks and a PMv2 prototype startup manifest.
Independent typed Windows SDK glyph-run analyses match complete mask bytes at
1×, 1.5×, 2× and return to 1×. Actual nonzero ink grows from 280 to 588 to 1,064
pixels, returning exactly to 280. Tests include fractional font/paragraph phase,
styled text, flat COLR layers, logical 128-unit fonts at 2×, stable editor
metrics/caret/hits and balanced native owners. Fake native transitions exercise
suggested rectangles, client-size changes and dirtying without WM_SIZE.

The optimized checked prototype passes 90 production headless frames and reports
actual PMv2 awareness. Its binary SHA256 is
`0cc18001104713d57b1a654aebe5586e9cd0616f3d8ca754ec67dd4a2a480697`.
Actual GPU previews at 96/144/192 DPI were inspected for both palettes. Return
to 96 DPI is pixel-exact. Different tile origins agree within one channel step
for text and geometry; recorded nearest-image integer-UV sampling ties retain
both images and pixel diagnostics rather than claiming strict image equality.
Preview manifest SHA256:
`88b0550166e71ccf8e79c1cfddd3a512b222fe00a6c6e8fc7bd57b7af6beaf64`.

T168 adds finite copied easing/timeline values and checked App-owned frame
requests. Tests cover explicit capture adoption/cancellation, callback faults,
reentrancy, reduced motion, idle behavior and real Host success-only delivery
through an in-memory driver. App-global timer pacing remains an adaptation;
native display links and operating-system motion preferences remain separate.

T169 adds five native pointer buttons, click/pressed metadata, leave events,
21 requested cursor styles and semantic-barrier coalescing. Actual native adapter
tests use fake Win32 calls; existing multi-window and window-control regressions
also pass. Generic listeners, gestures, OLE drops and explicit per-element cursor
stacks remain outside this increment.

No desktop input, live monitor dragging or dialogs were exercised. Broad
IME/accessibility/performance and cross-platform qualification remain open.
Fixed checklist progress remains 54% overall / 60% Windows, excluding Kit; API
coverage is unset. See [API conventions](dpi-animation-input.md).

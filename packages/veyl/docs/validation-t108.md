# T108: shared-layout mixed-font runs

Executed 2026-11-11 on Windows x64. Selected UTF8 lengths/font-run conversion and
single-layout ranged font application follow the existing pinned GPUI text_system.rs
and gpui_windows/direct_write.rs. Apache-2.0 attribution remains. The bounded copied
C3 values, explicit source pins and checked publication are original.

Portable checked and optimized unchecked runs verify copied input, exact coverage,
scalar boundaries including supplementary UTF8, rejected zero/overrun/partial/17-run
inputs, inclusive 16 runs, adjacent identical-font coalescing, canonical unused
storage, unchanged short output and forged count rejection. Static Frame and
erased descriptions capture caller run values; fields reject run formatting.

Actual DirectWrite checked/unchecked execution combines original narrow/wide font
files with the same family name in one layout. At 20px, AB measures 30px; reversing
the fonts retains 30px width but changes the raster and moves the first caret from
12px to 18px. Hit thresholds and selection geometry follow those advances. Exact
atlas repeats reuse the entry; reordered font identities separate entries while
sharing copied text bytes. Crops retain full-line advance. Sixteen alternating
font spans measure 240px. Original GSUB features independently apply to A/B ranges.
An actual typography getter verifies that the final B in A/emoji/B starts at UTF16
offset three despite a four-byte supplementary UTF8 scalar. This is range-conversion
evidence, not emoji raster/color or language qualification.

Five private range-setter HRESULT failures execute against fake COM tables and
stop at the failing operation. Actual missing-family failure after an earlier
successful range leaves atlas cache/text/placement unchanged. Source leases remain
upgradable after caller release while a native layout lives, then retire on close.
A stale source rejects even a previously cached line. Native success/partial-failure
references return to baseline. Static Frame production measurement/paint executes;
a later native range failure preserves committed identity and atlas.

The focused typography tool and portable suites pass checked and unchecked.
The offscreen GPU suite passes **52 frames / 1,567,104 channel comparisons** in both
modes, with zero envelope violations. Three added mixed-font/feature frames compare
production grayscale upload/draw output against CPU atlas coverage. NVIDIA GeForce
RTX 5090, driver 621.14, Vulkan enum 6. The existing T103 UNORM8 source-alpha
quantization envelope remains; maximum ideal dark-RGB error is 6/255, not a blanket
six-code tolerance. No window, surface or presentation is requested.

Private COM setter/getter slots regenerate from the unchanged pinned Windows SDK.
Existing **59 independent DirectWrite ABI facts** remain; no new native layout type
or dependency is introduced. The full headless suite passes 14 tooling tests,
50 intended compile-time rejections, 59 DirectWrite/951 wgpu ABI facts and 288
wgpu initializer defaults, checked/unchecked runtime suites and final checked builds.
Broad platform, visual, performance, accessibility and IME qualification
remain deferred and unclaimed. Fixed run arrays add bounded CPU descriptor storage;
no memory/performance target has been measured for this increment.

Planning estimates stay **49% overall / 54% Windows**, Kit excluded. TEXT-04 remains
partial for per-run paint styles and the full rich-text facade; TEXT-06 line height,
tracking and decorations is still open. Audited exported API percentage remains unset.

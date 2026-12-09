# Wrapped paint width and row phase validation

T233/T234 implement V277/V278. The 1,126-input frozen wave
`wrapped-paint-phase-20261112a` passes complete O1 Windows checked and portable
unchecked runtime suites. Explicit lifetime/thread checks remain enabled.
Selected current and frozen input hashes match; binaries retain the default
1 MiB stack. See [recorded identities](wrapped-paint-width-results.json).

CPU checks cover START/CENTER/END width overrides, zero/disabled/invalid values,
default compatibility, unchanged retained plan/layout/glyph identity, backgrounds,
solid/wavy decorations, fractional density/phase and late-raster atomicity.
B583 records fixture-only loop syntax and floating-point equality corrections.

The independent offscreen GPU oracle uses SDK glyph IDs/advances and direct
ClearType alpha textures averaged into grayscale, with authored AB/AB/A rows and
background/underline/strike geometry. Reference coverage comes from SDK analysis,
not production Atlas pixels. Widths are retained fallback26, override40 and0,
alignments START/CENTER/END, densities1 and1.25. Original text/native owners are
closed before scene/GPU rendering. Vertical phase is0 in this oracle.

Each checked/unchecked GPU run passes18frames,552,960channel comparisons with
zero mismatches; combined36frames,1,105,920comparisons. Maximum ideal error is
1/255 within propagated quantization intervals of span at most6.

B584 has actual red/green evidence: CENTER/fallback26/density1.25 originally
failed453channels, maximum ideal error21/255. Subtracting row origin24 from a
destination near1.8 before native Draw rounded the later row's origin differently.
Preserving destination/source origin separately through Draw, then cancelling
coordinates in widened callback arithmetic before one float conversion, removes
all453 mismatches. Bounds and mono/styled/retained wrapped raster paths share the
correction. The independent reference and intervals were unchanged for this fix;
the attempted oracle guard-origin adjustment failed and was reverted.

The checked public API inventory remains96sources/5,177lexical items/84reviewed
mappings; global semantic coverage is unset. This paint/private-row change does
not alter ownership capture contracts;112compiler rejections/71tool tests belong
to preceding milestone7ec6d9e and are not reported rerun here. The new runner was
type/parser checked and executed in live and frozen modes.

Selected project inputs are frozen, not the OS/SDK/compiler/registry/driver or
validation scripts. No visible window/compositor, broader phases/fonts/scripts,
COLR/bidi/clipping, IME/accessibility/performance or non-Windows qualification is
implied. Planning stays61%overall/68%Windows, Kit excluded.

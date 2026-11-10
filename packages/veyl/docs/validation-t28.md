# T28 opt-in flex shrinking

Windows host, 2026-11-09. Row/column children may explicitly opt in with
`shrink(weight)`. Deficit distribution scales finite nonnegative weights by the
already-resolved main-axis bases. Minimum/zero floors freeze constrained items and
redistribute the remaining deficit. Gaps and nonshrinking items retain their size;
unresolved deficit remains overflow. Default shrink weight is zero, preserving
existing fixed-size behavior. Positive growth was moved without changing its
policy into a shared main-axis helper.

Focused geometry checks cover equal/scaled/unequal weights, minimum freezing,
fixed-size preservation, zero floors, gap overflow, percentage and measured-content
bases, row/column axes, large finite weights, post-shrink scroll range and failed
descriptor/paint/scroll publication. Negative/nonfinite weights reject before
distribution. Existing layout/grow/clip/identity/ownership checks remain active.

`tools/check.ps1` passed safe/unchecked focused checks, native input, generators/
architecture checks and three presented GPU frames with zero reported GPU errors.
Portable safe/unchecked checks passed without native linkage. Final executables
were rebuilt safe. Demo controls now use bounded pixel bases with grow/shrink and
clipped labels. A live window was narrowed through its standard Size control;
both buttons remained arranged within the smaller row and clicking Add updated
the counter/observer. The review window closed afterward.

This is an explicit resolved-basis distribution contract, not complete CSS/Taffy
flexbox behavior. Wrapping, automatic intrinsic minimums, text wrapping, margins,
positioning/grid and broad layout/platform/performance qualification remain open.

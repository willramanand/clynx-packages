# T38: first Kit label Button and theme values

Executed on Windows x64, 2026-11-09.

Checked/unchecked shared suites pass light/dark/custom theme validation, five
button variants, four sizes, selected/disabled precedence and invalid builder
admission. Integration checks cover keyed pointer release, Enter activation,
committed action delivery, reordering, selection rebuilds, disabling while Space
is held, Tab exclusion and aborted theme changes. Static bitmap label geometry
checks compare start/center/end glyph translations and reject centered editors.

The portable runner substitutes the explicit bitmap label API for interaction
geometry because it has no native shaper. Windows runs those same control
interactions with the Button's actual shaped description. This does not imply
another OS backend or a portable font implementation.

`tools/check.ps1` passes five tooling/architecture tests, generated-file identity,
native input, checked/unchecked suites and compile-fail ownership fixtures. Three
GPU frames present with zero reported GPU errors. Final Windows binaries use
checked compilation. The Kit directory is included in both common source groups
and the native-ABI exclusion regression.

The demo's Add/Reset/Swap controls use the new Button API. Live review confirmed
centered labels, natural Swap width, mouse Add (count 1), Tab focus on Reset,
Enter Reset (count 0) and reordered controls retaining local activation counts.
Alt+F4 closed the reviewed instance; the subsequent window list confirmed absence.
Light/custom palettes and disabled/selected states were checked by focused tests;
they have no separate comprehensive live appearance claim.

This is an original C3 behavioral adaptation of the pinned Kit sources in
[port-map.md](port-map.md#t38-kit-button-and-theme-references), with original
palettes and explicit copied values. It is not the complete Button module or Kit.
Icons, loading, tooltips, groups, dropdowns, full variants/style refinement,
accessibility, theme registries and system appearance remain. Broad platform,
performance, IME and accessibility qualification remains deferred.

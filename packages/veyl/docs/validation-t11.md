# T11 layout validation

Executed on Windows x64, 2026-11-09, pinned C3 v0.8.5_1 and wgpu-native v29.0.1.1.

- `tools/check.ps1`: passed with the installed Python 3.13.4 directory prepended
  to this process's PATH; the default Windows Store Python shortcut cannot launch
  in this environment. No global setting changed.
- Generated-source drift check and backend generator regression passed.
- Native ordered-input regression passed.
- Safe and `--safe=no` ownership/entity/element/scroll/input/focus/layout checks
  passed, including compile-time resource-copy and cross-family GPU rejection.
- Layout checks cover nested content measurement, both axes, percentage sizing,
  intrinsic percentage contribution, constrained weighted growth with residual
  redistribution, alignment/justification, fixed overflow, row vertical scroll,
  shared clipping, invalid/reversed/zero constraints and failed-layout rollback.
- Real native GPU smoke: three presented frames, zero GPU errors.
- Native visual review: add/reset row rendered; clicking add changed state and
  observer output; swapping controls preserved the add control's local count and
  moved both controls to their new row positions. Escape closed the demo.

No claim of full flexbox/Taffy parity, broad platform coverage, performance,
text shaping, IME or accessibility qualification. Those remain deferred.

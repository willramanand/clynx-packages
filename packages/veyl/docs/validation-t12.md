# T12 text validation

Executed on Windows x64, 2026-11-09 with pinned C3/wgpu-native and Windows SDK
10.0.26100.0. Visual review remains pending user computer availability.

- DirectWrite SDK method slots generated from the hash-pinned header.
- Normal optimized build and `--check` passed after the DirectWrite switch.
- Text checks: 18 independent SDK facts; COM callback query identity; strict UTF8
  rejection; Latin, Greek, Arabic, Hebrew, CJK and supplementary scalar input;
  actual grayscale coverage; exact text/size cache keys; repeated COM resource
  balance on successful and oversized-run exits; measured element height;
  whole-line atlas quad; geometric/UV cropping; aborted-frame atlas preservation;
  rejection of missing pixels and invalid GPU UVs.
- Real DirectWrite demo GPU smoke: three presented frames, zero reported GPU errors.
- Existing ownership/entity/element/scroll/input/focus/layout/ABI checks passed.
- Expanded GPU subset: 911 ABI facts and 264 independently checked defaults.
- DirectWrite `build.ps1 -Unchecked` and `--check` passed, including all text
  cleanup/atlas regressions; the final executable was rebuilt with checks enabled.

No visual correctness, full script/font coverage, color-emoji, ClearType/gamma,
editing, IME, accessibility, performance or cross-platform qualification claimed.

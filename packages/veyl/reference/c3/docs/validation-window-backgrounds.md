# Native background evidence

T216 / V259 adds five copied background modes, option-based native creation,
checked Window/Renderer/Host services, explicit native/surface status and actual
renderer alpha/clear policy. The default-clear regression first fails against
the draft's retained prototype dark clear, then passes with the pinned opaque
white policy. Test-only C3 syntax/import errors were corrected before execution.

The SDK fake packet suite exercises all five exact accent/DWM payloads, both
source build thresholds, version/DLL/lookup/call failures, scoped DLL cleanup,
invalid-mode output preservation and closed/thread guards. The real adapter
fixture executes hidden option-based creation, private option bits, exported
query/ABI facts and teardown with fake windows/composition functions. No native
compositor call is made by those tests.

Portable option/chrome/Host checks pass copied transport, absent hooks,
reentry/enum/response validation and distinct OS/surface status. Native renderer
checks execute supported alpha selection/fallback, initial clear, status
decoding, cached policy, main-thread guards and final caller-owner release during
a setter; the explicit pin survives through return and aliases expire afterward.

Actual checked GPU readback passes six offscreen frames: all RGBA bytes for five
background clear modes and premultiplied half-alpha red blending. It uses the
production upload/pass/blend path through `Offscreen.capture_background`, with
no window, surface or presentation. The first executed adapter is an NVIDIA
GeForce RTX 5090, driver 621.14, backend enum 6; this establishes neither HWND
composition nor broad GPU/device qualification.

Helpers are `.local/check-window-background-native.ps1`,
`.local/check-background-c3.ps1` and `tools/check-background-pixels.ps1`.
The complete native checked and portable unchecked O1 entries and actual GPU
readback pass against final immutable wave `window-background-20261112b`
(1,088 project inputs). All frozen/current project hashes match. All three
executables retain the default 1 MiB stack reservation. All 67 tooling tests and
the API inventory check pass: 72 reviewed mappings, global coverage unset. The
earlier `a` wave predates the corrected default clear and is not final evidence
for it.

| Entry | SHA-256 |
|---|---|
| Windows checked O1 | `c3291b4671e12c5d97eb750515f1107581c228085770afaf6b9f9cf85390ded6` |
| Portable unchecked O1 | `8feeef457f9fa4ae34540fe90624c3be6b9ed96a817062d57e9384a36f092af7` |
| Background GPU checked O1 | `ec7ee09a71ea227bad0ea9f3eb075b4357478cc01d002eeb1e39062a16066106` |


The fetched pinned DirectX renderer Git blob is
`4cce3e06cdcf88f7dfd549cd70656e0135f32eb2`; the existing Windows window blob is
`5d8415af72d0a36a35606c6a5c65f1cc0f16751a`. Both are independently verified
against the GitHub directory at the pinned commit. See the
[API guide](window-backgrounds.md) for source links and adaptations.

Live Windows transparency/materials, initial maximized/fullscreen construction,
other OS adapters and broader DPI/IME/accessibility/performance qualification
remain open. WINDOW-03 stays unearned. Fixed planning remains 60% overall /
67% Windows, Kit excluded; audited global API coverage remains unset.

An additional owned hidden-window probe executed real option-based creation and
all five native API requests on this machine. Every request reports available
and accepted; the selected HWND surface reports PREMULTIPLIED. Queried visibility
and activation remain false before and after, and explicit renderer/registry
teardown completes without presentation. This is focused API/capability evidence,
not a visible compositor/material-effect qualification. Its temporary source is
`.local/background-surface-check/main.c3`, SHA-256 `52ac8c273e9d2488db91bfbaf03e80c8f0c3a8377d1dbe3e4ebafdf9b9b7df7b`;
checked O1 binary SHA-256 `caf938fcd28439bc0ad438bfea44fe732be01ab5ce682441210f0161908a5683`. Its project inputs match the final wave.

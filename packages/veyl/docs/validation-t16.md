# T16 text-geometry validation

Headless Windows x64, 2026-11-09.

Focused checks passed for actual DirectWrite caret positions, caret-to-hit byte
round trip, supplementary scalar positions, rejection inside UTF8 encoding,
bounded mixed-bidi selection geometry, collapsed/reversed selection, empty-line
caret height and zero tracked COM references after all query scopes. Twenty-two
independent SDK facts check the expanded private ABI. Generated method slots
include DirectWrite's three hit-testing methods.

Portable Unicode regressions check both offset-conversion directions, end/empty
positions and rejection inside UTF8 and UTF16 surrogate pairs. These pure functions
do not depend on a native text library.

`tools/check.ps1 -Headless` and portable checks in both compiler safety modes
passed. This includes generated sources, five tooling/architecture regressions,
native decoder/ABI normalization and intended compile-fail diagnostics. The final
application/check executables were rebuilt with checks enabled.
No UI automation, native message-pump execution or GPU smoke is included.
Widget integration, caret/selection visual review, grapheme/bidi navigation and
IME remain follow-up work.

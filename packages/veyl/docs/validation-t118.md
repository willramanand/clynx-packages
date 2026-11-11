# T118 wrapped/LF truncation output

T118 adds copied wrapped truncation decisions/output and font/style remapping.
It does not yet add responsive Element options or a visible painting clamp.
TEXT-05 remains unearned: 51% overall and 57% Windows, fixed denominator unchanged.
Audited API coverage remains unset.

Pure cases execute pinned ICU word boundaries, a two-line word-budget example,
exact fits without affixes, final-line `<=` affix decisions, emergency wraps,
source continuation indentation, consecutive empty lines, LF on the last line,
trailing whitespace-only lines and START/MIDDLE fallback budgets. Multibyte and
supplementary scalar offsets remain exact. LF advances must be zero, budgets
must be 1..64, and unsupported controls/invalid metrics reject. The original
single-line apply method still rejects LF. A removed LF style run can supply the
affix font/background while the surviving source prefix retains its styles.

Actual DirectWrite checks use the original GSUB/rectangle fonts. At 36px with a
two-line budget and A affix, `A\nABAB\nB` returns `A\nABA`, which prepares as a
two-row/40px paragraph. Mixed-font and rich variants preserve the exact source
cut and affix inheritance; the rich output prepares with its mapped glyph colors,
background and underline. `A\nB\n` remains unchanged without an affix. A one-line
wrapped AB ligature request reduces to A according to the isolated-character
wrapper, whereas the ordinary honest-fit path retains AB at 18px. This difference
is tested and documented rather than hidden.

Wrapped native measurement preserves every pixel, paragraph cache count, source
string count and placement of an existing paragraph. Native font/layout owners
balance after successful output and rich paragraph raster; stale source selectors
reject freshly. The existing explicitly synthetic truncation provider now also
rejects an isolated scalar in an LF wrapped request, preserving the earlier
wrapped mask/cache/placement. It is not native raster evidence.

Checks: `tools/check-typography.ps1` and `tools/check-portable.ps1`, both checked
and `-Unchecked`; `tools/check.ps1 -Headless` includes 23 tooling checks, the
existing 50 intended compile failures, checked/unchecked runtime, pinned ABI and
descriptor-default facts, and final checked builds. No new ABI or dependency is
introduced. No GPU device/surface, project window, live input or clipboard is
requested by these new checks, and no new GPU qualification is claimed.

Visible line clamps, responsive/erased Element capture and full inherited
TextStyle/Window integration remain. Broad language/bidi, DPI, performance, IME,
accessibility, other-platform and release qualification remain separate.
